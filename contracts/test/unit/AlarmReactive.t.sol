// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test, Vm} from "forge-std/Test.sol";
import {ISystemContract} from "@reactive/src/interfaces/ISystemContract.sol";
import {IReactive} from "@reactive/src/interfaces/IReactive.sol";
import {AlarmReactive} from "../../src/reactive/AlarmReactive.sol";
import {IAlarmExecutor} from "../../src/interfaces/IAlarmExecutor.sol";
import {ExitMath} from "../../src/libraries/ExitMath.sol";
import {MockSystem} from "./G1Loop.t.sol";

/// @notice Emits the executor events exactly as declared in `IAlarmExecutor`, so the tests feed `react()` the real
///         encoding instead of a hand-built one.
contract ExecutorEventEmitter {
    function registered(
        address user,
        address baseToken,
        uint32 eidBase,
        uint32 eidX,
        address pool,
        bytes32 peerBase,
        address delegateBase
    ) external {
        emit IAlarmExecutor.Registered(user, baseToken, eidBase, eidX, pool, peerBase, delegateBase);
    }

    function progress(address baseToken, uint8 phase, uint256 nextCursor) external {
        emit IAlarmExecutor.Progress(baseToken, phase, nextCursor);
    }

    function exitCompleted(address baseToken, uint8 phase) external {
        emit IAlarmExecutor.ExitCompleted(baseToken, phase);
    }
}

