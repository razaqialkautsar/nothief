// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test, Vm, console} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {AlarmExecutor} from "../../src/executor/AlarmExecutor.sol";
import {ExitMath} from "../../src/libraries/ExitMath.sol";

interface IPoolSlot0 {
    function slot0() external view returns (uint160 sqrtPriceX96, int24, uint16, uint16, uint16, uint8, bool);
}

/// @notice Rehearsal of the planned delegate drill against the **deployed** `AlarmExecutor` on a Base Sepolia fork:
///         holder A re-armed with `AnyPrice` and a 100 DEMO allowance, holder B registered with `SecondCap` and a floor,
///         holder C unregistered. The callback proxy is impersonated. Skipped when BASE_SEPOLIA_RPC_URL is not set.
/// @dev A rehearsal on forked state, not on-chain evidence.
contract DelegateDrillForkTest is Test {
    /// @dev From `deployments/` (deployed by Aga, 3 Dec 2026) and `docs/gates.md` Run 3.
    AlarmExecutor internal constant EXEC = AlarmExecutor(payable(0xb8D1086b581d118981e25A6AeA2d98542f3B23fE));
    address internal constant REACTIVE = 0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9;
    address internal constant PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;
    address internal constant DEMO = 0x8001E313bc10119856AbF33701574cd79800f810;
    address internal constant POOL = 0x467FfbF78682C91289FF152Ff776e732b115b59B;
    address internal constant USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;
    /// @dev Holder A: Aga's testnet wallet, registered in Run 3 and now `Done`.
    address internal constant HOLDER_A = 0x0BbF1c9aEB3930dEb3B0a58501595aBC750c160C;
    uint32 internal constant EID_X = 40161;
    uint8 internal constant REASON_DELEGATE_BASE = 3;
    uint256 internal constant AMOUNT = 100e18;
    uint16 internal constant FULL = 10_000;
    uint16 internal constant SLIPPAGE = 500;
    /// @dev The floor in the drill message: about half the Run 3 reference price (9.74e19).
    uint256 internal constant FLOOR = 48e18;
    /// @dev The default 1,000,000 callback limit minus about 176,000 proxy overhead (docs/gates.md, G1 finding 1).
    uint256 internal constant CALLBACK_GAS = 824_000;

    address internal holderB = makeAddr("holderB");
    address internal holderC = makeAddr("holderC");
    uint256 internal refPrice;

    function setUp() public {
        string memory rpc = vm.envOr("BASE_SEPOLIA_RPC_URL", string(""));
        if (bytes(rpc).length == 0) vm.skip(true);
        vm.createSelectFork(rpc);
        (uint160 sqrtPriceX96,,,,,,) = IPoolSlot0(POOL).slot0();
        refPrice = ExitMath.priceFromSqrtPriceX96(sqrtPriceX96, DEMO < USDC);

        // Step 2 of the drill message: A approves exactly 100 DEMO and re-arms with AnyPrice.
        vm.startPrank(HOLDER_A);
        IERC20(DEMO).approve(address(EXEC), AMOUNT);
        EXEC.updateSettings(DEMO, FULL, SLIPPAGE, AlarmExecutor.FailureMode.AnyPrice, 0);
        vm.stopPrank();

        // Step 3: B holds 100 DEMO and registers with SecondCap and the floor.
        deal(DEMO, holderB, AMOUNT);
        vm.startPrank(holderB);
        IERC20(DEMO).approve(address(EXEC), AMOUNT);
        EXEC.register(DEMO, EID_X, FULL, SLIPPAGE, AlarmExecutor.FailureMode.SecondCap, FLOOR);
        vm.stopPrank();

        // Step 4: C holds 100 DEMO and does nothing.
        deal(DEMO, holderC, AMOUNT);
    }

    function _alarm(uint256 refTs) internal returns (Vm.Log[] memory logs, uint256 gasUsed) {
        vm.recordLogs();
        uint256 g = gasleft();
        vm.prank(PROXY);
        EXEC.onAlarm{gas: CALLBACK_GAS}(REACTIVE, DEMO, REASON_DELEGATE_BASE, refPrice, refTs, 0);
        gasUsed = g - gasleft();
        logs = vm.getRecordedLogs();
    }

    function _report(Vm.Log[] memory logs) internal pure returns (uint256 executed, uint256 failed, bool completed) {
        for (uint256 i; i < logs.length; ++i) {
            bytes32 t = logs[i].topics[0];
            if (t == AlarmExecutor.ExitExecuted.selector) {
                ++executed;
                (uint8 phase, uint8 step, uint256 amountIn, uint256 amountOut, uint256 minOut) =
                    abi.decode(logs[i].data, (uint8, uint8, uint256, uint256, uint256));
                console.log("ExitExecuted user", address(uint160(uint256(logs[i].topics[2]))));
                console.log("  phase / step", phase, step);
                console.log("  amountIn, amountOut, minOut", amountIn, amountOut, minOut);
            } else if (t == AlarmExecutor.ExitFailed.selector) {
                ++failed;
            } else if (t == keccak256("ExitCompleted(address,uint8)")) {
                completed = true;
            }
        }
    }

    /// @dev The planned drill: the price is refreshed shortly before the hijack.
    function test_fork_delegateDrill_freshPrice() public {
        uint256 aDemo = IERC20(DEMO).balanceOf(HOLDER_A);
        uint256 aUsdc = IERC20(USDC).balanceOf(HOLDER_A);
        console.log("reference price (ExitMath unit):", refPrice);
        console.log("expected minOut for B (5% slippage):", ExitMath.minOut(AMOUNT, refPrice, SLIPPAGE));

        (Vm.Log[] memory logs, uint256 gasUsed) = _alarm(block.timestamp);
        (uint256 executed, uint256 failed, bool completed) = _report(logs);
        console.log("onAlarm gas, 2 holders:", gasUsed);

        assertEq(executed, 2, "both holders sold");
        assertEq(failed, 0);
        assertTrue(completed, "one callback is enough");
        assertEq(aDemo - IERC20(DEMO).balanceOf(HOLDER_A), AMOUNT, "A sold exactly its 100 DEMO allowance");
        assertGt(IERC20(USDC).balanceOf(HOLDER_A), aUsdc);
        assertEq(IERC20(DEMO).balanceOf(holderB), 0, "B sold all");
        assertGe(IERC20(USDC).balanceOf(holderB), ExitMath.minOut(AMOUNT, refPrice, SLIPPAGE));
        assertEq(IERC20(DEMO).balanceOf(holderC), AMOUNT, "C untouched");
        assertEq(IERC20(USDC).balanceOf(holderC), 0);
        assertEq(IERC20(DEMO).balanceOf(address(EXEC)), 0);
        assertEq(IERC20(USDC).balanceOf(address(EXEC)), 0);
        console.log("USDC received: A", IERC20(USDC).balanceOf(HOLDER_A) - aUsdc, "B", IERC20(USDC).balanceOf(holderB));
    }

    /// @dev If the price is not refreshed (older than 1 hour), B's minOut comes from the floor and the sale still runs.
    function test_fork_delegateDrill_stalePriceUsesTheFloor() public {
        vm.warp(block.timestamp + 2 hours);
        (Vm.Log[] memory logs,) = _alarm(block.timestamp - 2 hours);
        (uint256 executed,,) = _report(logs);
        assertEq(executed, 2);
        assertGe(IERC20(USDC).balanceOf(holderB), ExitMath.minOut(AMOUNT, FLOOR, 0));
    }

    /// @dev Step 7: restoring the delegate raises a second alarm. Both holders are `Done`, so nothing is sold.
    function test_fork_delegateDrill_restoreSellsNothing() public {
        _alarm(block.timestamp);
        uint256 aDemo = IERC20(DEMO).balanceOf(HOLDER_A);
        (Vm.Log[] memory logs,) = _alarm(block.timestamp);
        (uint256 executed, uint256 failed,) = _report(logs);
        assertEq(executed + failed, 0);
        assertEq(IERC20(DEMO).balanceOf(HOLDER_A), aDemo);
    }

    /// @dev The trap from the drill message: without the 100 DEMO cap, A's whole balance would be sold.
    function test_fork_delegateDrill_maxAllowanceWouldSellEverything() public {
        vm.prank(HOLDER_A);
        IERC20(DEMO).approve(address(EXEC), type(uint256).max);
        uint256 aDemo = IERC20(DEMO).balanceOf(HOLDER_A);
        console.log("A's DEMO balance:", aDemo);
        (Vm.Log[] memory logs,) = _alarm(block.timestamp);
        _report(logs);
        console.log("A's DEMO left after the alarm:", IERC20(DEMO).balanceOf(HOLDER_A));
        assertLt(IERC20(DEMO).balanceOf(HOLDER_A), aDemo - AMOUNT);
    }
}
