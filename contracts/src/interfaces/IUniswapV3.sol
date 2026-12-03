// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

/// @notice Minimal Uniswap v3 interfaces used by `AlarmExecutor`. Only the calls it makes.
///         Source: Uniswap v3-core `IUniswapV3Factory.sol` and swap-router-contracts `IV3SwapRouter.sol`.

interface IUniswapV3Factory {
    function getPool(address tokenA, address tokenB, uint24 fee) external view returns (address pool);
}

/// @dev SwapRouter02 `exactInputSingle` has no `deadline` field, unlike the original SwapRouter.
interface ISwapRouter02 {
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }

    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}
