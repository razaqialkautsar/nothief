// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test, Vm} from "forge-std/Test.sol";
import {AbstractPayer} from "@reactive/src/base/AbstractPayer.sol";
import {AbstractCallback} from "@reactive/src/base/AbstractCallback.sol";
import {AlarmExecutor} from "../../src/executor/AlarmExecutor.sol";
import {IAlarmExecutor} from "../../src/interfaces/IAlarmExecutor.sol";
import {MockStable, MockDelegatesEndpoint, MockOFT, MockRouter, MockFactory} from "../mocks/AlarmExecutorMocks.sol";

/// @dev Shared setup for the unit and invariant tests: one executor, one OFT, one stablecoin, mocked Uniswap.
abstract contract AlarmExecutorFixture is Test {
    address internal constant PROXY = address(0x9A0);
    address internal constant REACTIVE = address(0xAEAC);
    address internal constant POOL = address(0x9001);
    address internal constant DELEGATE = address(0xDE1E);
    uint32 internal constant BASE_EID = 40245;
    uint32 internal constant EID_X = 40161;
    uint24 internal constant FEE = 3000;
    bytes32 internal constant PEER = bytes32(uint256(uint160(address(0x7E7E))));

    /// @dev 1 token (18 decimals) = 1 USDC (6 decimals): 1e6 / 1e18 * 1e36.
    uint256 internal constant ONE_USDC_PRICE = 1e24;
    uint256 internal constant HOLDING = 1_000e18;
    uint16 internal constant FULL = 10_000;
    uint16 internal constant SLIPPAGE = 2_000;

    MockStable internal stable;
    MockDelegatesEndpoint internal endpoint;
    MockOFT internal token;
    MockRouter internal router;
    MockFactory internal factory;
    AlarmExecutor internal exec;

    function setUp() public virtual {
        stable = new MockStable();
        endpoint = new MockDelegatesEndpoint();
        token = new MockOFT(address(endpoint));
        router = new MockRouter(stable);
        factory = new MockFactory();
        exec = new AlarmExecutor(
            PROXY, REACTIVE, address(endpoint), BASE_EID, address(factory), address(router), address(stable), FEE
        );
        token.setPeer(EID_X, PEER);
        endpoint.setDelegate(address(token), DELEGATE);
        factory.setPool(address(token), address(stable), POOL);
        token.watch(address(exec), address(router));
        router.setRate(ONE_USDC_PRICE);
    }

    function _fund(address user, uint256 amount, uint256 allowance) internal {
        token.mint(user, amount);
        vm.prank(user);
        token.approve(address(exec), allowance);
    }

    function _register(address user, uint16 portion, uint16 slippage, AlarmExecutor.FailureMode mode, uint256 floor)
        internal
    {
        vm.prank(user);
        exec.register(address(token), EID_X, portion, slippage, mode, floor);
    }

    /// @dev Holder with `HOLDING` tokens, full allowance, default settings, floor at half the market price.
    function _defaultHolder(address user) internal {
        _fund(user, HOLDING, type(uint256).max);
        _register(user, FULL, SLIPPAGE, AlarmExecutor.FailureMode.SecondCap, ONE_USDC_PRICE / 2);
    }

    function _alarm(uint256 refPrice, uint256 cursor) internal {
        vm.prank(PROXY);
        exec.onAlarm(REACTIVE, address(token), 1, refPrice, block.timestamp, cursor);
    }

    function _confirm(uint256 cursor) internal {
        vm.prank(PROXY);
        exec.onConfirm(REACTIVE, address(token), cursor);
    }
}