contract AlarmReactiveTest is Test {
    address internal constant SYSTEM = 0x8888888888888888888888888888888888888888;
    uint256 internal constant REACTIVE_IGNORE = 0xa65f96fc951c35ead38878e0f0b7a3c744a6f5ccc1476b313353ce31712313ad;
    uint256 internal constant BASE = 84532;
    uint256 internal constant ETH = 11155111;
    uint32 internal constant EID_BASE = 40245;
    uint32 internal constant EID_X = 40161;
    uint32 internal constant EID_OTHER = 40333;
    /// @dev sqrtPriceX96 of exactly 1.0 (token1 raw per token0 raw).
    uint256 internal constant SQRT_PRICE_ONE = 2 ** 96;

    address internal baseEndpoint = makeAddr("baseEndpoint");
    address internal xEndpoint = makeAddr("xEndpoint");
    address internal reporter = makeAddr("baselineReporter");
    address internal stablecoin = address(type(uint160).max); // sorts above every token, so the token is token0
    address internal baseToken = makeAddr("baseToken");
    address internal tokenX = makeAddr("tokenX");
    address internal pool = makeAddr("pool");
    address internal delegate = makeAddr("delegate");
    address internal attacker = makeAddr("attacker");
    address internal user = makeAddr("user");

    MockSystem internal sys;
    AlarmReactive internal reactive;
    ExecutorEventEmitter internal executor;

    function setUp() public {
        vm.etch(SYSTEM, address(new MockSystem()).code);
        sys = MockSystem(payable(SYSTEM));
        reactive = new AlarmReactive(BASE, ETH, baseEndpoint, xEndpoint, reporter, stablecoin);
        executor = new ExecutorEventEmitter();
        reactive.setExecutor(address(executor));
    }

    // ---------------------------------------------------------------- helpers

    function _peer(address a) internal pure returns (bytes32) {
        return bytes32(uint256(uint160(a)));
    }

    function _log(uint256 chainId, address emitter, uint256 opCode, uint256 t0, uint256 t1, uint256 t2, bytes memory d)
        internal
        pure
        returns (IReactive.LogRecord memory log)
    {
        log.chainId = chainId;
        log.contractAddress = emitter;
        log.opCode = opCode;
        log.topic0 = t0;
        log.topic1 = t1;
        log.topic2 = t2;
        log.data = d;
        log.txHash = uint256(keccak256(abi.encode(chainId, emitter, t0, d)));
    }

    function _react(IReactive.LogRecord memory log) internal {
        vm.prank(SYSTEM);
        reactive.react(log);
    }

    /// @dev Runs `call` on the emitter, captures its single log, and delivers it to `react()` as a Base log.
    function _reactExecutor(bytes memory call) internal {
        vm.recordLogs();
        (bool ok,) = address(executor).call(call);
        assertTrue(ok);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 1);
        IReactive.LogRecord memory log;
        log.chainId = BASE;
        log.contractAddress = logs[0].emitter;
        log.opCode = logs[0].topics.length;
        log.topic0 = uint256(logs[0].topics[0]);
        if (logs[0].topics.length > 1) log.topic1 = uint256(logs[0].topics[1]);
        if (logs[0].topics.length > 2) log.topic2 = uint256(logs[0].topics[2]);
        log.data = logs[0].data;
        log.txHash = uint256(keccak256(logs[0].data));
        _react(log);
    }

    function _register() internal {
        _reactExecutor(
            abi.encodeCall(
                ExecutorEventEmitter.registered, (user, baseToken, EID_BASE, EID_X, pool, _peer(tokenX), delegate)
            )
        );
    }

    function _baseline(address token, uint32 eid, bytes32 peer, address del) internal {
        _react(
            _log(
                ETH,
                reporter,
                3,
                reactive.BASELINE_TOPIC0(),
                uint256(uint160(token)),
                eid,
                abi.encode(peer, uint256(uint160(del)))
            )
        );
    }

    function _peerSet(uint256 chainId, address token, uint32 eid, bytes32 peer) internal {
        _react(_log(chainId, token, 1, reactive.PEER_SET_TOPIC0(), 0, 0, abi.encode(uint256(eid), peer)));
    }

    function _delegateSet(uint256 chainId, address endpoint, address sender, address del) internal {
        _react(_log(chainId, endpoint, 1, reactive.DELEGATE_SET_TOPIC0(), 0, 0, abi.encode(sender, del)));
    }

    function _oftReceived(uint256 chainId, address token, uint32 srcEid) internal {
        _react(
            _log(chainId, token, 3, reactive.OFT_RECEIVED_TOPIC0(), 1, uint256(uint160(user)), abi.encode(srcEid, 1e18))
        );
    }

    function _swap(uint256 sqrtPriceX96) internal {
        _react(
            _log(
                BASE,
                pool,
                3,
                reactive.SWAP_TOPIC0(),
                1,
                2,
                abi.encode(int256(1), int256(-1), sqrtPriceX96, uint256(1), int256(0))
            )
        );
    }

    function _phase() internal view returns (uint8 phase) {
        (phase,,) = reactive.exitRun(baseToken);
    }

    function _sub(uint256 i) internal view returns (MockSystem.Sub memory s) {
        (s.chainId, s.emitter, s.topic0, s.topic1, s.topic2, s.topic3) = sys.subs(i);
    }

    function _unsub(uint256 i) internal view returns (MockSystem.Sub memory s) {
        (s.chainId, s.emitter, s.topic0, s.topic1, s.topic2, s.topic3) = sys.unsubs(i);
    }

    function _assertSub(MockSystem.Sub memory s, uint256 c, address e, uint256 t0, uint256 t1, uint256 t2)
        internal
        pure
    {
        assertEq(s.chainId, c, "chainId");
        assertEq(s.emitter, e, "emitter");
        assertEq(s.topic0, t0, "topic0");
        assertEq(s.topic1, t1, "topic1");
        assertEq(s.topic2, t2, "topic2");
        assertEq(s.topic3, REACTIVE_IGNORE, "topic3");
    }

    function _lastRequest() internal view returns (ISystemContract.CallbackConfiguration_V_1_0 memory) {
        return sys.request(sys.requestCount() - 1);
    }

    function _alarmPayload(uint8 reason, uint256 price, uint256 ts, uint256 cursor)
        internal
        view
        returns (bytes memory)
    {
        return abi.encodeCall(IAlarmExecutor.onAlarm, (address(0), baseToken, reason, price, ts, cursor));
    }

    // ---------------------------------------------------------------- setup

    function test_constructor_rejectsZeroValues() public {
        vm.expectRevert(AlarmReactive.ZeroValue.selector);
        new AlarmReactive(0, ETH, baseEndpoint, xEndpoint, reporter, stablecoin);
        vm.expectRevert(AlarmReactive.ZeroValue.selector);
        new AlarmReactive(BASE, ETH, baseEndpoint, xEndpoint, reporter, address(0));
    }

    function test_setExecutor_addsStaticSubscriptions() public view {
        assertEq(sys.subCount(), 5);
        _assertSub(_sub(0), BASE, address(executor), reactive.REGISTERED_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
        _assertSub(_sub(1), BASE, address(executor), reactive.PROGRESS_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
        _assertSub(_sub(2), BASE, address(executor), reactive.EXIT_COMPLETED_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
        _assertSub(_sub(3), BASE, baseEndpoint, reactive.DELEGATE_SET_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
        _assertSub(_sub(4), ETH, xEndpoint, reactive.DELEGATE_SET_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
    }

    function test_setExecutor_onlyOnceAndOnlyOwner() public {
        vm.expectRevert(AlarmReactive.AlreadySet.selector);
        reactive.setExecutor(address(1));
        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(AlarmReactive.NotOwner.selector, attacker));
        reactive.setExecutor(address(1));
    }

    function test_topicConstants_matchSignatures() public view {
        assertEq(reactive.PEER_SET_TOPIC0(), 0x238399d427b947898edb290f5ff0f9109849b1c3ba196a42e35f00c50a54b98b);
        assertEq(reactive.DELEGATE_SET_TOPIC0(), 0x6ee10e9ed4d6ce9742703a498707862f4b00f1396a87195eb93267b3d7983981);
        assertEq(reactive.OFT_RECEIVED_TOPIC0(), 0xefed6d3500546b29533b128a29e3a94d70788727f0507505ac12eaf2e578fd9c);
        assertEq(reactive.SWAP_TOPIC0(), 0xc42079f94a6350d7e6235f29174924f928cc2ac818eb64fed8004e115fbcca67);
        assertEq(bytes32(reactive.REGISTERED_TOPIC0()), IAlarmExecutor.Registered.selector);
        assertEq(bytes32(reactive.PROGRESS_TOPIC0()), IAlarmExecutor.Progress.selector);
        assertEq(bytes32(reactive.EXIT_COMPLETED_TOPIC0()), IAlarmExecutor.ExitCompleted.selector);
    }

    function test_setCallbackGasLimit() public {
        vm.expectRevert(abi.encodeWithSelector(AlarmReactive.GasLimitTooLow.selector, uint64(99_999)));
        reactive.setCallbackGasLimit(99_999);
        reactive.setCallbackGasLimit(500_000);
        assertEq(reactive.callbackGasLimit(), 500_000);
    }

    function test_react_onlySystem() public {
        IReactive.LogRecord memory log = _log(BASE, baseToken, 1, reactive.PEER_SET_TOPIC0(), 0, 0, "");
        vm.expectRevert();
        reactive.react(log);
    }

    // ---------------------------------------------------------------- registration and baselines

    function test_registered_tracksPairAndSubscribes() public {
        _register();

        (address tX, uint32 eB, uint32 eX, address p, bool t0) = reactive.pairs(baseToken);
        assertEq(tX, tokenX);
        assertEq(eB, EID_BASE);
        assertEq(eX, EID_X);
        assertEq(p, pool);
        assertTrue(t0);
        assertEq(reactive.baseTokenOf(BASE, baseToken), baseToken);
        assertEq(reactive.baseTokenOf(ETH, tokenX), baseToken);
        assertEq(reactive.baseTokenOfPool(pool), baseToken);

        assertEq(sys.subCount(), 9);
        _assertSub(_sub(5), BASE, baseToken, reactive.PEER_SET_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
        _assertSub(_sub(6), ETH, tokenX, reactive.PEER_SET_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
        _assertSub(_sub(7), BASE, pool, reactive.SWAP_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE);
        _assertSub(_sub(8), ETH, reporter, reactive.BASELINE_TOPIC0(), uint256(uint160(tokenX)), EID_BASE);

        (bytes32 peer, bool exists) = reactive.peerBaseline(BASE, baseToken, EID_X);
        assertEq(peer, _peer(tokenX));
        assertTrue(exists);
        (address del, bool dExists) = reactive.delegateBaseline(BASE, baseToken);
        assertEq(del, delegate);
        assertTrue(dExists);
        assertEq(sys.requestCount(), 0, "a baseline source never alarms by itself");
    }

    function test_registered_secondTimeAddsNothing() public {
        _register();
        _register();
        assertEq(sys.subCount(), 9);
        assertEq(sys.requestCount(), 0);
    }

    function test_registered_zeroPeerIgnored() public {
        _reactExecutor(
            abi.encodeCall(ExecutorEventEmitter.registered, (user, baseToken, EID_BASE, EID_X, pool, 0, delegate))
        );
        (address tX,,,,) = reactive.pairs(baseToken);
        assertEq(tX, address(0));
        assertEq(sys.subCount(), 5);
    }

    function test_registered_fromOtherEmitterIgnored() public {
        ExecutorEventEmitter fake = new ExecutorEventEmitter();
        executor = fake;
        _register();
        assertEq(sys.subCount(), 5);
    }

    function test_registered_laterWithDifferentPeerAlarms() public {
        _register();
        _reactExecutor(
            abi.encodeCall(
                ExecutorEventEmitter.registered, (user, baseToken, EID_BASE, EID_X, pool, _peer(attacker), delegate)
            )
        );
        assertEq(sys.requestCount(), 1);
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_PEER_BASE(), 0, 0, 0));
    }

    function test_baseline_storedThenUnsubscribed() public {
        _register();
        _baseline(tokenX, EID_BASE, _peer(baseToken), delegate);

        (bytes32 peer, bool exists) = reactive.peerBaseline(ETH, tokenX, EID_BASE);
        assertEq(peer, _peer(baseToken));
        assertTrue(exists);
        assertFalse(reactive.awaitingBaseline(tokenX));
        assertEq(sys.unsubCount(), 1);
        _assertSub(_unsub(0), ETH, reporter, reactive.BASELINE_TOPIC0(), uint256(uint160(tokenX)), EID_BASE);
        assertEq(sys.requestCount(), 0);

        // A second report is ignored, even with different values.
        _baseline(tokenX, EID_BASE, _peer(attacker), attacker);
        (peer,) = reactive.peerBaseline(ETH, tokenX, EID_BASE);
        assertEq(peer, _peer(baseToken));
        assertEq(sys.unsubCount(), 1);
    }

    function test_baseline_wrongEidOrReporterIgnored() public {
        _register();
        _baseline(tokenX, EID_OTHER, _peer(baseToken), delegate);
        _react(
            _log(
                ETH,
                attacker,
                3,
                reactive.BASELINE_TOPIC0(),
                uint256(uint160(tokenX)),
                EID_BASE,
                abi.encode(_peer(baseToken), delegate)
            )
        );
        assertTrue(reactive.awaitingBaseline(tokenX));
        assertEq(sys.unsubCount(), 0);
    }

    function test_baseline_afterChainXChangeAlarmsNotOverwrites() public {
        _register();
        _peerSet(ETH, tokenX, EID_BASE, _peer(attacker)); // no baseline yet: alarm, value stored
        uint256 before = sys.requestCount();
        _baseline(tokenX, EID_BASE, _peer(attacker), delegate);
        assertEq(sys.requestCount(), before, "same value as the stored one: nothing new");
        (bytes32 peer,) = reactive.peerBaseline(ETH, tokenX, EID_BASE);
        assertEq(peer, _peer(attacker));
    }

    // ---------------------------------------------------------------- S1 and delegate alarms

    function test_peerSet_sameValueIgnored() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(tokenX));
        assertEq(sys.requestCount(), 0);
    }

    function test_peerSet_changeOnBaseAlarms() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));

        assertEq(sys.requestCount(), 1);
        ISystemContract.CallbackConfiguration_V_1_0 memory r = _lastRequest();
        assertEq(r.chainId, BASE);
        assertEq(r.recipient, address(executor));
        assertEq(r.gasLimit, reactive.DEFAULT_CALLBACK_GAS_LIMIT());
        assertEq(r.payload, _alarmPayload(reactive.REASON_PEER_BASE(), 0, 0, 0));
        assertEq(_phase(), reactive.PHASE_ALARM());

        (bytes32 peer,) = reactive.peerBaseline(BASE, baseToken, EID_X);
        assertEq(peer, _peer(attacker), "baseline updated to the new value");

        // S2 armed on the token whose peer changed, for the changed EID.
        (uint256 c, address t, uint32 e, bool armed) = reactive.s2Watch(baseToken);
        assertEq(c, BASE);
        assertEq(t, baseToken);
        assertEq(e, EID_X);
        assertTrue(armed);
        _assertSub(
            _sub(sys.subCount() - 1), BASE, baseToken, reactive.OFT_RECEIVED_TOPIC0(), REACTIVE_IGNORE, REACTIVE_IGNORE
        );
    }

    // ---------------------------------------------------------------- resetRun

    function test_resetRun_clearsStuckRunSoNextAlarmStartsAgain() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        assertEq(_phase(), reactive.PHASE_ALARM());
        // Second alarm while the run is stuck: no new callback.
        _peerSet(BASE, baseToken, EID_X, _peer(tokenX));
        assertEq(sys.requestCount(), 1);

        reactive.resetRun(baseToken);
        assertEq(_phase(), reactive.PHASE_NONE());

        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        assertEq(sys.requestCount(), 2, "a new run starts after the reset");
        assertEq(_phase(), reactive.PHASE_ALARM());
    }

    function test_resetRun_revertsWithoutRun() public {
        _register();
        vm.expectRevert(abi.encodeWithSelector(AlarmReactive.NoRun.selector, baseToken));
        reactive.resetRun(baseToken);
    }

    function test_resetRun_onlyOwner() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        vm.prank(attacker);
        vm.expectRevert(abi.encodeWithSelector(AlarmReactive.NotOwner.selector, attacker));
        reactive.resetRun(baseToken);
    }

    function test_peerSet_newEidWithoutBaselineAlarms() public {
        _register();
        _peerSet(BASE, baseToken, EID_OTHER, _peer(attacker));
        assertEq(sys.requestCount(), 1);
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_PEER_BASE(), 0, 0, 0));
    }

    function test_peerSet_onChainXAlarms() public {
        _register();
        _baseline(tokenX, EID_BASE, _peer(baseToken), delegate);
        _peerSet(ETH, tokenX, EID_BASE, _peer(attacker));
        assertEq(sys.requestCount(), 1);
        assertEq(_lastRequest().chainId, BASE, "action always on Base");
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_PEER_X(), 0, 0, 0));
    }

    function test_peerSet_untrackedOrOversizedEidIgnored() public {
        _register();
        _peerSet(BASE, attacker, EID_X, _peer(attacker));
        _react(
            _log(BASE, baseToken, 1, reactive.PEER_SET_TOPIC0(), 0, 0, abi.encode(uint256(1) << 32, _peer(attacker)))
        );
        assertEq(sys.requestCount(), 0);
    }

    function test_delegateSet_changeAlarms() public {
        _register();
        _delegateSet(BASE, baseEndpoint, baseToken, delegate); // same value
        assertEq(sys.requestCount(), 0);
        _delegateSet(BASE, baseEndpoint, baseToken, attacker);
        assertEq(sys.requestCount(), 1);
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_DELEGATE_BASE(), 0, 0, 0));
    }

    function test_delegateSet_onChainXWithoutBaselineAlarms() public {
        _register();
        _delegateSet(ETH, xEndpoint, tokenX, attacker);
        assertEq(sys.requestCount(), 1);
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_DELEGATE_X(), 0, 0, 0));
    }

    function test_delegateSet_otherSenderOrEmitterIgnored() public {
        _register();
        _delegateSet(BASE, baseEndpoint, attacker, attacker); // another OApp
        _delegateSet(BASE, xEndpoint, baseToken, attacker); // wrong endpoint for the chain
        _delegateSet(BASE, attacker, baseToken, attacker); // not an endpoint
        assertEq(sys.requestCount(), 0);
    }

    function test_secondAlarmDuringRunOnlyUpdatesBaseline() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        _delegateSet(BASE, baseEndpoint, baseToken, attacker);
        assertEq(sys.requestCount(), 1, "no parallel run");
        (address del,) = reactive.delegateBaseline(BASE, baseToken);
        assertEq(del, attacker);
    }

    // ---------------------------------------------------------------- reference price

    function test_swap_updatesPriceUsedByAlarm() public {
        _register();
        vm.warp(1_000);
        _swap(SQRT_PRICE_ONE);
        (uint256 price, uint256 ts) = reactive.refPrice(baseToken);
        assertEq(price, ExitMath.PRICE_SCALE);
        assertEq(ts, 1_000);

        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_PEER_BASE(), ExitMath.PRICE_SCALE, 1_000, 0));
    }

    function test_swap_outOfBoundsStoresZero() public {
        _register();
        _swap(SQRT_PRICE_ONE);
        _swap(type(uint256).max);
        (uint256 price,) = reactive.refPrice(baseToken);
        assertEq(price, 0);
    }

    function test_swap_untrackedPoolIgnored() public {
        _register();
        _react(
            _log(
                BASE,
                attacker,
                3,
                reactive.SWAP_TOPIC0(),
                1,
                2,
                abi.encode(int256(1), int256(-1), SQRT_PRICE_ONE, uint256(1), int256(0))
            )
        );
        (uint256 price,) = reactive.refPrice(baseToken);
        assertEq(price, 0);
    }

    // ---------------------------------------------------------------- keeperless continuation

    function test_progress_requestsNextBatch() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.progress, (baseToken, 1, 25)));
        assertEq(sys.requestCount(), 2);
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_PEER_BASE(), 0, 0, 25));
    }

    function test_progress_wrongPhaseOrIdleIgnored() public {
        _register();
        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.progress, (baseToken, 1, 25))); // no run
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.progress, (baseToken, 2, 25))); // wrong phase
        assertEq(sys.requestCount(), 1);
    }

    function test_exitCompleted_endsRunThenNewAlarmStarts() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.exitCompleted, (baseToken, 1)));
        assertEq(_phase(), reactive.PHASE_NONE());

        _delegateSet(BASE, baseEndpoint, baseToken, attacker);
        assertEq(sys.requestCount(), 2);
        assertEq(_lastRequest().payload, _alarmPayload(reactive.REASON_DELEGATE_BASE(), 0, 0, 0));
    }

    // ---------------------------------------------------------------- S2 confirmation

    function test_s2_duringAlarmPhaseRunsAfterIt() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        _oftReceived(BASE, baseToken, EID_X);

        assertEq(sys.requestCount(), 1, "confirm waits for the alarm phase");
        (,, bool pending) = reactive.exitRun(baseToken);
        assertTrue(pending);
        (,,, bool armed) = reactive.s2Watch(baseToken);
        assertFalse(armed);
        _assertSub(
            _unsub(sys.unsubCount() - 1),
            BASE,
            baseToken,
            reactive.OFT_RECEIVED_TOPIC0(),
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );

        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.exitCompleted, (baseToken, 1)));
        assertEq(sys.requestCount(), 2);
        assertEq(_lastRequest().payload, abi.encodeCall(IAlarmExecutor.onConfirm, (address(0), baseToken, 0)));
        assertEq(_phase(), reactive.PHASE_CONFIRM());

        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.progress, (baseToken, 2, 10)));
        assertEq(_lastRequest().payload, abi.encodeCall(IAlarmExecutor.onConfirm, (address(0), baseToken, 10)));

        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.exitCompleted, (baseToken, 2)));
        assertEq(_phase(), reactive.PHASE_NONE());
    }

    function test_s2_afterAlarmPhaseStartsImmediately() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        _reactExecutor(abi.encodeCall(ExecutorEventEmitter.exitCompleted, (baseToken, 1)));
        _oftReceived(BASE, baseToken, EID_X);
        assertEq(sys.requestCount(), 2);
        assertEq(_lastRequest().payload, abi.encodeCall(IAlarmExecutor.onConfirm, (address(0), baseToken, 0)));
    }

    function test_s2_otherSrcEidIgnored() public {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        _oftReceived(BASE, baseToken, EID_OTHER);
        (,,, bool armed) = reactive.s2Watch(baseToken);
        assertTrue(armed);
        (,, bool pending) = reactive.exitRun(baseToken);
        assertFalse(pending);
    }

    function test_s2_notArmedByDelegateAlarm() public {
        _register();
        _delegateSet(BASE, baseEndpoint, baseToken, attacker);
        (,,, bool armed) = reactive.s2Watch(baseToken);
        assertFalse(armed);
    }

    // ---------------------------------------------------------------- robustness

    /// @dev `react()` must never revert on input it subscribed to, whatever the data (reverts are charged in full).
    function testFuzz_react_neverRevertsOnMalformedLogs(uint256 seed, uint256 t1, uint256 t2, bytes calldata data)
        public
    {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker)); // arm S2 and start a run, so every branch is reachable
        _react(_malformedLog(seed, t1, t2, data));
    }

    /// @dev Picks topic0, chain, emitter and topic count from `seed`.
    function _malformedLog(uint256 seed, uint256 t1, uint256 t2, bytes calldata data)
        internal
        view
        returns (IReactive.LogRecord memory)
    {
        uint256[8] memory topics = [
            reactive.REGISTERED_TOPIC0(),
            reactive.PROGRESS_TOPIC0(),
            reactive.EXIT_COMPLETED_TOPIC0(),
            reactive.BASELINE_TOPIC0(),
            reactive.PEER_SET_TOPIC0(),
            reactive.DELEGATE_SET_TOPIC0(),
            reactive.OFT_RECEIVED_TOPIC0(),
            reactive.SWAP_TOPIC0()
        ];
        address[6] memory emitters = [address(executor), baseEndpoint, xEndpoint, reporter, baseToken, pool];
        return _log(
            (seed >> 8) % 2 == 0 ? BASE : ETH,
            emitters[(seed >> 16) % emitters.length],
            (seed >> 24) % 5,
            topics[seed % topics.length],
            t1,
            t2,
            data
        );
    }

    /// @dev Same, with data of exactly the expected length so decoding runs on arbitrary words.
    function testFuzz_react_neverRevertsOnArbitraryWords(uint8 topicIndex, uint256 t1, uint256 t2, bytes32[5] memory w)
        public
    {
        _register();
        _peerSet(BASE, baseToken, EID_X, _peer(attacker));
        uint256[4] memory topics = [
            reactive.PEER_SET_TOPIC0(),
            reactive.DELEGATE_SET_TOPIC0(),
            reactive.OFT_RECEIVED_TOPIC0(),
            reactive.SWAP_TOPIC0()
        ];
        uint256[4] memory ops = [uint256(1), 1, 3, 3];
        address[4] memory emitters = [baseToken, baseEndpoint, baseToken, pool];
        uint256 i = topicIndex % 4;
        bytes memory data = i == 3 ? abi.encode(w[0], w[1], w[2], w[3], w[4]) : abi.encode(w[0], w[1]);
        _react(_log(BASE, emitters[i], ops[i], topics[i], t1, t2, data));
    }
}
