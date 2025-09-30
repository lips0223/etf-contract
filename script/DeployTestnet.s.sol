// SPDX-License-Identifier: UNLICENSED
pragma solidity 0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {Upgrades} from "openzeppelin-foundry-upgrades/Upgrades.sol";
import {ETFProtocolToken} from "../src/ETFProtocolToken.sol";
import {ETFQuoter} from "../src/ETFQuoter.sol";
import {ETFUpgradeable} from "../src/ETFUpgradeable.sol";

contract DeployTestnetScript is Script {
    address deployer;

    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);
        deployer = vm.addr(deployerPrivateKey);

        console.log("Deploying to BSC Testnet...");
        console.log("Deployer address:", deployer);

        address ept = deployProtocolToken();  
        console.log("ETFProtocolToken deployed at:", ept);

        address quoter = deployQuoter();
        console.log("ETFQuoter deployed at:", quoter);

        address proxy = deployETFUpgradeable(quoter, ept);
        console.log("ETFUpgradeable Proxy deployed at:", proxy);

        vm.stopBroadcast();
    }

    function deployProtocolToken() public returns (address ept) {
        address defaultAdmin = deployer;
        address minter = deployer;
        ept = address(new ETFProtocolToken(defaultAdmin, minter));
    }

    function deployQuoter() public returns (address quoter) {
        // BSC Testnet addresses
        address wbnb = 0xae13d989daC2f0dEbFf460aC112a837C89BAa7cd;  // WBNB testnet
        address usdt = 0x7ef95a0FEE0Dd31b22626fA2e10Ee6A223F8a684;  // USDT testnet
        
        address[] memory bridgeTokens = new address[](2);
        bridgeTokens[0] = wbnb;
        bridgeTokens[1] = usdt;
        
        // PancakeSwap V3 Testnet addresses  
        address swapQuoter = 0xbC203d7f83677c7ed3F7acEc959963E7F4ECC5C2;   // testnet quoter
        address swapFactory = 0x0BFbCF9fa4f9C56B0F40a671Ad40E0805A091865;  // testnet factory
        
        quoter = address(new ETFQuoter(swapQuoter, swapFactory, bridgeTokens));
    }

    function deployETFUpgradeable(address etfQuoter, address ept) public returns (address proxy) {
        proxy = _deployProxy(etfQuoter, ept);
        _configureETF(proxy, ept);
        console.log("ETF setup completed successfully!");
    }

    function _deployProxy(address etfQuoter, address ept) internal returns (address proxy) {
        string memory name = "TestTop8Coins";
        string memory symbol = "TESTTOP8";

        address[] memory tokens = new address[](3);
        tokens[0] = 0xae13d989daC2f0dEbFf460aC112a837C89BAa7cd; // WBNB
        tokens[1] = 0x7ef95a0FEE0Dd31b22626fA2e10Ee6A223F8a684; // USDT
        tokens[2] = 0x78867BbEeF44f2326bF8DDd1941a4439382EF2A7; // BUSD

        uint256[] memory initTokenAmountPerShares = new uint256[](3);
        initTokenAmountPerShares[0] = 1e18;
        initTokenAmountPerShares[1] = 1e18;
        initTokenAmountPerShares[2] = 1e18;

        ETFUpgradeable.InitializeParams memory params = ETFUpgradeable.InitializeParams(
            deployer,
            name,
            symbol,
            tokens,
            initTokenAmountPerShares,
            1e16, // minMintAmount
            0x1b81D678ffb9C0263b24A97847620C99d213eB14, // swapRouter
            0xae13d989daC2f0dEbFf460aC112a837C89BAa7cd, // WBNB
            0x7ef95a0FEE0Dd31b22626fA2e10Ee6A223F8a684, // USDT
            etfQuoter,
            ept
        );

        proxy = Upgrades.deployTransparentProxy(
            "ETFUpgradeable.sol", 
            deployer, 
            abi.encodeCall(ETFUpgradeable.initialize, (params))
        );
    }

    function _configureETF(address proxy, address ept) internal {
        ETFUpgradeable etf = ETFUpgradeable(payable(proxy));

        // Set fees
        etf.setFee(deployer, 1000, 1000);

        // Set tokens and weights
        address[] memory tokens = new address[](3);
        tokens[0] = 0xae13d989daC2f0dEbFf460aC112a837C89BAa7cd;
        tokens[1] = 0x7ef95a0FEE0Dd31b22626fA2e10Ee6A223F8a684;
        tokens[2] = 0x78867BbEeF44f2326bF8DDd1941a4439382EF2A7;

        address[] memory priceFeeds = new address[](3);
        priceFeeds[0] = 0x2514895c72f50D8bd4B4F9b1110F0D6bD2c97526;
        priceFeeds[1] = 0xEca2605f0BCF2BA5966372C99837b1F182d3D620;
        priceFeeds[2] = 0x9331b55D9830EF609A2aBCfAc0FBCE050A52fdEa;

        uint24[] memory targetWeights = new uint24[](3);
        targetWeights[0] = 333333;
        targetWeights[1] = 333333;
        targetWeights[2] = 333334; // 100% total

        etf.setPriceFeeds(tokens, priceFeeds);
        etf.setTokenTargetWeights(tokens, targetWeights);
        etf.updateRebalanceInterval(30 * 24 * 3600);
        etf.updateRebalanceDeviance(100000);
        etf.updateMiningSpeedPerSecond(1e14);

        // Transfer protocol tokens
        ETFProtocolToken token = ETFProtocolToken(ept);
        uint256 totalSupply = token.totalSupply();
        if (totalSupply > 0) {
            token.transfer(address(etf), totalSupply);
        }
    }
}