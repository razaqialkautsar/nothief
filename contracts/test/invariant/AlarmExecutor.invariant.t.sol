// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {AlarmExecutor} from "../../src/executor/AlarmExecutor.sol";
import {MockStable, MockOFT, MockRouter} from "../mocks/AlarmExecutorMocks.sol";
import {AlarmExecutorFixture} from "../unit/AlarmExecutor.t.sol";

/// @dev Drives the executor with random balances, allowances, prices, router failures, settings and callbacks.
contract AlarmExecutorHandler is Test {
    address internal constant PROXY = address(0x9A0);
    address internal constant REACTIVE = address(0xAEAC);
    uint256 internal constant ONE_USDC_PRICE = 1e24;

    AlarmExecutor internal immutable EXEC;
    MockOFT internal immutable TOKEN;
    MockStable internal immutable STABLE;
    MockRouter internal immutable ROUTER;
    address[] internal holders;

    /// @notice Callbacks that reverted (invariant 5).
    uint256 public callbackReverts;
    /// @notice Holders from whom one callback pulled more than `min(balance, allowance)` at its start (invariant 3).
    uint256 public capViolations;
    /// @notice Holders whose stablecoin balance went up without their tokens going down (invariant 1).
    uint256 public proceedsViolations;
    uint256 public callbacks;

    constructor(AlarmExecutor exec, MockOFT token, MockStable stable, MockRouter router, address[] memory holders_) {
        EXEC = exec;
        TOKEN = token;
        STABLE = stable;
        ROUTER = router;
        holders = holders_;
    }

    function holderCount() external view returns (uint256) {
        return holders.length;
    }

    function holderAt(uint256 i) external view returns (address) {
        return holders[i];
    }

    function mint(uint256 who, uint256 amount) external {
        TOKEN.mint(holders[who % holders.length], bound(amount, 0, 1e30));
    }

    function burn(uint256 who, uint256 amount) external {
        address h = holders[who % holders.length];
        TOKEN.burn(h, bound(amount, 0, TOKEN.balanceOf(h)));
    }

    function approve(uint256 who, uint256 amount) external {
        vm.prank(holders[who % holders.length]);
        TOKEN.approve(address(EXEC), amount);
    }

    function setRate(uint256 rate) external {
        ROUTER.setRate(bound(rate, 0, ONE_USDC_PRICE * 10));
    }

    function setMaxIn(uint256 maxIn) external {
        ROUTER.setMaxIn(bound(maxIn, 0, 1e30));
    }

    function setTake(uint256 bps) external {
        ROUTER.setTakeBps(bound(bps, 1, 10_000));
    }

    function setFail(uint256 who, bool on) external {
        ROUTER.setFailFor(holders[who % holders.length], on);
    }

    function rearm(uint256 who, uint16 portion, uint16 slippage, uint8 mode, uint256 floor) external {
        AlarmExecutor.FailureMode m = AlarmExecutor.FailureMode(mode % 3);
        portion = uint16(bound(portion, 1, 10_000));
        slippage = uint16(bound(slippage, 0, 10_000));
        floor = m == AlarmExecutor.FailureMode.AnyPrice
            ? bound(floor, 0, ONE_USDC_PRICE * 2)
            : bound(floor, 1, ONE_USDC_PRICE * 2);
        vm.prank(holders[who % holders.length]);
        EXEC.updateSettings(address(TOKEN), portion, slippage, m, floor);
    }

    function alarm(uint256 refPrice, uint256 age, uint256 cursor, uint256 gas) external {
        refPrice = bound(refPrice, 0, ONE_USDC_PRICE * 10);
        age = bound(age, 0, 3 hours);
        uint256 ts = block.timestamp > age ? block.timestamp - age : 0;
        _callback(
            abi.encodeCall(AlarmExecutor.onAlarm, (REACTIVE, address(TOKEN), 1, refPrice, ts, cursor)), cursor, gas
        );
    }

    function confirm(uint256 cursor, uint256 gas) external {
        _callback(abi.encodeCall(AlarmExecutor.onConfirm, (REACTIVE, address(TOKEN), cursor)), cursor, gas);
    }

    /// @dev Snapshots each holder's cap and balances, runs one callback as the proxy, and checks the per-call rules.
    function _callback(bytes memory data, uint256 cursor, uint256 gas) private {
        cursor = bound(cursor, 0, holders.length);
        // Callback gas as the proxy forwards it: from a bare minimum up to the 1,000,000 default limit.
        gas = bound(gas, 400_000, 1_000_000);
        // Re-encode the cursor: the selector and the first arguments stay as given.
        assembly ("memory-safe") {
            let len := mload(data)
            mstore(add(data, len), cursor)
        }

        uint256 n = holders.length;
        uint256[] memory caps = new uint256[](n);
        uint256[] memory pulledBefore = new uint256[](n);
        uint256[] memory tokensBefore = new uint256[](n);
        uint256[] memory stableBefore = new uint256[](n);
        for (uint256 i; i < n; ++i) {
            address h = holders[i];
            uint256 bal = TOKEN.balanceOf(h);
            uint256 allow = TOKEN.allowance(h, address(EXEC));
            caps[i] = bal < allow ? bal : allow;
            pulledBefore[i] = TOKEN.pulledTotal(h);
            tokensBefore[i] = bal;
            stableBefore[i] = STABLE.balanceOf(h);
        }

        ++callbacks;
        vm.prank(PROXY);
        (bool ok,) = address(EXEC).call{gas: gas}(data);
        if (!ok) ++callbackReverts;

        for (uint256 i; i < n; ++i) {
            address h = holders[i];
            uint256 netPulled = tokensBefore[i] - TOKEN.balanceOf(h);
            if (TOKEN.pulledTotal(h) - pulledBefore[i] > caps[i] || netPulled > caps[i]) ++capViolations;
            if (STABLE.balanceOf(h) > stableBefore[i] && netPulled == 0) ++proceedsViolations;
        }
    }
}

