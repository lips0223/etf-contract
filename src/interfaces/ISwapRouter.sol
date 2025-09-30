// SPDX-License-Identifier: GPL-2.0-or-later
pragma solidity >=0.7.5;
pragma abicoder v2;

import "@pancakeswap/v3-core/contracts/interfaces/callback/IPancakeV3SwapCallback.sol";
//在uniswap基础上 更改为pancakeswap v3版本
/// @title Router token swapping functionality
/// @notice Functions for swapping tokens via PancakeSwap V3
//交易路径路由合约接口标准 继承自IPancakeV3SwapCallback
interface ISwapRouter is IPancakeV3SwapCallback {
    struct ExactInputSingleParams { //使用结构体 ExactInputSingleParams 来传递单一交易对的交换参数
        address tokenIn;  //代币输入地址
        address tokenOut; //代币输出地址
        uint24 fee; //费率
        address recipient; //接收地址 什么接收地址 
        uint256 deadline; //事件截止时间
        uint256 amountIn; // 输入数量
        uint256 amountOutMinimum; //余额 最小输出数量
        uint160 sqrtPriceLimitX96; //价格限制
    }

    /// @notice Swaps `amountIn` of one token for as much as possible of another token
    /// @param params The parameters necessary for the swap, encoded as `ExactInputSingleParams` in calldata
    /// @return amountOut The amount of the received token
    //exactInputSingle 代币交换函数 单一交易对
    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);

    struct ExactInputParams {
        bytes path;
        address recipient;
        uint256 deadline;
        uint256 amountIn;
        uint256 amountOutMinimum;
    }

    /// @notice Swaps `amountIn` of one token for as much as possible of another along the specified path
    /// @param params The parameters necessary for the multi-hop swap, encoded as `ExactInputParams` in calldata
    /// @return amountOut The amount of the received token
    //exactInput 多重交易对代币交换函数 
    function exactInput(ExactInputParams calldata params) external payable returns (uint256 amountOut);

    struct ExactOutputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 deadline;
        uint256 amountOut;
        uint256 amountInMaximum;
        uint160 sqrtPriceLimitX96;
    }

    /// @notice Swaps as little as possible of one token for `amountOut` of another token
    /// @param params The parameters necessary for the swap, encoded as `ExactOutputSingleParams` in calldata
    /// @return amountIn The amount of the input token
    //精确输出单一交易对代币交换函数
    function exactOutputSingle(ExactOutputSingleParams calldata params) external payable returns (uint256 amountIn);

    struct ExactOutputParams {
        bytes path;
        address recipient;
        uint256 deadline;
        uint256 amountOut;
        uint256 amountInMaximum;
    }

    /// @notice Swaps as little as possible of one token for `amountOut` of another along the specified path (reversed)
    /// @param params The parameters necessary for the multi-hop swap, encoded as `ExactOutputParams` in calldata
    /// @return amountIn The amount of the input token
    //exactOutput 多重交易对代币精确输出交换函数
    function exactOutput(ExactOutputParams calldata params) external payable returns (uint256 amountIn);
}