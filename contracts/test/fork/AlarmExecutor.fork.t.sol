// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test, Vm, console} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {AlarmExecutor} from "../../src/executor/AlarmExecutor.sol";
import {ExitMath} from "../../src/libraries/ExitMath.sol";
import {DeployAlarmExecutor} from "../../script/DeployAlarmExecutor.s.sol";

interface IUniswapV3PoolSlot0 {
    function slot0() external view returns (uint160 sqrtPriceX96, int24, uint16, uint16, uint16, uint8, bool);
}

/// @notice Runs `AlarmExecutor` against the real Uniswap v3 SwapRouter02, the G6 DemoOFT/USDC pool and the G2
///         DemoOFT on a Base Sepolia fork. Skipped when BASE_SEPOLIA_RPC_URL is not set.
/// @dev A rehearsal on forked state, not on-chain evidence. The callback proxy is impersonated.
contract AlarmExecutorForkTest is Test {
    /// @dev From `deployments/base-sepolia.json` (G2 and G6, deployed by Aga on 2 Dec 2026).
    address internal constant DEMO_OFT = 0x8001E313bc10119856AbF33701574cd79800f810;
    address internal constant POOL = 0x467FfbF78682C91289FF152Ff776e732b115b59B;
    address internal constant USDC = 0x036CbD53842c5426634e7929541eC2318f3dCF7e;
    address internal constant PROXY = 0x476F44b11F5C942c58f4c8E3d0300E5710743585;
    address internal constant REACTIVE = address(0xAEAC);
    uint32 internal constant EID_X = 40161;
    uint256 internal constant HOLDING = 1_000e18;
    /// @dev The default 1,000,000 callback limit minus about 176,000 proxy overhead (docs/gates.md, G1 finding 1).
    uint256 internal constant CALLBACK_GAS = 824_000;

    AlarmExecutor internal exec;
    uint256 internal refPrice;

    function setUp() public {
        string memory rpc = vm.envOr("BASE_SEPOLIA_RPC_URL", string(""));
        if (bytes(rpc).length == 0) vm.skip(true);
        vm.createSelectFork(rpc);
        exec = new DeployAlarmExecutor().deploy(REACTIVE, 0);
        (uint160 sqrtPriceX96,,,,,,) = IUniswapV3PoolSlot0(POOL).slot0();
        refPrice = ExitMath.priceFromSqrtPriceX96(sqrtPriceX96, DEMO_OFT < USDC);
    }

    function _holder(uint256 i) internal returns (address h) {
        h = makeAddr(string.concat("holder", vm.toString(i)));
        deal(DEMO_OFT, h, HOLDING);
        vm.startPrank(h);
        IERC20(DEMO_OFT).approve(address(exec), type(uint256).max);
        exec.register(DEMO_OFT, EID_X, 10_000, 2_000, AlarmExecutor.FailureMode.SecondCap, refPrice / 2);
        vm.stopPrank();
    }

    function test_fork_registerReadsTheRealBaselines() public {
        vm.recordLogs();
        _holder(0);
        (address pool, uint32 eidX) = exec.tokenConfig(DEMO_OFT);
        assertEq(pool, POOL);
        assertEq(eidX, EID_X);
    }

    function test_fork_alarmSellsToUsdcInTheHoldersWallet() public {
        address h = _holder(0);
        uint256 gasBefore = gasleft();
        vm.prank(PROXY);
        exec.onAlarm{gas: CALLBACK_GAS}(REACTIVE, DEMO_OFT, 1, refPrice, block.timestamp, 0);
        console.log("onAlarm gas, 1 holder:", gasBefore - gasleft());
        console.log("reference price (ExitMath unit):", refPrice);
        console.log("USDC received (6 decimals):", IERC20(USDC).balanceOf(h));

        assertEq(IERC20(DEMO_OFT).balanceOf(h), 0);
        assertGe(IERC20(USDC).balanceOf(h), ExitMath.minOut(HOLDING, refPrice, 2_000));
        assertEq(IERC20(DEMO_OFT).balanceOf(address(exec)), 0);
        assertEq(IERC20(USDC).balanceOf(address(exec)), 0);
    }

    /// @dev Gas of one swap attempt (`executeSwap`) through the real router and pool, cold and warm: checks the
    ///      `SWAP_GAS` budget.
    function test_fork_swapAttemptGasFitsTheBudget() public {
        address a = _holder(0);
        address b = _holder(1);
        vm.startPrank(address(exec));
        uint256 g = gasleft();
        exec.executeSwap(DEMO_OFT, a, HOLDING, 0);
        uint256 cold = g - gasleft();
        g = gasleft();
        exec.executeSwap(DEMO_OFT, b, HOLDING, 0);
        uint256 warm = g - gasleft();
        vm.stopPrank();
        console.log("executeSwap gas, cold:", cold);
        console.log("executeSwap gas, warm:", warm);
        console.log("SWAP_GAS budget:", exec.SWAP_GAS());
        assertLt(cold, exec.SWAP_GAS());
    }

    /// @dev How many holders one callback serves at the default limit: input for gate G4.
    function test_fork_batchSizeAtTheDefaultCallbackLimit() public {
        uint256 n = 6;
        for (uint256 i; i < n; ++i) {
            _holder(i);
        }
        vm.recordLogs();
        vm.prank(PROXY);
        exec.onAlarm{gas: CALLBACK_GAS}(REACTIVE, DEMO_OFT, 1, refPrice, block.timestamp, 0);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        uint256 sold;
        uint256 next = n;
        bytes32 executed = AlarmExecutor.ExitExecuted.selector;
        bytes32 progress = keccak256("Progress(address,uint8,uint256)");
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter != address(exec)) continue;
            if (logs[i].topics[0] == executed) ++sold;
            if (logs[i].topics[0] == progress) (, next) = abi.decode(logs[i].data, (uint8, uint256));
        }
        console.log("holders sold in one callback:", sold);
        console.log("next cursor:", next);
        assertGt(sold, 0);
        assertEq(sold, next);
    }
}
