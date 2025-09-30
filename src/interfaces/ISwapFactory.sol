// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
//工厂合约接口标准
interface ISwapFactory {
    function getPool(address tokenA, address tokenB, uint24 fee) external view returns (address pool); //获取交易对池地址
}