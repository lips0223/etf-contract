// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

interface IWETH {
    function deposit() external payable; //设置存款函数 作用 是将以太币转换为WETH代币 payable 允许合约接收以太币

    function withdraw(uint256 amount) external; //withdraw 函数 作用 是将WETH代币转换回以太币
}