contract AlarmExecutorTest is AlarmExecutorFixture {
    address internal constant ALICE = address(0xA11CE);
    address internal constant BOB = address(0xB0B);
    address internal constant CAROL = address(0xCA201);

    // ---------------------------------------------------------------------------------------------------------------
    // Constructor
    // ---------------------------------------------------------------------------------------------------------------

    function test_constructor_rejectsZeroValues() public {
        vm.expectRevert(AlarmExecutor.ZeroAddress.selector);
        new AlarmExecutor(
            address(0), REACTIVE, address(endpoint), BASE_EID, address(factory), address(router), address(stable), FEE
        );
        vm.expectRevert(AlarmExecutor.ZeroAddress.selector);
        new AlarmExecutor(
            PROXY, REACTIVE, address(endpoint), 0, address(factory), address(router), address(stable), FEE
        );
    }

    function test_constructor_storesConfig() public view {
        assertEq(address(exec._SERVICE_PROVIDER()), PROXY);
        assertEq(exec._CALLBACK_SENDER(), REACTIVE);
        assertEq(address(exec.ENDPOINT()), address(endpoint));
        assertEq(exec.BASE_EID(), BASE_EID);
        assertEq(exec.STABLECOIN(), address(stable));
        assertEq(exec.POOL_FEE(), FEE);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // register
    // ---------------------------------------------------------------------------------------------------------------

    function test_register_emitsOnChainBaselinesAndStoresPosition() public {
        _fund(ALICE, HOLDING, HOLDING);
        vm.deal(ALICE, 1 ether);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.DepositReceived(ALICE, 0.01 ether);
        vm.expectEmit(address(exec));
        emit IAlarmExecutor.Registered(ALICE, address(token), BASE_EID, EID_X, POOL, PEER, DELEGATE);
        vm.prank(ALICE);
        exec.register{value: 0.01 ether}(
            address(token), EID_X, 5_000, SLIPPAGE, AlarmExecutor.FailureMode.Stop, ONE_USDC_PRICE
        );

        (uint16 portion, uint16 slippage, AlarmExecutor.FailureMode mode, AlarmExecutor.Status status, uint256 floor) =
            exec.positions(address(token), ALICE);
        assertEq(portion, 5_000);
        assertEq(slippage, SLIPPAGE);
        assertEq(uint8(mode), uint8(AlarmExecutor.FailureMode.Stop));
        assertEq(uint8(status), uint8(AlarmExecutor.Status.Armed));
        assertEq(floor, ONE_USDC_PRICE);
        (address pool, uint32 eidX) = exec.tokenConfig(address(token));
        assertEq(pool, POOL);
        assertEq(eidX, EID_X);
        assertEq(exec.userCount(address(token)), 1);
        assertEq(address(exec).balance, 0.01 ether);
    }

    function test_register_rejectsBadSettings() public {
        _fund(ALICE, HOLDING, HOLDING);
        vm.startPrank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.BpsOutOfRange.selector, 0));
        exec.register(address(token), EID_X, 0, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.BpsOutOfRange.selector, 10_001));
        exec.register(address(token), EID_X, 10_001, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.BpsOutOfRange.selector, 10_001));
        exec.register(address(token), EID_X, FULL, 10_001, AlarmExecutor.FailureMode.Stop, 1);
        vm.expectRevert(AlarmExecutor.FloorPriceRequired.selector);
        exec.register(address(token), EID_X, FULL, SLIPPAGE, AlarmExecutor.FailureMode.SecondCap, 0);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.SameEid.selector, BASE_EID));
        exec.register(address(token), BASE_EID, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        vm.stopPrank();
    }

    function test_register_allowsZeroFloorOnlyForAnyPrice() public {
        _fund(ALICE, HOLDING, HOLDING);
        _register(ALICE, FULL, SLIPPAGE, AlarmExecutor.FailureMode.AnyPrice, 0);
        (,,, AlarmExecutor.Status status,) = exec.positions(address(token), ALICE);
        assertEq(uint8(status), uint8(AlarmExecutor.Status.Armed));
    }

    function test_register_requiresBalanceAndAllowance() public {
        vm.prank(ALICE);
        vm.expectRevert(AlarmExecutor.NoBalance.selector);
        exec.register(address(token), EID_X, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);

        token.mint(ALICE, HOLDING);
        vm.prank(ALICE);
        vm.expectRevert(AlarmExecutor.NoAllowance.selector);
        exec.register(address(token), EID_X, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
    }

    function test_register_rejectsTwiceForTheSameHolder() public {
        _defaultHolder(ALICE);
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.AlreadyRegistered.selector, ALICE, address(token)));
        exec.register(address(token), EID_X, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
    }

    function test_register_rejectsATokenOnAnotherEndpoint() public {
        MockOFT other = new MockOFT(address(0xBAD));
        other.setPeer(EID_X, PEER);
        other.mint(ALICE, HOLDING);
        vm.startPrank(ALICE);
        other.approve(address(exec), HOLDING);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.WrongEndpoint.selector, address(other), address(0xBAD)));
        exec.register(address(other), EID_X, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        vm.stopPrank();
    }

    function test_register_requiresAWiredPeer() public {
        _fund(ALICE, HOLDING, HOLDING);
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.PeerNotSet.selector, address(token), uint32(40333)));
        exec.register(address(token), 40333, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
    }

    function test_register_requiresAPool() public {
        factory.setPool(address(token), address(stable), address(0));
        _fund(ALICE, HOLDING, HOLDING);
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.PoolMissing.selector, address(token)));
        exec.register(address(token), EID_X, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
    }

    function test_register_firstRegistrationFixesPoolAndEid() public {
        _defaultHolder(ALICE);
        // A later pool change in the factory does not move the registered pool.
        factory.setPool(address(token), address(stable), address(0xD00D));
        token.setPeer(40333, PEER);
        _fund(BOB, HOLDING, HOLDING);
        vm.prank(BOB);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.EidMismatch.selector, EID_X, uint32(40333)));
        exec.register(address(token), 40333, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);

        _register(BOB, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        (address pool,) = exec.tokenConfig(address(token));
        assertEq(pool, POOL);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // updateSettings / unregister
    // ---------------------------------------------------------------------------------------------------------------

    function test_updateSettings_rearmsAfterAnExit() public {
        _defaultHolder(ALICE);
        _alarm(ONE_USDC_PRICE, 0);
        token.mint(ALICE, HOLDING);
        vm.prank(ALICE);
        exec.updateSettings(address(token), FULL, SLIPPAGE, AlarmExecutor.FailureMode.SecondCap, 1);
        (,,, AlarmExecutor.Status status,) = exec.positions(address(token), ALICE);
        assertEq(uint8(status), uint8(AlarmExecutor.Status.Armed));
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), 0);
        assertEq(stable.balanceOf(ALICE), 2_000e6);
    }

    function test_updateSettings_requiresRegistration() public {
        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.NotRegistered.selector, ALICE, address(token)));
        exec.updateSettings(address(token), FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
    }

    function test_unregister_skipsTheHolder() public {
        _defaultHolder(ALICE);
        vm.prank(ALICE);
        exec.unregister(address(token));
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), HOLDING);
        assertEq(router.swaps(), 0);

        vm.prank(ALICE);
        vm.expectRevert(abi.encodeWithSelector(AlarmExecutor.NotRegistered.selector, ALICE, address(token)));
        exec.unregister(address(token));
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Callback access (invariant 4)
    // ---------------------------------------------------------------------------------------------------------------

    function testFuzz_onAlarm_onlyTheProxy(address caller) public {
        vm.assume(caller != PROXY);
        vm.prank(caller);
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, caller, PROXY));
        exec.onAlarm(REACTIVE, address(token), 1, ONE_USDC_PRICE, block.timestamp, 0);
    }

    function testFuzz_onAlarm_onlyTheReactiveSender(address rvm) public {
        vm.assume(rvm != REACTIVE);
        vm.prank(PROXY);
        vm.expectRevert(abi.encodeWithSelector(AbstractCallback.CallbackNotAuthorized.selector, rvm, REACTIVE));
        exec.onAlarm(rvm, address(token), 1, ONE_USDC_PRICE, block.timestamp, 0);
    }

    function testFuzz_onConfirm_onlyTheProxyAndReactiveSender(address caller, address rvm) public {
        vm.assume(caller != PROXY && rvm != REACTIVE);
        vm.prank(caller);
        vm.expectRevert(abi.encodeWithSelector(AbstractPayer.NotAuthorized.selector, caller, PROXY));
        exec.onConfirm(REACTIVE, address(token), 0);
        vm.prank(PROXY);
        vm.expectRevert(abi.encodeWithSelector(AbstractCallback.CallbackNotAuthorized.selector, rvm, REACTIVE));
        exec.onConfirm(rvm, address(token), 0);
    }

    function test_executeSwap_onlySelf() public {
        _defaultHolder(ALICE);
        vm.expectRevert(AlarmExecutor.OnlySelf.selector);
        exec.executeSwap(address(token), ALICE, HOLDING, 0);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Alarm exit (F3)
    // ---------------------------------------------------------------------------------------------------------------

    function test_onAlarm_sellsEverythingToTheHoldersOwnWallet() public {
        _defaultHolder(ALICE);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitExecuted(address(token), ALICE, 1, 1, HOLDING, 1_000e6, 800e6);
        vm.expectEmit(address(exec));
        emit IAlarmExecutor.ExitCompleted(address(token), 1);
        _alarm(ONE_USDC_PRICE, 0);

        assertEq(token.balanceOf(ALICE), 0);
        assertEq(stable.balanceOf(ALICE), 1_000e6);
        assertEq(token.balanceOf(address(exec)), 0);
        assertEq(stable.balanceOf(address(exec)), 0);
        assertEq(router.violations(), 0);
        assertEq(token.violations(), 0);
    }

    function test_onAlarm_takesAtMostTheAllowance() public {
        _fund(ALICE, HOLDING, 300e18);
        _register(ALICE, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), 700e18);
        assertEq(stable.balanceOf(ALICE), 300e6);
    }

    function test_onAlarm_usesTheBalanceAtCallbackTime() public {
        _defaultHolder(ALICE);
        token.burn(ALICE, 400e18);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(stable.balanceOf(ALICE), 600e6);
    }

    function test_onAlarm_partialPortionThenConfirmationSellsTheRest() public {
        _fund(ALICE, HOLDING, type(uint256).max);
        _register(ALICE, 5_000, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), 500e18);

        vm.expectEmit(address(exec));
        emit IAlarmExecutor.ExitCompleted(address(token), 2);
        _confirm(0);
        assertEq(token.balanceOf(ALICE), 0);
        assertEq(stable.balanceOf(ALICE), 1_000e6);
    }

    function test_onAlarm_aRepeatedCallbackDoesNotSellTwice() public {
        _fund(ALICE, HOLDING, type(uint256).max);
        _register(ALICE, 5_000, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        _alarm(ONE_USDC_PRICE, 0);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), 500e18);
        _confirm(0);
        _confirm(0);
        assertEq(router.swaps(), 2);
    }

    function test_onConfirm_skipsHoldersWhoWereNotAlarmExited() public {
        _defaultHolder(ALICE);
        _confirm(0);
        assertEq(token.balanceOf(ALICE), HOLDING);
    }

    function test_onAlarm_unknownTokenCompletesAtOnce() public {
        vm.expectEmit(address(exec));
        emit IAlarmExecutor.ExitCompleted(address(0xF00), 1);
        vm.prank(PROXY);
        exec.onAlarm(REACTIVE, address(0xF00), 1, 0, 0, 0);
    }

    function test_onAlarm_cursorPastTheEndCompletes() public {
        _defaultHolder(ALICE);
        vm.expectEmit(address(exec));
        emit IAlarmExecutor.ExitCompleted(address(token), 1);
        _alarm(ONE_USDC_PRICE, 5);
        assertEq(token.balanceOf(ALICE), HOLDING);
    }

    function test_onAlarm_zeroAllowanceIsSkipped() public {
        _defaultHolder(ALICE);
        vm.prank(ALICE);
        token.approve(address(exec), 0);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitSkipped(address(token), ALICE, 1);
        _alarm(ONE_USDC_PRICE, 0);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Ladder and prices
    // ---------------------------------------------------------------------------------------------------------------

    function test_ladder_secondCapSellsHalfThenTheRest() public {
        _defaultHolder(ALICE);
        router.setMaxIn(600e18); // the full 1,000 fails, 500 and 500 succeed
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitFailed(address(token), ALICE, 1, 1, HOLDING, 800e6);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitExecuted(address(token), ALICE, 1, 2, 500e18, 500e6, 400e6);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitExecuted(address(token), ALICE, 1, 3, 500e18, 500e6, 250e6);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), 0);
        assertEq(stable.balanceOf(ALICE), 1_000e6);
    }

    function test_ladder_secondCapLastStepAcceptsFiftyPercent() public {
        _defaultHolder(ALICE);
        // Pool pays 60% of the reference: 20% slippage fails twice, the 50% step sells everything.
        router.setRate(ONE_USDC_PRICE * 60 / 100);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), 0);
        assertEq(stable.balanceOf(ALICE), 600e6);
    }

    function test_ladder_stopTriesOnce() public {
        _fund(ALICE, HOLDING, type(uint256).max);
        _register(ALICE, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        router.setRate(ONE_USDC_PRICE * 60 / 100);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), HOLDING);
        assertEq(router.swaps(), 0);
    }

    function test_ladder_anyPriceSellsWithNoMinimum() public {
        _fund(ALICE, HOLDING, type(uint256).max);
        _register(ALICE, FULL, SLIPPAGE, AlarmExecutor.FailureMode.AnyPrice, 0);
        router.setRate(ONE_USDC_PRICE / 100);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitExecuted(address(token), ALICE, 1, 1, HOLDING, 10e6, 0);
        _alarm(ONE_USDC_PRICE, 0);
    }

    function test_price_theFloorBoundsAManipulatedReference() public {
        _fund(ALICE, HOLDING, type(uint256).max);
        _register(ALICE, FULL, SLIPPAGE, AlarmExecutor.FailureMode.SecondCap, ONE_USDC_PRICE * 90 / 100);
        // An attacker pushed the pool (and the fresh reference) down to 0.1 USDC.
        router.setRate(ONE_USDC_PRICE / 10);
        _alarm(ONE_USDC_PRICE / 10, 0);
        assertEq(token.balanceOf(ALICE), HOLDING);
        assertEq(router.swaps(), 0);
    }

    function test_price_aStaleReferenceFallsBackToTheFloor() public {
        _fund(ALICE, HOLDING, type(uint256).max);
        _register(ALICE, FULL, SLIPPAGE, AlarmExecutor.FailureMode.Stop, ONE_USDC_PRICE / 2);
        vm.warp(10 hours);
        vm.expectEmit(address(exec));
        // Reference 2 USDC is 2 hours old: ignored. Floor 0.5 USDC gives minOut 400 at 20% or 500 by floor.
        emit AlarmExecutor.ExitExecuted(address(token), ALICE, 1, 1, HOLDING, 1_000e6, 500e6);
        vm.prank(PROXY);
        exec.onAlarm(REACTIVE, address(token), 1, 2 * ONE_USDC_PRICE, block.timestamp - 2 hours, 0);
    }

    function test_onConfirm_reusesTheAlarmReference() public {
        _fund(ALICE, HOLDING, type(uint256).max);
        _register(ALICE, 5_000, SLIPPAGE, AlarmExecutor.FailureMode.Stop, 1);
        _alarm(ONE_USDC_PRICE, 0);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitExecuted(address(token), ALICE, 2, 1, 500e18, 500e6, 400e6);
        _confirm(0);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Failure isolation (invariant 5) and leftovers
    // ---------------------------------------------------------------------------------------------------------------

    function test_failure_oneHolderFailingDoesNotStopTheOthers() public {
        _defaultHolder(ALICE);
        _defaultHolder(BOB);
        router.setFailFor(ALICE, true);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), HOLDING);
        assertEq(stable.balanceOf(ALICE), 0);
        assertEq(token.balanceOf(BOB), 0);
        assertEq(stable.balanceOf(BOB), 1_000e6);
    }

    function test_failure_brokenTokenViewsDoNotRevert() public {
        _defaultHolder(ALICE);
        token.setBreakViews(true);
        vm.expectEmit(address(exec));
        emit AlarmExecutor.ExitSkipped(address(token), ALICE, 1);
        _alarm(ONE_USDC_PRICE, 0);
    }

    function test_leftover_returnedToTheHolder() public {
        _defaultHolder(ALICE);
        router.setTakeBps(7_000);
        _alarm(ONE_USDC_PRICE, 0);
        assertEq(token.balanceOf(ALICE), 300e18);
        assertEq(stable.balanceOf(ALICE), 700e6);
        assertEq(token.balanceOf(address(exec)), 0);
        assertEq(token.violations(), 0);
    }

    // ---------------------------------------------------------------------------------------------------------------
    // Batching (keeperless loop, F3 step 7)
    // ---------------------------------------------------------------------------------------------------------------

    function test_batch_stopsOnLowGasAndResumesFromTheCursor() public {
        address[] memory holders = new address[](6);
        for (uint256 i; i < holders.length; ++i) {
            holders[i] = address(uint160(0x1000 + i));
            _defaultHolder(holders[i]);
        }

        vm.recordLogs();
        vm.prank(PROXY);
        exec.onAlarm{gas: 700_000}(REACTIVE, address(token), 1, ONE_USDC_PRICE, block.timestamp, 0);
        uint256 next = _progressCursor(vm.getRecordedLogs());
        assertGt(next, 0);
        assertLt(next, holders.length);

        uint256 guard;
        while (next < holders.length && guard++ < 10) {
            vm.recordLogs();
            vm.prank(PROXY);
            exec.onAlarm{gas: 700_000}(REACTIVE, address(token), 1, ONE_USDC_PRICE, block.timestamp, next);
            uint256 cursor = _progressCursor(vm.getRecordedLogs());
            next = cursor == 0 ? holders.length : cursor;
        }
        for (uint256 i; i < holders.length; ++i) {
            assertEq(token.balanceOf(holders[i]), 0);
            assertEq(stable.balanceOf(holders[i]), 1_000e6);
        }
    }

    /// @dev Aga's review of #32: a SecondCap holder whose first attempt fails late in a batch must not be left
    ///      half-sold. At every callback gas level, running batches from the returned cursor until `ExitCompleted`
    ///      sells every holder completely through the ladder.
    function test_batch_secondCapHolderIsNeverLeftHalfSold() public {
        address[] memory holders = new address[](3);
        for (uint256 i; i < holders.length; ++i) {
            holders[i] = address(uint160(0x2000 + i));
            _defaultHolder(holders[i]);
        }
        router.setMaxIn(600e18); // the full 1,000 fails; 500 + 500 succeed

        for (uint256 gas = 1_000_000; gas <= 2_000_000; gas += 20_000) {
            uint256 snap = vm.snapshotState();
            uint256 next;
            uint256 guard;
            do {
                vm.recordLogs();
                vm.prank(PROXY);
                exec.onAlarm{gas: gas}(REACTIVE, address(token), 1, ONE_USDC_PRICE, block.timestamp, next);
                uint256 cursor = _progressCursor(vm.getRecordedLogs());
                next = cursor == 0 ? holders.length : cursor;
            } while (next < holders.length && ++guard < 10);
            for (uint256 i; i < holders.length; ++i) {
                assertEq(token.balanceOf(holders[i]), 0, string.concat("half-sold at gas ", vm.toString(gas)));
            }
            vm.revertToState(snap);
        }
    }

    /// @dev Returns the `Progress` cursor, or 0 when the batch emitted `ExitCompleted`.
    function _progressCursor(Vm.Log[] memory logs) internal pure returns (uint256) {
        bytes32 progressTopic = keccak256("Progress(address,uint8,uint256)");
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].topics[0] == progressTopic) {
                (, uint256 cursor) = abi.decode(logs[i].data, (uint8, uint256));
                return cursor;
            }
        }
        return 0;
    }

    function test_coverDebt_isCallable() public {
        vm.mockCall(PROXY, abi.encodeWithSignature("debt(address)", address(exec)), abi.encode(uint256(0)));
        exec.coverDebt();
    }
}
