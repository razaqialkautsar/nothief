// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {AbstractReactive} from "@reactive/src/base/AbstractReactive.sol";
import {ISystemContract} from "@reactive/src/interfaces/ISystemContract.sol";
import {IAlarmExecutor} from "../interfaces/IAlarmExecutor.sol";
import {ExitMath} from "../libraries/ExitMath.sol";

/// @title AlarmReactive
/// @notice nothief's watcher on Reactive Lasna (PRD.md sections 7.4, 7.5 and 8.1). It keeps each registered token's
///         LayerZero trust baselines (peer and delegate) on Base Sepolia and chain X, and the token's reference price
///         from its Base pool. When a peer or delegate changes from its baseline it asks `AlarmExecutor` on Base, through
///         a callback, to exit the token's registered holders to the stablecoin. It then keeps the exit going batch by
///         batch from the executor's `Progress` events (no keeper), and watches for the confirming `OFTReceived` (S2).
/// @dev Omni API. `react()` never reverts to filter logs (reverts are charged in full): every log is checked for its
///      emitter, topic0, topic count and data length, and ignored when it does not match. Log data is decoded as raw
///      words, never through abi address validation, so dirty input cannot make `react()` revert.
///      Each subscription with a topic filter goes through one helper per direction pair, so subscribe and unsubscribe
///      always send the same six arguments (unsubscribe silently fails otherwise).
contract AlarmReactive is AbstractReactive {
    // ---------------------------------------------------------------------------------------------------------------
    // Constants
    // ---------------------------------------------------------------------------------------------------------------

    /// @notice Reactive drops callback requests with a gas limit below this value.
    uint64 public constant MIN_CALLBACK_GAS_LIMIT = 100_000;

    /// @notice Starting callback gas limit, owner-adjustable. The limit covers the whole proxy tx, about 176,000 of it is
    ///         proxy overhead (G1 run 1, 26 Nov 2026), and the rest is one executor batch. 1,000,000 is a placeholder
    ///         until gate G4 measures a batch; set it from that measurement before the drills.
    uint64 public constant DEFAULT_CALLBACK_GAS_LIMIT = 1_000_000;

    /// @notice Alarm reasons sent to `onAlarm`: what changed and on which chain.
    uint8 public constant REASON_PEER_BASE = 1;
    uint8 public constant REASON_PEER_X = 2;
    uint8 public constant REASON_DELEGATE_BASE = 3;
    uint8 public constant REASON_DELEGATE_X = 4;

    /// @notice Exit phases, shared with `IAlarmExecutor.Progress` and `ExitCompleted`.
    uint8 public constant PHASE_NONE = 0;
    uint8 public constant PHASE_ALARM = 1;
    uint8 public constant PHASE_CONFIRM = 2;

    /// @notice topic0 values of the events this contract reacts to. LayerZero and Uniswap signatures are from their
    ///         sources (`OAppCore.sol`, `EndpointV2.sol`, `OFTCore.sol`, Uniswap v3 `IUniswapV3PoolEvents.sol`); the
    ///         hashes match PRD.md section 20.2.
    uint256 public constant REGISTERED_TOPIC0 =
        uint256(keccak256("Registered(address,address,uint32,uint32,address,bytes32,address)"));
    uint256 public constant PROGRESS_TOPIC0 = uint256(keccak256("Progress(address,uint8,uint256)"));
    uint256 public constant EXIT_COMPLETED_TOPIC0 = uint256(keccak256("ExitCompleted(address,uint8)"));
    uint256 public constant BASELINE_TOPIC0 = uint256(keccak256("Baseline(address,uint32,bytes32,address)"));
    uint256 public constant PEER_SET_TOPIC0 = uint256(keccak256("PeerSet(uint32,bytes32)"));
    uint256 public constant DELEGATE_SET_TOPIC0 = uint256(keccak256("DelegateSet(address,address)"));
    uint256 public constant OFT_RECEIVED_TOPIC0 = uint256(keccak256("OFTReceived(bytes32,uint32,address,uint256)"));
    uint256 public constant SWAP_TOPIC0 =
        uint256(keccak256("Swap(address,address,int256,int256,uint160,uint128,int24)"));

    /// @dev Number of topics per event (`LogRecord.opCode`), including topic0.
    uint256 private constant ONE_TOPIC = 1;
    uint256 private constant TWO_TOPICS = 2;
    uint256 private constant THREE_TOPICS = 3;
    /// @dev ABI size of one static word in `LogRecord.data`.
    uint256 private constant WORD = 32;
    /// @dev Static words in each event's data.
    uint256 private constant REGISTERED_WORDS = 5; // eidBase, eidX, pool, peerBase, delegateBase
    uint256 private constant PROGRESS_WORDS = 2; // phase, nextCursor
    uint256 private constant EXIT_COMPLETED_WORDS = 1; // phase
    uint256 private constant BASELINE_WORDS = 2; // peer, delegate
    uint256 private constant PEER_SET_WORDS = 2; // eid, peer
    uint256 private constant DELEGATE_SET_WORDS = 2; // sender, delegate
    uint256 private constant OFT_RECEIVED_WORDS = 2; // srcEid, amountReceivedLD
    uint256 private constant SWAP_WORDS = 5; // amount0, amount1, sqrtPriceX96, liquidity, tick
    /// @dev Position of sqrtPriceX96 in the `Swap` data.
    uint256 private constant SWAP_SQRT_PRICE_WORD = 2;

    // ---------------------------------------------------------------------------------------------------------------
    // Types and storage
    // ---------------------------------------------------------------------------------------------------------------

    /// @notice What `AlarmReactive` knows about a registered Base token. Set by the first `Registered` for that token.
    struct Pair {
        address tokenX; // the token on chain X, from the low 160 bits of `peerBase`
        uint32 eidBase;
        uint32 eidX;
        address pool; // Uniswap v3 pool on Base, price source
        bool tokenIsToken0; // pool token order, for `ExitMath.priceFromSqrtPriceX96`
    }

    struct PeerBaseline {
        bytes32 peer;
        bool exists;
    }

    struct DelegateBaseline {
        address delegate;
        bool exists;
    }

    struct RefPrice {
        uint256 price; // `ExitMath` units, 0 when unknown
        uint256 timestamp; // Lasna block.timestamp when stored (`LogRecord` has no origin timestamp)
    }

    /// @notice Exit run of a token. Only one run per token at a time, so a second alarm cannot start a parallel run that
    ///         would sell a partial-portion user twice.
    struct ExitRun {
        uint8 phase; // PHASE_*
        uint8 reason; // reason of the alarm that started the alarm phase
        bool confirmPending; // S2 confirmed while the alarm phase was still running
    }

    /// @notice S2 watch: after a peer alarm, the first `OFTReceived` on `token` (on `chainId`) from `srcEid` confirms the
    ///         attack (F4).
    struct S2Watch {
        uint256 chainId;
        address token;
        uint32 srcEid;
        bool armed;
    }

    /// @notice Account allowed to configure the contract.
    address public immutable OWNER;

    /// @notice Chain IDs of Base Sepolia (executor, pool, Base token) and chain X.
    uint256 public immutable BASE_CHAIN_ID;
    uint256 public immutable X_CHAIN_ID;

    /// @notice LayerZero EndpointV2 on each chain (source of `DelegateSet`).
    address public immutable BASE_ENDPOINT;
    address public immutable X_ENDPOINT;

    /// @notice `BaselineReporter` on chain X.
    address public immutable REPORTER;

    /// @notice Stablecoin on Base the executor sells into (pool token order is derived from it).
    address public immutable STABLECOIN;

    /// @notice `AlarmExecutor` on Base. Set once by the owner (deploy order: reactive, executor, then this setter).
    address public executor;

    /// @notice Gas limit sent with every callback request.
    uint64 public callbackGasLimit = DEFAULT_CALLBACK_GAS_LIMIT;

    mapping(address baseToken => Pair) public pairs;
    /// @notice Tracked token on a chain -> its Base token. Zero when untracked.
    mapping(uint256 chainId => mapping(address token => address baseToken)) public baseTokenOf;
    /// @notice Pool on Base -> the Base token it prices.
    mapping(address pool => address baseToken) public baseTokenOfPool;

    mapping(uint256 chainId => mapping(address token => mapping(uint32 eid => PeerBaseline))) public peerBaseline;
    mapping(uint256 chainId => mapping(address token => DelegateBaseline)) public delegateBaseline;

    mapping(address baseToken => RefPrice) public refPrice;
    mapping(address baseToken => ExitRun) public exitRun;
    mapping(address baseToken => S2Watch) public s2Watch;

    /// @notice Chain-X tokens whose `Baseline` subscription is active (subscriptions cannot be read on-chain).
    mapping(address tokenX => bool) public awaitingBaseline;

    // ---------------------------------------------------------------------------------------------------------------
    // Events and errors
    // ---------------------------------------------------------------------------------------------------------------

    event ExecutorSet(address indexed executor);
    event CallbackGasLimitSet(uint64 gasLimit);
    event Withdrawn(address indexed to, uint256 amount);

    event Subscribed(
        uint256 indexed chainId, address indexed emitter, uint256 indexed topic0, uint256 topic1, uint256 topic2
    );
    event Unsubscribed(
        uint256 indexed chainId, address indexed emitter, uint256 indexed topic0, uint256 topic1, uint256 topic2
    );

    event TokenTracked(address indexed baseToken, address tokenX, uint32 eidBase, uint32 eidX, address pool);
    event PeerBaselineSet(uint256 indexed chainId, address indexed token, uint32 indexed eid, bytes32 peer);
    event DelegateBaselineSet(uint256 indexed chainId, address indexed token, address delegate);
    event RefPriceUpdated(address indexed baseToken, uint256 price, uint256 timestamp);

    /// @notice A trust setting changed from its baseline (or had none). `exitStarted` is false when a run was already
    ///         active and this alarm only updated the baseline.
    event Alarm(address indexed baseToken, uint8 indexed reason, uint256 indexed chainId, bool exitStarted);
    event S2Armed(address indexed baseToken, uint256 indexed chainId, address token, uint32 srcEid);
    event S2Confirmed(address indexed baseToken, uint256 indexed chainId, uint32 srcEid, bool exitStarted);
    event ExitRunEnded(address indexed baseToken, uint8 phase);
    /// @notice The owner cleared a stuck run (`resetRun`).
    event RunReset(address indexed baseToken, uint8 phase);

    /// @param originTxHash Hash of the origin-chain tx whose log caused the request, for the latency tool (M14).
    event CallbackRequested(address indexed baseToken, bytes4 indexed selector, uint256 cursor, uint256 originTxHash);

    error NotOwner(address caller);
    error ZeroValue();
    error AlreadySet();
    error GasLimitTooLow(uint64 gasLimit);
    error WithdrawFailed();
    error NoRun(address baseToken);

    // ---------------------------------------------------------------------------------------------------------------
    // Setup
    // ---------------------------------------------------------------------------------------------------------------

    /// @dev Payable so the deploy can fund the contract with lREACT. Addresses come from `deployments/`.
    /// @param baseChainId Base Sepolia chain ID.
    /// @param xChainId Chain-X chain ID.
    /// @param baseEndpoint LayerZero EndpointV2 on Base Sepolia.
    /// @param xEndpoint LayerZero EndpointV2 on chain X.
    /// @param reporter `BaselineReporter` on chain X.
    /// @param stablecoin Stablecoin on Base Sepolia.
    constructor(
        uint256 baseChainId,
        uint256 xChainId,
        address baseEndpoint,
        address xEndpoint,
        address reporter,
        address stablecoin
    ) payable {
        if (
            baseChainId == 0 || xChainId == 0 || baseEndpoint == address(0) || xEndpoint == address(0)
                || reporter == address(0) || stablecoin == address(0)
        ) revert ZeroValue();
        OWNER = msg.sender;
        BASE_CHAIN_ID = baseChainId;
        X_CHAIN_ID = xChainId;
        BASE_ENDPOINT = baseEndpoint;
        X_ENDPOINT = xEndpoint;
        REPORTER = reporter;
        STABLECOIN = stablecoin;
    }

    modifier onlyOwner() {
        if (msg.sender != OWNER) revert NotOwner(msg.sender);
        _;
    }

    /// @notice One-time setup after `AlarmExecutor` is deployed. Adds the static subscriptions: the executor's
    ///         `Registered`, `Progress` and `ExitCompleted`, and `DelegateSet` on both endpoints (endpoint-wide, because
    ///         `DelegateSet` has no indexed params; `react()` filters the sender).
    /// @param executor_ `AlarmExecutor` on Base Sepolia.
    function setExecutor(address executor_) external onlyOwner {
        if (executor != address(0)) revert AlreadySet();
        if (executor_ == address(0)) revert ZeroValue();
        executor = executor_;
        emit ExecutorSet(executor_);

        _subscribe(BASE_CHAIN_ID, executor_, REGISTERED_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
        _subscribe(BASE_CHAIN_ID, executor_, PROGRESS_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
        _subscribe(BASE_CHAIN_ID, executor_, EXIT_COMPLETED_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
        _subscribe(BASE_CHAIN_ID, BASE_ENDPOINT, DELEGATE_SET_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
        _subscribe(X_CHAIN_ID, X_ENDPOINT, DELEGATE_SET_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
    }

    /// @notice Sets the gas limit sent with later callback requests.
    /// @param gasLimit New limit, at least `MIN_CALLBACK_GAS_LIMIT`.
    function setCallbackGasLimit(uint64 gasLimit) external onlyOwner {
        if (gasLimit < MIN_CALLBACK_GAS_LIMIT) revert GasLimitTooLow(gasLimit);
        callbackGasLimit = gasLimit;
        emit CallbackGasLimitSet(gasLimit);
    }

    /// @notice Returns unused lREACT to the owner. This contract holds no user funds, only its own gas balance.
    /// @param amount Amount in wei.
    function withdraw(uint256 amount) external onlyOwner {
        (bool ok,) = payable(OWNER).call{value: amount}("");
        if (!ok) revert WithdrawFailed();
        emit Withdrawn(OWNER, amount);
    }

    /// @notice Clears a stuck exit run so the next alarm can start a new one. A run gets stuck when its `ExitCompleted`
    ///         is never processed: events that arrive while this contract is in debt are dropped, not replayed
    ///         (docs/gates.md, "AlarmReactive on testnet", finding 2). Baselines and the S2 watch are kept.
    /// @dev Use only after checking on Base Sepolia that the executor is not still running that token's exit, or a new
    ///      alarm could start a second run beside it.
    /// @param baseToken Base Sepolia token whose run is cleared.
    function resetRun(address baseToken) external onlyOwner {
        ExitRun storage run = exitRun[baseToken];
        if (run.phase == PHASE_NONE) revert NoRun(baseToken);
        emit RunReset(baseToken, run.phase);
        run.phase = PHASE_NONE;
        run.confirmPending = false;
    }

    /// @notice Pays any debt to the system contract from this contract's balance. Anyone may call it.
    function coverDebt() external {
        _coverDebt();
    }

    // ---------------------------------------------------------------------------------------------------------------
    // react()
    // ---------------------------------------------------------------------------------------------------------------

    /// @notice Entry point for subscribed logs. Only the system contract may call it. Never reverts on unknown input.
    /// @param log The log record.
    function react(LogRecord calldata log) external onlySystem {
        uint256 topic0 = log.topic0;
        if (log.chainId == BASE_CHAIN_ID && log.contractAddress == executor && executor != address(0)) {
            if (topic0 == REGISTERED_TOPIC0) _onRegistered(log);
            else if (topic0 == PROGRESS_TOPIC0) _onProgress(log);
            else if (topic0 == EXIT_COMPLETED_TOPIC0) _onExitCompleted(log);
        } else if (topic0 == DELEGATE_SET_TOPIC0) {
            _onDelegateSet(log);
        } else if (topic0 == PEER_SET_TOPIC0) {
            _onPeerSet(log);
        } else if (topic0 == SWAP_TOPIC0) {
            _onSwap(log);
        } else if (topic0 == BASELINE_TOPIC0) {
            _onBaseline(log);
        } else if (topic0 == OFT_RECEIVED_TOPIC0) {
            _onOftReceived(log);
        }
    }

    /// @dev F1 step 6. The first registration of a token stores its pair and Base baselines and adds its dynamic
    ///      subscriptions. Later registrations of the same token are checked against the baselines like any change.
    function _onRegistered(LogRecord calldata log) private {
        if (log.opCode != THREE_TOPICS || log.data.length != REGISTERED_WORDS * WORD) return;
        address baseToken = _addr(log.topic2);
        uint32 eidBase = uint32(_word(log.data, 0));
        uint32 eidX = uint32(_word(log.data, 1));
        address pool = _addr(_word(log.data, 2));
        // The chain-X token is the Base token's peer for eidX, read on-chain by the executor. A zero peer means the
        // registration names an EID the token is not wired to, so there is nothing to watch on chain X.
        address tokenX = _addr(_word(log.data, 3));
        if (baseToken == address(0) || tokenX == address(0) || pool == address(0)) return;

        Pair memory pair = pairs[baseToken];
        if (pair.tokenX == address(0)) {
            if (!_track(baseToken, tokenX, eidBase, eidX, pool)) return;
        } else if (pair.eidX != eidX || pair.eidBase != eidBase) {
            // Different EIDs than the tracked pair: not comparable, and the first registration wins.
            return;
        }
        _checkPeer(BASE_CHAIN_ID, baseToken, eidX, bytes32(_word(log.data, 3)), false, log.txHash);
        _checkDelegate(BASE_CHAIN_ID, baseToken, _addr(_word(log.data, 4)), false, log.txHash);
    }

    /// @return tracked False when the chain-X token or pool already belongs to another pair (not tracked twice).
    function _track(address baseToken, address tokenX, uint32 eidBase, uint32 eidX, address pool)
        private
        returns (bool tracked)
    {
        if (baseTokenOf[X_CHAIN_ID][tokenX] != address(0) || baseTokenOfPool[pool] != address(0)) return false;
        pairs[baseToken] =
            Pair({tokenX: tokenX, eidBase: eidBase, eidX: eidX, pool: pool, tokenIsToken0: baseToken < STABLECOIN});
        baseTokenOf[BASE_CHAIN_ID][baseToken] = baseToken;
        baseTokenOf[X_CHAIN_ID][tokenX] = baseToken;
        baseTokenOfPool[pool] = baseToken;
        emit TokenTracked(baseToken, tokenX, eidBase, eidX, pool);

        _subscribe(BASE_CHAIN_ID, baseToken, PEER_SET_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
        _subscribe(X_CHAIN_ID, tokenX, PEER_SET_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
        _subscribe(BASE_CHAIN_ID, pool, SWAP_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE);
        awaitingBaseline[tokenX] = true;
        _setBaselineSubscription(tokenX, eidBase, true);
        return true;
    }

    /// @dev F1 step 7. Only the first `Baseline` for a chain-X token is awaited; the subscription filters both the token
    ///      and Base's EID, and is removed after it arrives, so spam `report()` calls cannot drain lREACT.
    function _onBaseline(LogRecord calldata log) private {
        if (log.chainId != X_CHAIN_ID || log.contractAddress != REPORTER) return;
        if (log.opCode != THREE_TOPICS || log.data.length != BASELINE_WORDS * WORD) return;
        address tokenX = _addr(log.topic1);
        address baseToken = baseTokenOf[X_CHAIN_ID][tokenX];
        if (!awaitingBaseline[tokenX] || baseToken == address(0)) return;
        uint32 eidBase = pairs[baseToken].eidBase;
        if (uint32(log.topic2) != eidBase || log.topic2 > type(uint32).max) return;

        awaitingBaseline[tokenX] = false;
        _setBaselineSubscription(tokenX, eidBase, false);
        _checkPeer(X_CHAIN_ID, tokenX, eidBase, bytes32(_word(log.data, 0)), false, log.txHash);
        _checkDelegate(X_CHAIN_ID, tokenX, _addr(_word(log.data, 1)), false, log.txHash);
    }

    /// @dev F2 (S1). `PeerSet(uint32 eid, bytes32 peer)` has no indexed params. A peer for an EID with no baseline is an
    ///      alarm (M4), so adding a new remote chain is caught too.
    function _onPeerSet(LogRecord calldata log) private {
        if (log.opCode != ONE_TOPIC || log.data.length != PEER_SET_WORDS * WORD) return;
        address baseToken = baseTokenOf[log.chainId][log.contractAddress];
        if (baseToken == address(0)) return;
        uint256 eidWord = _word(log.data, 0);
        if (eidWord > type(uint32).max) return;
        // Safe: values above uint32 were rejected on the line above.
        // forge-lint: disable-next-line(unsafe-typecast)
        uint32 eid = uint32(eidWord);
        bytes32 peer = bytes32(_word(log.data, 1));
        bool alarmed = _checkPeer(log.chainId, log.contractAddress, eid, peer, true, log.txHash);
        if (alarmed) _armS2(baseToken, log.chainId, log.contractAddress, eid);
    }

    /// @dev F2 (delegate). `DelegateSet(address sender, address delegate)` comes from the endpoint for every OApp, so the
    ///      sender is filtered here against tracked tokens.
    function _onDelegateSet(LogRecord calldata log) private {
        bool fromEndpoint = (log.chainId == BASE_CHAIN_ID && log.contractAddress == BASE_ENDPOINT)
            || (log.chainId == X_CHAIN_ID && log.contractAddress == X_ENDPOINT);
        if (!fromEndpoint || log.opCode != ONE_TOPIC || log.data.length != DELEGATE_SET_WORDS * WORD) return;
        address sender = _addr(_word(log.data, 0));
        if (baseTokenOf[log.chainId][sender] == address(0)) return;
        _checkDelegate(log.chainId, sender, _addr(_word(log.data, 1)), true, log.txHash);
    }

    /// @dev M8. Uniswap v3 `Swap(address indexed sender, address indexed recipient, int256, int256, uint160
    ///      sqrtPriceX96, uint128, int24)`. The sqrtPriceX96 word is passed untruncated; `ExitMath` returns 0 for
    ///      anything outside the Uniswap bounds, and 0 is stored as "no reference".
    function _onSwap(LogRecord calldata log) private {
        if (log.chainId != BASE_CHAIN_ID || log.opCode != THREE_TOPICS || log.data.length != SWAP_WORDS * WORD) return;
        address baseToken = baseTokenOfPool[log.contractAddress];
        if (baseToken == address(0)) return;
        uint256 price =
            ExitMath.priceFromSqrtPriceX96(_word(log.data, SWAP_SQRT_PRICE_WORD), pairs[baseToken].tokenIsToken0);
        refPrice[baseToken] = RefPrice({price: price, timestamp: block.timestamp});
        emit RefPriceUpdated(baseToken, price, block.timestamp);
    }

    /// @dev F4 (S2). `OFTReceived(bytes32 indexed guid, uint32 srcEid, address indexed toAddress, uint256 amount)`.
    function _onOftReceived(LogRecord calldata log) private {
        if (log.opCode != THREE_TOPICS || log.data.length != OFT_RECEIVED_WORDS * WORD) return;
        address baseToken = baseTokenOf[log.chainId][log.contractAddress];
        if (baseToken == address(0)) return;
        S2Watch memory w = s2Watch[baseToken];
        if (!w.armed || w.chainId != log.chainId || w.token != log.contractAddress) return;
        if (_word(log.data, 0) != w.srcEid) return;

        s2Watch[baseToken].armed = false;
        _setS2Subscription(w.chainId, w.token, false);

        ExitRun storage run = exitRun[baseToken];
        bool started;
        if (run.phase == PHASE_NONE) {
            run.phase = PHASE_CONFIRM;
            _requestConfirm(baseToken, 0, log.txHash);
            started = true;
        } else if (run.phase == PHASE_ALARM) {
            run.confirmPending = true;
        }
        emit S2Confirmed(baseToken, log.chainId, w.srcEid, started);
    }

    /// @dev F3 step 7. Keeperless continuation: the executor's `Progress` requests the next batch of the active phase.
    function _onProgress(LogRecord calldata log) private {
        if (log.opCode != TWO_TOPICS || log.data.length != PROGRESS_WORDS * WORD) return;
        address baseToken = _addr(log.topic1);
        ExitRun memory run = exitRun[baseToken];
        uint256 phase = _word(log.data, 0);
        if (run.phase == PHASE_NONE || phase != run.phase) return;
        uint256 cursor = _word(log.data, 1);
        if (run.phase == PHASE_ALARM) _requestAlarm(baseToken, run.reason, cursor, log.txHash);
        else _requestConfirm(baseToken, cursor, log.txHash);
    }

    /// @dev Ends the active phase. A confirmation that arrived during the alarm phase starts right after it.
    function _onExitCompleted(LogRecord calldata log) private {
        if (log.opCode != TWO_TOPICS || log.data.length != EXIT_COMPLETED_WORDS * WORD) return;
        address baseToken = _addr(log.topic1);
        ExitRun storage run = exitRun[baseToken];
        if (run.phase == PHASE_NONE || _word(log.data, 0) != run.phase) return;

        emit ExitRunEnded(baseToken, run.phase);
        if (run.phase == PHASE_ALARM && run.confirmPending) {
            run.phase = PHASE_CONFIRM;
            run.confirmPending = false;
            _requestConfirm(baseToken, 0, log.txHash);
        } else {
            run.phase = PHASE_NONE;
            run.confirmPending = false;
        }
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Baseline comparison (F2 step 2)
    // ---------------------------------------------------------------------------------------------------------------

    /// @dev `fromChange` is true for a live change event (`PeerSet`), false for a baseline source (`Registered`,
    ///      `Baseline`). Equal value: ignore. No baseline: a change is an alarm, a baseline source is stored. Different
    ///      value: alarm and the new value becomes the baseline (a baseline source never silently overwrites).
    /// @return alarmed True when an alarm fired.
    function _checkPeer(uint256 chainId, address token, uint32 eid, bytes32 peer, bool fromChange, uint256 originTxHash)
        private
        returns (bool alarmed)
    {
        PeerBaseline storage b = peerBaseline[chainId][token][eid];
        if (b.exists && b.peer == peer) return false;
        alarmed = b.exists || fromChange;
        b.peer = peer;
        b.exists = true;
        emit PeerBaselineSet(chainId, token, eid, peer);
        if (alarmed) {
            uint8 reason = chainId == BASE_CHAIN_ID ? REASON_PEER_BASE : REASON_PEER_X;
            _alarm(baseTokenOf[chainId][token], reason, chainId, originTxHash);
        }
    }

    /// @dev Same rule as `_checkPeer`, for the delegate.
    function _checkDelegate(uint256 chainId, address token, address delegate, bool fromChange, uint256 originTxHash)
        private
    {
        DelegateBaseline storage b = delegateBaseline[chainId][token];
        if (b.exists && b.delegate == delegate) return;
        bool alarmed = b.exists || fromChange;
        b.delegate = delegate;
        b.exists = true;
        emit DelegateBaselineSet(chainId, token, delegate);
        if (alarmed) {
            uint8 reason = chainId == BASE_CHAIN_ID ? REASON_DELEGATE_BASE : REASON_DELEGATE_X;
            _alarm(baseTokenOf[chainId][token], reason, chainId, originTxHash);
        }
    }

    /// @dev Starts the alarm phase unless a run is already active.
    function _alarm(address baseToken, uint8 reason, uint256 chainId, uint256 originTxHash) private {
        ExitRun storage run = exitRun[baseToken];
        bool start = run.phase == PHASE_NONE;
        if (start) {
            run.phase = PHASE_ALARM;
            run.reason = reason;
            _requestAlarm(baseToken, reason, 0, originTxHash);
        }
        emit Alarm(baseToken, reason, chainId, start);
    }

    /// @dev F2 step 4. One S2 watch per token; a later peer alarm while one is armed keeps the first.
    function _armS2(address baseToken, uint256 chainId, address token, uint32 srcEid) private {
        if (s2Watch[baseToken].armed) return;
        s2Watch[baseToken] = S2Watch({chainId: chainId, token: token, srcEid: srcEid, armed: true});
        _setS2Subscription(chainId, token, true);
        emit S2Armed(baseToken, chainId, token, srcEid);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Callbacks and subscriptions
    // ---------------------------------------------------------------------------------------------------------------

    function _requestAlarm(address baseToken, uint8 reason, uint256 cursor, uint256 originTxHash) private {
        RefPrice memory p = refPrice[baseToken];
        _requestCallback(
            baseToken,
            abi.encodeCall(IAlarmExecutor.onAlarm, (address(0), baseToken, reason, p.price, p.timestamp, cursor)),
            cursor,
            originTxHash
        );
    }

    function _requestConfirm(address baseToken, uint256 cursor, uint256 originTxHash) private {
        _requestCallback(
            baseToken, abi.encodeCall(IAlarmExecutor.onConfirm, (address(0), baseToken, cursor)), cursor, originTxHash
        );
    }

    /// @dev The payload's first argument is `address(0)`; Reactive overwrites it with this contract's address.
    function _requestCallback(address baseToken, bytes memory payload, uint256 cursor, uint256 originTxHash) private {
        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: BASE_CHAIN_ID, recipient: executor, gasLimit: callbackGasLimit, payload: payload
            })
        );
        // Truncation is intended: the selector is the first four bytes of the payload.
        // forge-lint: disable-next-line(unsafe-typecast)
        emit CallbackRequested(baseToken, bytes4(payload), cursor, originTxHash);
    }

    /// @dev Single source of the six arguments for a chain-X token's `Baseline` subscription.
    function _setBaselineSubscription(address tokenX, uint32 eidBase, bool on) private {
        _setSubscription(X_CHAIN_ID, REPORTER, BASELINE_TOPIC0, uint256(uint160(tokenX)), uint256(eidBase), on);
    }

    /// @dev Single source of the six arguments for an S2 `OFTReceived` subscription. `srcEid` is not indexed, so the
    ///      subscription is per token and `react()` filters the EID.
    function _setS2Subscription(uint256 chainId, address token, bool on) private {
        _setSubscription(chainId, token, OFT_RECEIVED_TOPIC0, REACTIVE_IGNORE, REACTIVE_IGNORE, on);
    }

    function _setSubscription(uint256 chainId, address emitter, uint256 topic0, uint256 topic1, uint256 topic2, bool on)
        private
    {
        if (on) {
            _subscribe(chainId, emitter, topic0, topic1, topic2);
        } else {
            SYSTEM.unsubscribe(chainId, emitter, topic0, topic1, topic2, REACTIVE_IGNORE);
            emit Unsubscribed(chainId, emitter, topic0, topic1, topic2);
        }
    }

    function _subscribe(uint256 chainId, address emitter, uint256 topic0, uint256 topic1, uint256 topic2) private {
        SYSTEM.subscribe(chainId, emitter, topic0, topic1, topic2, REACTIVE_IGNORE);
        emit Subscribed(chainId, emitter, topic0, topic1, topic2);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Decoding helpers (never revert on a length-checked input)
    // ---------------------------------------------------------------------------------------------------------------

    /// @dev Reads static word `i` of `data`. Callers check `data.length` first.
    function _word(bytes calldata data, uint256 i) private pure returns (uint256) {
        return uint256(bytes32(data[i * WORD:(i + 1) * WORD]));
    }

    /// @dev Truncation is intended: an address is the low 160 bits of its ABI word.
    function _addr(uint256 w) private pure returns (address) {
        // forge-lint: disable-next-line(unsafe-typecast)
        return address(uint160(w));
    }
}
