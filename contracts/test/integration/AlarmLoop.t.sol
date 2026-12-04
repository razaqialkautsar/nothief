// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test, Vm} from "forge-std/Test.sol";
import {ISystemContract} from "@reactive/src/interfaces/ISystemContract.sol";
import {IReactive} from "@reactive/src/interfaces/IReactive.sol";
import {AlarmReactive} from "../../src/reactive/AlarmReactive.sol";
import {AlarmExecutor} from "../../src/executor/AlarmExecutor.sol";
import {BaselineReporter} from "../../src/reporter/BaselineReporter.sol";
import {MockSystem} from "../unit/G1Loop.t.sol";
import {MockStable, MockOFT, MockRouter, MockFactory} from "../mocks/AlarmExecutorMocks.sol";

/// @dev LayerZero endpoint stand-in that emits `DelegateSet` like EndpointV2.
contract LoopEndpoint {
    event DelegateSet(address sender, address delegate);

    mapping(address oapp => address) public delegates;

    function setDelegate(address oapp, address delegate) external {
        delegates[oapp] = delegate;
        emit DelegateSet(oapp, delegate);
    }
}

/// @dev OFT stand-in that emits `PeerSet` and `OFTReceived` with the LayerZero V2 signatures.
contract LoopOFT is MockOFT {
    event PeerSet(uint32 eid, bytes32 peer);
    event OFTReceived(bytes32 indexed guid, uint32 srcEid, address indexed toAddress, uint256 amountReceivedLD);

    constructor(address endpoint_) MockOFT(endpoint_) {}

    function setPeerLogged(uint32 eid, bytes32 peer) external {
        this.setPeer(eid, peer);
        emit PeerSet(eid, peer);
    }

    /// @dev What a fake mint from a hijacked peer looks like on the receiving token.
    function fakeReceive(uint32 srcEid, address to, uint256 amount) external {
        this.mint(to, amount);
        emit OFTReceived(keccak256(abi.encode(srcEid, to, amount)), srcEid, to, amount);
    }
}

/// @dev Uniswap v3 pool stand-in that emits `Swap`, the source of `AlarmReactive`'s reference price.
contract LoopPool {
    event Swap(
        address indexed sender,
        address indexed recipient,
        int256 amount0,
        int256 amount1,
        uint160 sqrtPriceX96,
        uint128 liquidity,
        int24 tick
    );

    function swapAt(uint160 sqrtPriceX96) external {
        emit Swap(msg.sender, msg.sender, 1, -1, sqrtPriceX96, 1, 0);
    }
}

