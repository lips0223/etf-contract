// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
//交易路径报价合约接口标准
interface ISwapQuoter {
    function quoteExactInput(bytes memory path, uint256 amountIn) //精确输入报价函数
        external
        view
        returns (
            uint256 amountOut,
            uint160[] memory sqrtPriceX96AfterList,
            uint32[] memory initializedTicksCrossedList,
            uint256 gasEstimate
        );

    function quoteExactOutput(bytes memory path, uint256 amountOut) //精确输出报价函数
        external
        view
        returns (
            uint256 amountIn,
            uint160[] memory sqrtPriceX96AfterList,
            uint32[] memory initializedTicksCrossedList,
            uint256 gasEstimate
        );
}