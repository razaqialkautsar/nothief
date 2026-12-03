// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {AbstractCallback} from "@reactive/src/base/AbstractCallback.sol";
import {IPayable} from "@reactive/src/interfaces/IPayable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {IOAppCore} from "@layerzerolabs/oapp-evm/contracts/oapp/interfaces/IOAppCore.sol";
import {ILayerZeroEndpointDelegates} from "../interfaces/ILayerZeroEndpointDelegates.sol";
import {IAlarmExecutor} from "../interfaces/IAlarmExecutor.sol";
import {IUniswapV3Factory, ISwapRouter02} from "../interfaces/IUniswapV3.sol";
import {ExitMath} from "../libraries/ExitMath.sol";

/// @title AlarmExecutor
/// @notice nothief's executor on Base Sepolia (PRD.md sections 7.5 F1, F3, F4 and 8.2). Holders register a LayerZero
///         OFT and approve this contract. When `AlarmReactive` on Reactive Lasna sees the token's bridge trust change,
///         it calls `onAlarm` through the Reactive callback proxy, and this contract swaps each registered holder's
///         tokens to the stablecoin, with the output sent straight to that holder's wallet.
/// @dev Invariants (PRD.md section 8.2), each covered by a test:
///      1. Swap proceeds go only to the holder whose tokens were sold: the router `recipient` is always that holder.
///      2. The only way user tokens move is `executeSwap`: pull from the holder, swap to the stablecoin, output to the
///         holder. It can only be called by this contract, so the pull and the swap succeed or fail together.
///      3. Never more than `min(balance, allowance)` is taken from a holder per phase (`ExitMath.exitAmount`).
///      4. Callbacks only accept the callback proxy (`onlyServiceProvider`) with `AlarmReactive` as the reactive sender
///         (`onlyCallbackSender`).
///      5. A single holder's failure never reverts a callback: every token read and swap is wrapped in try/catch, and
///         a batch stops before it runs out of gas. A reverted callback would leave the exit run stuck in
///         `AlarmReactive`, because only `Progress` or `ExitCompleted` moves it on.
///      No owner, no admin functions, no fee: nobody can redirect proceeds or pull tokens.
contract AlarmExecutor is IAlarmExecutor, AbstractCallback, ReentrancyGuard {
    using SafeERC20 for IERC20;

    // ---------------------------------------------------------------------------------------------------------------
    // Types and constants
    // ---------------------------------------------------------------------------------------------------------------

    /// @notice What happens when the first sell attempt fails (PRD.md F3 step 4).
    /// @dev Stop: one attempt only. SecondCap (default): the full amount, then half, then the rest at
    ///      `SECOND_CAP_SLIPPAGE_BPS`. AnyPrice: one attempt with no minimum output.
    enum FailureMode {
        Stop,
        SecondCap,
        AnyPrice
    }

    /// @notice A holder's state for one token. `Armed` holders are sold in the alarm phase, `AlarmExited` holders
    ///         again (the remainder) in the confirmation phase. `updateSettings` re-arms.
    enum Status {
        None,
        Armed,
        AlarmExited,
        Done
    }

    struct Position {
        uint16 portionBps; // share sold in the alarm phase
        uint16 slippageBps; // accepted loss against the reference price
        FailureMode mode;
        Status status;
        uint256 floorPrice; // `ExitMath` price unit; never sold below it unless AnyPrice
    }

    struct TokenConfig {
        address pool; // Uniswap v3 token/stablecoin pool at `POOL_FEE`, fixed by the first registration
        uint32 eidX; // chain X, fixed by the first registration
    }

    struct Reference {
        uint256 price;
        uint256 timestamp;
    }

    /// @dev One holder's exit in one phase, kept in memory to avoid stack-too-deep.
    struct ExitOrder {
        address token;
        address user;
        uint8 phase;
        uint256 price;
        uint256 floorPrice;
        uint256 slippageBps;
    }

    uint8 public constant PHASE_ALARM = 1;
    uint8 public constant PHASE_CONFIRM = 2;

    uint8 public constant STEP_FULL = 1;
    uint8 public constant STEP_HALF = 2;
    uint8 public constant STEP_REST = 3;

    uint256 public constant BPS = 10_000;
    /// @notice Slippage of the last ladder step in SecondCap mode ("the rest at 50%"), unless the holder's own is higher.
    uint256 public constant SECOND_CAP_SLIPPAGE_BPS = 5_000;
    /// @notice A reference price older than this is ignored and the holder's floor price is used.
    uint256 public constant MAX_REF_AGE = 1 hours;

    /// @notice Gas given to one swap attempt. [Assumption] until gate G4 measures it: a Uniswap v3 single-pool swap
    ///         plus the pull and approvals is well under this on a fork.
    uint256 public constant SWAP_GAS = 250_000;
    /// @notice Gas given to one `balanceOf` or `allowance` read in a callback.
    uint256 public constant VIEW_GAS = 50_000;
    /// @notice Gas kept back to finish a batch (events, loop) after a failed attempt.
    uint256 public constant FINISH_GAS = 60_000;
    /// @dev A call can forward at most 63/64 of the remaining gas (EIP-150), so this much must be left before an
    ///      attempt for the attempt to get `SWAP_GAS` and still leave `FINISH_GAS` if it fails.
    uint256 internal constant GAS_PER_ATTEMPT = SWAP_GAS + SWAP_GAS / 63 + FINISH_GAS;

    // ---------------------------------------------------------------------------------------------------------------
    // Storage
    // ---------------------------------------------------------------------------------------------------------------

    /// @notice LayerZero EndpointV2 on this chain. Registered tokens must use it.
    ILayerZeroEndpointDelegates public immutable ENDPOINT;
    /// @notice LayerZero EID of this chain.
    uint32 public immutable BASE_EID;
    IUniswapV3Factory public immutable FACTORY;
    ISwapRouter02 public immutable ROUTER;
    /// @notice The stablecoin every exit sells into.
    address public immutable STABLECOIN;
    uint24 public immutable POOL_FEE;

    mapping(address token => TokenConfig) public tokenConfig;
    mapping(address token => mapping(address user => Position)) public positions;
    /// @notice Last reference price received with `onAlarm`, reused by `onConfirm`.
    mapping(address token => Reference) public lastReference;
    /// @dev Holders in registration order. A holder is listed once; unregistered holders stay listed and are skipped.
    mapping(address token => address[]) internal _users;
    mapping(address token => mapping(address user => bool)) internal _listed;

    // ---------------------------------------------------------------------------------------------------------------
    // Events and errors
    // ---------------------------------------------------------------------------------------------------------------

    event SettingsUpdated(
        address indexed user,
        address indexed baseToken,
        uint16 portionBps,
        uint16 slippageBps,
        FailureMode mode,
        uint256 floorPrice
    );
    event Unregistered(address indexed user, address indexed baseToken);
    /// @notice ETH sent with `register`. It stays here to pay callback fees (PRD.md section 13) and is not refundable.
    event DepositReceived(address indexed user, uint256 amount);
    event AlarmReceived(address indexed baseToken, uint8 reason, uint256 refPrice, uint256 refTs, uint256 cursor);
    event ConfirmReceived(address indexed baseToken, uint256 cursor);
    /// @notice A swap succeeded: `amountIn` of the holder's tokens became `amountOut` stablecoin in the holder's wallet.
    event ExitExecuted(
        address indexed baseToken,
        address indexed user,
        uint8 phase,
        uint8 step,
        uint256 amountIn,
        uint256 amountOut,
        uint256 minOut
    );
    /// @notice A swap attempt failed and was rolled back. The holder's tokens did not move.
    event ExitFailed(
        address indexed baseToken, address indexed user, uint8 phase, uint8 step, uint256 amountIn, uint256 minOut
    );
    /// @notice Nothing to sell: zero balance or zero allowance at callback time.
    event ExitSkipped(address indexed baseToken, address indexed user, uint8 phase);
    /// @notice The first attempt failed late in a batch and the later ladder steps did not fit: nothing was sold, and
    ///         the holder is processed first in the next batch.
    event ExitDeferred(address indexed baseToken, address indexed user, uint8 phase);
    /// @notice The batch had no gas left for the next ladder step of this holder.
    event ExitOutOfGas(address indexed baseToken, address indexed user, uint8 phase, uint8 step);

    error ZeroAddress();
    error BpsOutOfRange(uint256 bps);
    error FloorPriceRequired();
    error SameEid(uint32 eid);
    error AlreadyRegistered(address user, address baseToken);
    error NotRegistered(address user, address baseToken);
    error NoBalance();
    error NoAllowance();
    error WrongEndpoint(address baseToken, address tokenEndpoint);
    error PeerNotSet(address baseToken, uint32 eidX);
    error PoolMissing(address baseToken);
    error EidMismatch(uint32 registered, uint32 given);
    error OnlySelf();

    // ---------------------------------------------------------------------------------------------------------------
    // Setup
    // ---------------------------------------------------------------------------------------------------------------

    /// @dev Addresses come from `deployments/` and PRD.md section 7.1. Deploy after `AlarmReactive`, because its
    ///      address is fixed here, then call `AlarmReactive.setExecutor` with this contract.
    /// @param callbackProxy Reactive callback proxy on this chain.
    /// @param alarmReactive `AlarmReactive` on Reactive Lasna, the only accepted callback sender.
    /// @param endpoint LayerZero EndpointV2 on this chain.
    /// @param baseEid LayerZero EID of this chain.
    /// @param factory Uniswap v3 factory.
    /// @param router Uniswap SwapRouter02.
    /// @param stablecoin Stablecoin exits sell into.
    /// @param poolFee Uniswap v3 fee tier of the token/stablecoin pools.
    constructor(
        address callbackProxy,
        address alarmReactive,
        address endpoint,
        uint32 baseEid,
        address factory,
        address router,
        address stablecoin,
        uint24 poolFee
    ) payable AbstractCallback(IPayable(payable(callbackProxy)), alarmReactive) {
        if (
            callbackProxy == address(0) || alarmReactive == address(0) || endpoint == address(0)
                || factory == address(0) || router == address(0) || stablecoin == address(0) || baseEid == 0
                || poolFee == 0
        ) revert ZeroAddress();
        ENDPOINT = ILayerZeroEndpointDelegates(endpoint);
        BASE_EID = baseEid;
        FACTORY = IUniswapV3Factory(factory);
        ROUTER = ISwapRouter02(router);
        STABLECOIN = stablecoin;
        POOL_FEE = poolFee;
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Holder functions (F1)
    // ---------------------------------------------------------------------------------------------------------------

    /// @notice Registers the caller's holding of `baseToken` for protection. Approve this contract first.
    /// @dev The chain-X token is not an argument: `AlarmReactive` derives it from `baseToken.peers(eidX)`, read here
    ///      on-chain, so a holder cannot point monitoring at a fake contract. The pool is fixed by the first
    ///      registration of the token, from the factory, never from user input.
    /// @param baseToken LayerZero OFT on this chain.
    /// @param eidX LayerZero EID of chain X (the token's twin).
    /// @param portionBps Share sold in the alarm phase, 1 to 10,000. The rest is sold on confirmation (S2).
    /// @param slippageBps Accepted loss against the reference price, 0 to 10,000.
    /// @param mode What happens when the first attempt fails.
    /// @param floorPrice Lowest price to sell at (`ExitMath` unit). Required unless `mode` is AnyPrice.
    function register(
        address baseToken,
        uint32 eidX,
        uint16 portionBps,
        uint16 slippageBps,
        FailureMode mode,
        uint256 floorPrice
    ) external payable nonReentrant {
        _checkSettings(portionBps, slippageBps, mode, floorPrice);
        if (baseToken == address(0)) revert ZeroAddress();
        if (eidX == BASE_EID) revert SameEid(eidX);
        if (positions[baseToken][msg.sender].status != Status.None) revert AlreadyRegistered(msg.sender, baseToken);

        // Anti-spam (F1 step 4).
        if (IERC20(baseToken).balanceOf(msg.sender) == 0) revert NoBalance();
        if (IERC20(baseToken).allowance(msg.sender, address(this)) == 0) revert NoAllowance();

        // Baselines read on-chain (F1 step 5, CLAUDE.md section 5).
        address tokenEndpoint = address(IOAppCore(baseToken).endpoint());
        if (tokenEndpoint != address(ENDPOINT)) revert WrongEndpoint(baseToken, tokenEndpoint);
        bytes32 peer = IOAppCore(baseToken).peers(eidX);
        if (peer == bytes32(0)) revert PeerNotSet(baseToken, eidX);
        address delegate = ENDPOINT.delegates(baseToken);

        TokenConfig storage cfg = tokenConfig[baseToken];
        if (cfg.pool == address(0)) {
            address pool = FACTORY.getPool(baseToken, STABLECOIN, POOL_FEE);
            if (pool == address(0)) revert PoolMissing(baseToken);
            cfg.pool = pool;
            cfg.eidX = eidX;
        } else if (cfg.eidX != eidX) {
            revert EidMismatch(cfg.eidX, eidX);
        }

        if (!_listed[baseToken][msg.sender]) {
            _listed[baseToken][msg.sender] = true;
            _users[baseToken].push(msg.sender);
        }
        positions[baseToken][msg.sender] = Position({
            portionBps: portionBps, slippageBps: slippageBps, mode: mode, status: Status.Armed, floorPrice: floorPrice
        });

        if (msg.value > 0) emit DepositReceived(msg.sender, msg.value);
        emit SettingsUpdated(msg.sender, baseToken, portionBps, slippageBps, mode, floorPrice);
        emit Registered(msg.sender, baseToken, BASE_EID, eidX, cfg.pool, peer, delegate);
    }

    /// @notice Changes the caller's settings and re-arms the position (for example after an exit).
    /// @param baseToken Registered token.
    /// @param portionBps See `register`.
    /// @param slippageBps See `register`.
    /// @param mode See `register`.
    /// @param floorPrice See `register`.
    function updateSettings(
        address baseToken,
        uint16 portionBps,
        uint16 slippageBps,
        FailureMode mode,
        uint256 floorPrice
    ) external nonReentrant {
        _checkSettings(portionBps, slippageBps, mode, floorPrice);
        Position storage p = positions[baseToken][msg.sender];
        if (p.status == Status.None) revert NotRegistered(msg.sender, baseToken);
        p.portionBps = portionBps;
        p.slippageBps = slippageBps;
        p.mode = mode;
        p.floorPrice = floorPrice;
        p.status = Status.Armed;
        emit SettingsUpdated(msg.sender, baseToken, portionBps, slippageBps, mode, floorPrice);
    }

    /// @notice Stops protection for the caller. Revoking the token allowance has the same effect on exits.
    /// @param baseToken Registered token.
    function unregister(address baseToken) external nonReentrant {
        Position storage p = positions[baseToken][msg.sender];
        if (p.status == Status.None) revert NotRegistered(msg.sender, baseToken);
        p.status = Status.None;
        emit Unregistered(msg.sender, baseToken);
    }

    /// @notice Pays any debt to the callback proxy from this contract's balance. Anyone may call it.
    function coverDebt() external {
        _coverDebt();
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Callbacks (F3, F4)
    // ---------------------------------------------------------------------------------------------------------------

    /// @inheritdoc IAlarmExecutor
    function onAlarm(address rvm, address token, uint8 reason, uint256 refPrice, uint256 refTs, uint256 cursor)
        external
        onlyServiceProvider
        onlyCallbackSender(rvm)
        nonReentrant
    {
        lastReference[token] = Reference({price: refPrice, timestamp: refTs});
        emit AlarmReceived(token, reason, refPrice, refTs, cursor);
        _runBatch(token, PHASE_ALARM, cursor, refPrice, refTs);
    }

    /// @inheritdoc IAlarmExecutor
    function onConfirm(address rvm, address token, uint256 cursor)
        external
        onlyServiceProvider
        onlyCallbackSender(rvm)
        nonReentrant
    {
        Reference memory ref = lastReference[token];
        emit ConfirmReceived(token, cursor);
        _runBatch(token, PHASE_CONFIRM, cursor, ref.price, ref.timestamp);
    }

    /// @notice The single path that moves a holder's tokens: pull `amountIn`, swap it to the stablecoin with the
    ///         output sent to `user`, and return anything the pool did not take. Callable only by this contract, from
    ///         a try/catch, so a failure rolls the pull back.
    /// @param token Token sold.
    /// @param user Holder whose tokens are sold and who receives the stablecoin.
    /// @param amountIn Amount to sell.
    /// @param minOut Minimum stablecoin output.
    /// @return amountOut Stablecoin sent to `user`.
    function executeSwap(address token, address user, uint256 amountIn, uint256 minOut)
        external
        returns (uint256 amountOut)
    {
        if (msg.sender != address(this)) revert OnlySelf();
        IERC20 t = IERC20(token);
        uint256 heldBefore = t.balanceOf(address(this));
        t.safeTransferFrom(user, address(this), amountIn);
        t.forceApprove(address(ROUTER), amountIn);
        amountOut = ROUTER.exactInputSingle(
            ISwapRouter02.ExactInputSingleParams({
                tokenIn: token,
                tokenOut: STABLECOIN,
                fee: POOL_FEE,
                recipient: user,
                amountIn: amountIn,
                amountOutMinimum: minOut,
                sqrtPriceLimitX96: 0
            })
        );
        t.forceApprove(address(ROUTER), 0);
        uint256 heldAfter = t.balanceOf(address(this));
        if (heldAfter > heldBefore) t.safeTransfer(user, heldAfter - heldBefore);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Views
    // ---------------------------------------------------------------------------------------------------------------

    /// @notice Holders ever registered for `token`, in batch order (including unregistered ones).
    function usersOf(address token) external view returns (address[] memory) {
        return _users[token];
    }

    /// @notice Number of holders ever registered for `token`.
    function userCount(address token) external view returns (uint256) {
        return _users[token].length;
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Internal
    // ---------------------------------------------------------------------------------------------------------------

    function _checkSettings(uint16 portionBps, uint16 slippageBps, FailureMode mode, uint256 floorPrice) private pure {
        if (portionBps == 0 || portionBps > BPS) revert BpsOutOfRange(portionBps);
        if (slippageBps > BPS) revert BpsOutOfRange(slippageBps);
        // A zero floor outside AnyPrice would allow selling at any price when the reference is stale.
        if (mode != FailureMode.AnyPrice && floorPrice == 0) revert FloorPriceRequired();
    }

    /// @dev Processes holders from `cursor` while gas allows, then emits `Progress` or `ExitCompleted`. The first holder
    ///      of a batch is always processed, so a batch always moves forward and the loop cannot repeat forever.
    function _runBatch(address token, uint8 phase, uint256 cursor, uint256 refPrice, uint256 refTs) private {
        address[] storage list = _users[token];
        uint256 len = list.length;
        uint256 i = cursor;
        while (i < len) {
            if (i > cursor && gasleft() < GAS_PER_ATTEMPT) break;
            // A deferred holder stays at `i`: the next batch starts with it, with the full callback gas.
            if (_processUser(token, list[i], phase, refPrice, refTs, i > cursor)) break;
            unchecked {
                ++i;
            }
        }
        if (i < len) emit Progress(token, phase, i);
        else emit ExitCompleted(token, phase);
    }

    /// @param canDefer False for the first holder of a batch, which is never deferred, so every batch moves forward.
    /// @return deferred True when the holder was put back to be processed first in the next batch.
    function _processUser(address token, address user, uint8 phase, uint256 refPrice, uint256 refTs, bool canDefer)
        private
        returns (bool deferred)
    {
        Position storage p = positions[token][user];
        Status before = p.status;
        if (phase == PHASE_ALARM) {
            if (before != Status.Armed) return false;
            p.status = Status.AlarmExited;
        } else {
            if (before != Status.AlarmExited) return false;
            p.status = Status.Done;
        }

        uint256 portion = phase == PHASE_ALARM ? p.portionBps : BPS;
        uint256 amount = ExitMath.exitAmount(_balanceOf(token, user), _allowanceOf(token, user), portion);
        if (amount == 0) {
            emit ExitSkipped(token, user, phase);
            return false;
        }

        (uint256 price,) = ExitMath.effectivePrice(refPrice, refTs, p.floorPrice, MAX_REF_AGE, block.timestamp);
        ExitOrder memory o = ExitOrder({
            token: token, user: user, phase: phase, price: price, floorPrice: p.floorPrice, slippageBps: p.slippageBps
        });
        deferred = _ladder(o, p.mode, amount, canDefer);
        if (deferred) p.status = before;
    }

    /// @dev PRD.md F3 step 4. SecondCap: the full amount; if that fails, half; then the rest of the amount at
    ///      `SECOND_CAP_SLIPPAGE_BPS`; then stop. The total attempted never exceeds `amount`.
    ///      When the first attempt fails and the gas left cannot cover both later steps, the holder is deferred (if
    ///      allowed) before anything is sold, so the next batch runs the whole ladder instead of leaving it half done.
    /// @return deferred True when the holder was deferred.
    function _ladder(ExitOrder memory o, FailureMode mode, uint256 amount, bool canDefer)
        private
        returns (bool deferred)
    {
        if (mode == FailureMode.AnyPrice) {
            _attempt(o, STEP_FULL, amount, 0);
            return false;
        }
        if (_attempt(o, STEP_FULL, amount, _minOut(o, amount, o.slippageBps))) return false;
        if (mode == FailureMode.Stop) return false;
        if (canDefer && gasleft() < 2 * GAS_PER_ATTEMPT) {
            emit ExitDeferred(o.token, o.user, o.phase);
            return true;
        }

        uint256 sold;
        uint256 half = amount / 2;
        if (half > 0 && _attempt(o, STEP_HALF, half, _minOut(o, half, o.slippageBps))) sold = half;
        uint256 rest = amount - sold;
        uint256 lastSlippage = o.slippageBps > SECOND_CAP_SLIPPAGE_BPS ? o.slippageBps : SECOND_CAP_SLIPPAGE_BPS;
        _attempt(o, STEP_REST, rest, _minOut(o, rest, lastSlippage));
    }

    /// @dev The higher of the slippage-adjusted price and the holder's floor price: a fresh but manipulated reference
    ///      cannot push a sale below the floor.
    function _minOut(ExitOrder memory o, uint256 amountIn, uint256 slippageBps) private pure returns (uint256) {
        uint256 bySlippage = ExitMath.minOut(amountIn, o.price, slippageBps);
        uint256 byFloor = ExitMath.minOut(amountIn, o.floorPrice, 0);
        return bySlippage > byFloor ? bySlippage : byFloor;
    }

    /// @return ok True when the swap succeeded.
    function _attempt(ExitOrder memory o, uint8 step, uint256 amountIn, uint256 minOut) private returns (bool ok) {
        if (step != STEP_FULL && gasleft() < GAS_PER_ATTEMPT) {
            emit ExitOutOfGas(o.token, o.user, o.phase, step);
            return false;
        }
        try this.executeSwap{gas: SWAP_GAS}(o.token, o.user, amountIn, minOut) returns (uint256 amountOut) {
            emit ExitExecuted(o.token, o.user, o.phase, step, amountIn, amountOut, minOut);
            return true;
        } catch {
            emit ExitFailed(o.token, o.user, o.phase, step, amountIn, minOut);
            return false;
        }
    }

    function _balanceOf(address token, address user) private view returns (uint256) {
        return _readUint(token, abi.encodeCall(IERC20.balanceOf, (user)));
    }

    function _allowanceOf(address token, address user) private view returns (uint256) {
        return _readUint(token, abi.encodeCall(IERC20.allowance, (user, address(this))));
    }

    /// @dev Reads one word from `token` with capped gas. A revert, short return data, or a gas-burning token reads as
    ///      zero, so it cannot revert or starve the callback (a try/catch would not catch malformed return data).
    function _readUint(address token, bytes memory data) private view returns (uint256 value) {
        (bool ok, bytes memory ret) = token.staticcall{gas: VIEW_GAS}(data);
        if (!ok || ret.length < 32) return 0;
        value = abi.decode(ret, (uint256));
    }
}