/// @notice End-to-end loop of `AlarmReactive` (Lasna) and `AlarmExecutor` (Base) in one EVM.
/// @dev The relay plays Reactive Network: a log reaches `react()` only if an active subscription matches it (exact
///      match, `REACTIVE_IGNORE` as wildcard, unsubscribes honoured), and every callback request is delivered to its
///      recipient as the callback proxy, with `address(0)` replaced by the reactive address and the gas limit minus
///      the proxy overhead measured in G1. Nothing is hand-fed: every log comes from a contract call.
///      A rehearsal of the contract logic, not testnet evidence (no real delivery, fees or latency).
contract AlarmLoopTest is Test {
    address internal constant SYSTEM = 0x8888888888888888888888888888888888888888;
    uint256 internal constant REACTIVE_IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;
    address internal constant PROXY = address(0x9A0);
    uint256 internal constant BASE = 84532;
    uint256 internal constant ETH = 11155111;
    uint32 internal constant EID_BASE = 40245;
    uint32 internal constant EID_X = 40161;
    uint24 internal constant FEE = 3000;
    /// @dev docs/gates.md, G1 finding 1.
    uint256 internal constant PROXY_OVERHEAD = 176_000;
    /// @dev 1 token (18 decimals) = 1 USDC (6 decimals) in the `ExitMath` unit.
    uint256 internal constant ONE_USDC_PRICE = 1e24;
    uint256 internal constant HOLDING = 1_000e18;
    uint256 internal constant MAX_ROUNDS = 100;
    uint256 internal constant Q96 = 2 ** 96;

    address internal immutable DELEGATE = makeAddr("delegate");
    address internal immutable ATTACKER = makeAddr("attacker");

    MockSystem internal sys;
    LoopEndpoint internal baseEndpoint;
    LoopEndpoint internal xEndpoint;
    LoopOFT internal baseToken;
    LoopOFT internal tokenX;
    LoopPool internal pool;
    BaselineReporter internal reporter;
    MockStable internal stable;
    MockRouter internal router;
    MockFactory internal factory;
    AlarmReactive internal reactive;
    AlarmExecutor internal exec;

    mapping(address emitter => uint256 chainId) internal chainOf;
    uint256 internal handledRequests;
    uint256 internal callbacksDelivered;
    uint256 internal callbacksFailed;
    uint256 internal reactsReverted;
    uint256 internal reactsDelivered;
    uint256 internal logCounter;

    function setUp() public {
        vm.etch(SYSTEM, address(new MockSystem()).code);
        sys = MockSystem(payable(SYSTEM));

        baseEndpoint = new LoopEndpoint();
        xEndpoint = new LoopEndpoint();
        baseToken = new LoopOFT(address(baseEndpoint));
        tokenX = new LoopOFT(address(xEndpoint));
        pool = new LoopPool();
        reporter = new BaselineReporter(address(xEndpoint));
        stable = new MockStable();
        router = new MockRouter(stable);
        factory = new MockFactory();

        reactive =
            new AlarmReactive(BASE, ETH, address(baseEndpoint), address(xEndpoint), address(reporter), address(stable));
        exec = new AlarmExecutor(
            PROXY,
            address(reactive),
            address(baseEndpoint),
            EID_BASE,
            address(factory),
            address(router),
            address(stable),
            FEE
        );
        reactive.setExecutor(address(exec));

        // The legitimate wiring, before anyone watches.
        baseToken.setPeer(EID_X, _b32(address(tokenX)));
        tokenX.setPeer(EID_BASE, _b32(address(baseToken)));
        baseEndpoint.setDelegate(address(baseToken), DELEGATE);
        xEndpoint.setDelegate(address(tokenX), DELEGATE);
        factory.setPool(address(baseToken), address(stable), address(pool));
        baseToken.watch(address(exec), address(router));
        router.setRate(ONE_USDC_PRICE);

        chainOf[address(exec)] = BASE;
        chainOf[address(baseToken)] = BASE;
        chainOf[address(pool)] = BASE;
        chainOf[address(baseEndpoint)] = BASE;
        chainOf[address(tokenX)] = ETH;
        chainOf[address(reporter)] = ETH;
        chainOf[address(xEndpoint)] = ETH;

        vm.recordLogs();
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Relay (plays Reactive Network)
    // ---------------------------------------------------------------------------------------------------------------

    /// @dev Delivers logs and callbacks until nothing new happens.
    function _settle() internal {
        for (uint256 round; round < MAX_ROUNDS; ++round) {
            Vm.Log[] memory logs = vm.getRecordedLogs();
            for (uint256 i; i < logs.length; ++i) {
                uint256 chainId = chainOf[logs[i].emitter];
                if (chainId != 0 && _subscribed(chainId, logs[i])) _react(chainId, logs[i]);
            }
            uint256 requests = sys.requestCount();
            if (logs.length == 0 && requests == handledRequests) return;
            for (; handledRequests < requests; ++handledRequests) {
                _deliver(sys.request(handledRequests));
            }
        }
        revert("relay did not settle");
    }

    function _react(uint256 chainId, Vm.Log memory l) internal {
        IReactive.LogRecord memory log;
        log.chainId = chainId;
        log.contractAddress = l.emitter;
        log.opCode = l.topics.length;
        if (l.topics.length > 0) log.topic0 = uint256(l.topics[0]);
        if (l.topics.length > 1) log.topic1 = uint256(l.topics[1]);
        if (l.topics.length > 2) log.topic2 = uint256(l.topics[2]);
        if (l.topics.length > 3) log.topic3 = uint256(l.topics[3]);
        log.data = l.data;
        log.txHash = uint256(keccak256(abi.encode(++logCounter)));
        ++reactsDelivered;
        vm.prank(SYSTEM);
        (bool ok,) = address(reactive).call(abi.encodeCall(AlarmReactive.react, (log)));
        if (!ok) ++reactsReverted;
    }

    function _deliver(ISystemContract.CallbackConfiguration_V_1_0 memory c) internal {
        assertEq(c.chainId, BASE, "callback chain");
        assertEq(c.recipient, address(exec), "callback recipient");
        assertGe(c.gasLimit, 100_000, "callback gas limit");
        bytes memory payload = c.payload;
        address rvm = address(reactive);
        assembly ("memory-safe") {
            mstore(add(payload, 36), rvm)
        }
        ++callbacksDelivered;
        vm.prank(PROXY);
        (bool ok,) = address(exec).call{gas: c.gasLimit - PROXY_OVERHEAD}(payload);
        if (!ok) ++callbacksFailed;
    }

    /// @dev True if an active subscription (subscribed more often than unsubscribed, six exact arguments) matches.
    function _subscribed(uint256 chainId, Vm.Log memory l) internal view returns (bool) {
        uint256[4] memory t;
        for (uint256 i; i < l.topics.length && i < 4; ++i) {
            t[i] = uint256(l.topics[i]);
        }
        uint256 n = sys.subCount();
        for (uint256 i; i < n; ++i) {
            (uint256 c, address e, uint256 t0, uint256 t1, uint256 t2, uint256 t3) = sys.subs(i);
            if (c != chainId || e != l.emitter || t0 != t[0]) continue;
            if (!_topicMatch(t1, t[1], l.topics.length > 1) || !_topicMatch(t2, t[2], l.topics.length > 2)) continue;
            if (!_topicMatch(t3, t[3], l.topics.length > 3)) continue;
            if (_count(true, c, e, t0, t1, t2, t3) > _count(false, c, e, t0, t1, t2, t3)) return true;
        }
        return false;
    }

    function _topicMatch(uint256 filter, uint256 topic, bool present) internal pure returns (bool) {
        return filter == REACTIVE_IGNORE || (present && filter == topic);
    }

    function _count(bool subs, uint256 c, address e, uint256 t0, uint256 t1, uint256 t2, uint256 t3)
        internal
        view
        returns (uint256 k)
    {
        uint256 n = subs ? sys.subCount() : sys.unsubCount();
        for (uint256 i; i < n; ++i) {
            (uint256 c2, address e2, uint256 a, uint256 b, uint256 d, uint256 f) = subs ? sys.subs(i) : sys.unsubs(i);
            if (c2 == c && e2 == e && a == t0 && b == t1 && d == t2 && f == t3) ++k;
        }
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Setup steps (F1)
    // ---------------------------------------------------------------------------------------------------------------

    function _b32(address a) internal pure returns (bytes32) {
        return bytes32(uint256(uint160(a)));
    }

    function _holder(uint256 i, uint16 portionBps) internal returns (address h) {
        h = address(uint160(0x10000 + i));
        baseToken.mint(h, HOLDING);
        vm.startPrank(h);
        baseToken.approve(address(exec), type(uint256).max);
        exec.register(
            address(baseToken), EID_X, portionBps, 2_000, AlarmExecutor.FailureMode.SecondCap, ONE_USDC_PRICE / 2
        );
        vm.stopPrank();
    }

    /// @dev sqrtPriceX96 for 1 USDC per token, in the pool's token order.
    function _sqrtPriceOneUsdc() internal view returns (uint160) {
        // token1 raw / token0 raw is 1e6 / 1e18 when the token is token0, else 1e18 / 1e6.
        return address(baseToken) < address(stable) ? uint160(Q96 / 1e6) : uint160(Q96 * 1e6);
    }

    /// @dev Registers holders, lets the reporter publish the chain-X baseline, and sets a reference price.
    function _protect(uint256 holders, uint16 portionBps) internal returns (address[] memory hs) {
        hs = new address[](holders);
        for (uint256 i; i < holders; ++i) {
            hs[i] = _holder(i, portionBps);
        }
        _settle();
        reporter.report(address(tokenX), EID_BASE);
        _settle();
        pool.swapAt(_sqrtPriceOneUsdc());
        _settle();

        (uint256 price,) = reactive.refPrice(address(baseToken));
        assertApproxEqRel(price, ONE_USDC_PRICE, 1e12, "reference price");
        (bytes32 peerX, bool existsX) = reactive.peerBaseline(ETH, address(tokenX), EID_BASE);
        assertTrue(existsX, "chain-X baseline stored");
        assertEq(peerX, _b32(address(baseToken)));
        assertFalse(reactive.awaitingBaseline(address(tokenX)), "Baseline subscription removed");
    }

    function _assertSold(address[] memory hs, uint256 tokensLeft, uint256 usdcEach) internal view {
        for (uint256 i; i < hs.length; ++i) {
            assertEq(baseToken.balanceOf(hs[i]), tokensLeft, "holder tokens");
            assertEq(stable.balanceOf(hs[i]), usdcEach, "holder USDC");
        }
    }

    function _assertClean() internal view {
        assertEq(reactsReverted, 0, "react() reverted");
        assertEq(callbacksFailed, 0, "callback reverted");
        assertEq(router.violations(), 0, "proceeds to the wrong address");
        assertEq(baseToken.violations(), 0, "tokens left the single path");
        assertEq(baseToken.balanceOf(address(exec)), 0);
        assertEq(stable.balanceOf(address(exec)), 0);
        (uint8 phase,,) = reactive.exitRun(address(baseToken));
        assertEq(phase, 0, "exit run ended");
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Scenarios
    // ---------------------------------------------------------------------------------------------------------------

    /// @dev Scenario (b): peer hijacked on Base -> alarm -> every holder sold; then the fake mint (S2) -> remainder.
    function test_loop_scenarioB_peerHijackOnBaseThenFakeMint() public {
        address[] memory hs = _protect(3, 5_000);

        baseToken.setPeerLogged(EID_X, _b32(ATTACKER));
        _settle();
        _assertSold(hs, 500e18, 500e6);
        (,,, bool armed) = reactive.s2Watch(address(baseToken));
        assertTrue(armed, "S2 armed on the hijacked token");

        baseToken.fakeReceive(EID_X, ATTACKER, 1_000_000e18);
        _settle();
        _assertSold(hs, 0, 1_000e6);
        _assertClean();
    }

    /// @dev Scenario (a): peer hijacked on chain X. Holders on Base are sold from the chain-X signal alone.
    function test_loop_scenarioA_peerHijackOnChainX() public {
        address[] memory hs = _protect(2, 10_000);

        tokenX.setPeerLogged(EID_BASE, _b32(ATTACKER));
        _settle();
        _assertSold(hs, 0, 1_000e6);
        (uint256 chainId, address token,, bool armed) = reactive.s2Watch(address(baseToken));
        assertTrue(armed);
        assertEq(chainId, ETH);
        assertEq(token, address(tokenX));
        _assertClean();
    }

    /// @dev Delegate drill on chain X (The Sandbox signal): `DelegateSet` for the chain-X token.
    function test_loop_delegateChangeOnChainX() public {
        address[] memory hs = _protect(2, 10_000);
        xEndpoint.setDelegate(address(tokenX), ATTACKER);
        _settle();
        _assertSold(hs, 0, 1_000e6);
        _assertClean();
    }

    /// @dev M4 false alarm: the same peer set again, and another OApp's `DelegateSet`, sell nothing.
    function test_loop_sameValueAndUnrelatedEventsSellNothing() public {
        address[] memory hs = _protect(2, 10_000);
        baseToken.setPeerLogged(EID_X, _b32(address(tokenX)));
        baseEndpoint.setDelegate(address(0xBEEF), ATTACKER);
        _settle();
        _assertSold(hs, HOLDING, 0);
        assertEq(callbacksDelivered, 0, "no callback");
        _assertClean();
    }

    /// @dev M6 keeperless batching: more holders than one callback serves, continued only by `Progress`.
    function test_loop_manyHoldersAcrossSeveralCallbacks() public {
        address[] memory hs = _protect(12, 10_000);
        baseToken.setPeerLogged(EID_X, _b32(ATTACKER));
        _settle();
        _assertSold(hs, 0, 1_000e6);
        assertGt(callbacksDelivered, 1, "more than one batch");
        _assertClean();
    }

    /// @dev A second alarm while the first run is active does not sell anyone twice.
    function test_loop_secondAlarmDuringARunDoesNotSellTwice() public {
        address[] memory hs = _protect(3, 5_000);
        baseToken.setPeerLogged(EID_X, _b32(ATTACKER));
        xEndpoint.setDelegate(address(tokenX), ATTACKER);
        _settle();
        _assertSold(hs, 500e18, 500e6);
        _assertClean();
    }

    /// @dev The relay honours unsubscribes: after the first baseline, spam `report()` calls never reach `react()`
    ///      (they would cost lREACT on testnet), and swaps in an unrelated pool are not delivered either.
    function test_loop_spamAfterTheFirstBaselineIsNotDelivered() public {
        _protect(1, 10_000);
        uint256 before = reactsDelivered;
        for (uint256 i; i < 5; ++i) {
            reporter.report(address(tokenX), EID_BASE);
        }
        LoopPool otherPool = new LoopPool();
        chainOf[address(otherPool)] = BASE;
        otherPool.swapAt(_sqrtPriceOneUsdc());
        _settle();
        assertEq(reactsDelivered, before, "nothing delivered");
        _assertClean();
    }
}