/// @dev The five executor invariants (PRD.md section 8.2). Invariant 4 (callback access) is a fuzz test in
///      `AlarmExecutor.t.sol`: the handler only ever calls as the proxy, so it cannot exercise it.
contract AlarmExecutorInvariantTest is AlarmExecutorFixture {
    AlarmExecutorHandler internal handler;

    function setUp() public override {
        super.setUp();
        address[] memory holders = new address[](4);
        for (uint256 i; i < holders.length; ++i) {
            holders[i] = address(uint160(0x5000 + i));
            _defaultHolder(holders[i]);
        }
        handler = new AlarmExecutorHandler(exec, token, stable, router, holders);
        targetContract(address(handler));
    }

    /// @dev Invariant 1: the router only ever paid the holder whose tokens were just pulled, and no holder gained
    ///      stablecoin without losing tokens in the same callback.
    function invariant_proceedsOnlyToTheSeller() public view {
        assertEq(router.violations(), 0);
        assertEq(handler.proceedsViolations(), 0);
    }

    /// @dev Invariant 2: holder tokens only move holder -> executor -> router (or back to that holder), and the
    ///      executor never keeps tokens or stablecoin.
    function invariant_singleTokenPath() public view {
        assertEq(token.violations(), 0);
        assertEq(token.balanceOf(address(exec)), 0);
        assertEq(stable.balanceOf(address(exec)), 0);
    }

    /// @dev Invariant 3: one callback never takes more than `min(balance, allowance)` from a holder.
    function invariant_neverMoreThanBalanceOrAllowance() public view {
        assertEq(handler.capViolations(), 0);
    }

    /// @dev Invariant 5: no callback reverted, whatever the holders, prices and router failures were.
    function invariant_callbacksNeverRevert() public view {
        assertEq(handler.callbackReverts(), 0);
    }

    /// @dev The campaign is not vacuous: the handler's own callback path really swaps. A deterministic check, because
    ///      Forge runs `afterInvariant` after every run, and a random run may legitimately make no swap at all (for
    ///      example after `setRate(0)` or a tiny `setMaxIn`), which made a per-run guard flaky in CI.
    function test_handler_alarmReallySwaps() public {
        handler.alarm(ONE_USDC_PRICE, 0, 0, 1_000_000);
        assertEq(handler.callbacks(), 1);
        assertEq(handler.callbackReverts(), 0);
        assertGt(router.swaps(), 0);
    }
}
