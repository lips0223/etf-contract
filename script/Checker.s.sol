// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {ETFQuoter} from "../src/ETFQuoter.sol";

contract CheckerScript is Script {
    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        address quoterAddress = 0x1e531806f1Db39C8ebdF321AaFF590022858714F;
        address etf = 0xD1649be39BaC5d4605F860a8E6dc8b3a27A47c2B;
        address wbnb = 0xbb4CdB9CBd36B01bD1cBaEBF2De08d9173bc095c;
        uint256 mintAmount = 1e18;

        ETFQuoter quoter = ETFQuoter(quoterAddress);
        (uint256 srcAmount, bytes[] memory swapPaths) = quoter.quoteInvestWithToken(etf, wbnb, mintAmount);
        console.log("srcAmount", srcAmount);

        vm.stopBroadcast();
    }
}