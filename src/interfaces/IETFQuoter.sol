// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
//ETF合约接口标准
interface IETFQuoter {
    error SameTokens(); //相同的代币错误

    function getAllPaths(address tokenA, address tokenB) external view returns (bytes[] memory paths); //获取所有路径

    function quoteInvestWithToken(address etf, address srcToken, uint256 mintAmount) //代币投资函数
        external
        view
        returns (uint256 srcAmount, bytes[] memory swapPaths);

    function quoteRedeemToToken(address etf, address dstToken, uint256 burnAmount) //代币赎回函数
        external
        view
        returns (uint256 dstAmount, bytes[] memory swapPaths);

    function quoteExactOut(address tokenIn, address tokenOut, uint256 amountOut) //代币精确输出函数
        external
        view
        returns (bytes memory path, uint256 amountIn);

    function quoteExactIn(address tokenIn, address tokenOut, uint256 amountIn) //代币精确输入函数
        external
        view
        returns (bytes memory path, uint256 amountOut);

    function getTokenTargetValues(address etf) //获取代币目标值函数
        external
        view
        returns (uint24[] memory tokenTargetWeights, uint256[] memory tokenTargetValues, uint256[] memory tokenReserves);
}