// SPDX-License-Identifier: MIT
// MIT License
pragma solidity ^0.8.28;

import {IETF} from "./interfaces/IETF.sol";
import {IWETH} from "./interfaces/IWETH.sol";
import {AggregatorV3Interface} from "./interfaces/AggregatorV3Interface.sol";
import {IETFQuoter} from "./interfaces/IETFQuoter.sol";
import {ISwapRouter} from "./interfaces/ISwapRouter.sol";
import {FullMath} from "./libraries/FullMath.sol";
import {Path} from "./libraries/Path.sol";
import {IERC20} from "@openzeppelin/contracts@5.1.0/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts@5.1.0/interfaces/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts@5.1.0/token/ERC20/utils/SafeERC20.sol";
import {ERC20Upgradeable} from "@openzeppelin/contracts-upgradeable@5.1.0/token/ERC20/ERC20Upgradeable.sol";
import {OwnableUpgradeable} from "@openzeppelin/contracts-upgradeable@5.1.0/access/OwnableUpgradeable.sol";
import {Initializable} from "@openzeppelin/contracts-upgradeable@5.1.0/proxy/utils/Initializable.sol";

contract ETFUpgradeable is
    IETF,
    Initializable,
    ERC20Upgradeable,
    OwnableUpgradeable
{
    using SafeERC20 for IERC20; //给IERC20类型添加SafeERC20的所有函数
    using Path for bytes; //给bytes类型添加Path的所有函数
    using FullMath for uint256; //给uint256类型添加FullMath的所有函数

    uint24 public constant HUNDRED_PERCENT = 1e6; //100%的精度 总权重
    uint256 public constant INDEX_SCALE = 1e36; //指数的精度 v4

    //ETF的基础信息
    address public feeTo; //手续费接收地址
    uint24 public investFee; //投资手续费，单位百万分之一
    uint24 public redeemFee; //赎回手续费，单位百万分之一
    uint256 public minMintAmount; //最小认购数量，单位基础货币的最小单位

    //交易信息
    address public weth; //WETH地址
    address public swapRouter; //交换路由地址
    address public usdt; //USDT地址
    address public etfQuoter; //ETF报价合约地址

    //v3 预言机信息
    uint256 public lastRebalanceTime; //上次再平衡时间
    uint256 public rebalanceInterval; //再平衡时间间隔，单位秒
    uint24 public rebalanceDeviance; //再平衡偏差，单位百万分之一

    //v4 挖矿信息
    address public miningToken; //挖矿奖励代币地址
    uint256 public miningSpeedPerSecond; //每秒挖矿速度，单位挖矿奖励代币的最小单位
    uint256 public miningLastIndex; //最小挖矿指数，放大1e36
    uint256 public lastIndexUpdateTime; //上次挖矿指数更新时间，放大1e36

    mapping(address => address) public getPriceFeed; //资产价格预言机地址映射，资产地址=>预言机地址
    mapping(address => uint24) public getTokenTargetWeight; //资产权重映射，资产地址=>权重，单位百万分之一
    mapping(address => uint256) public supplierLastIndex; //用户挖矿指数映射，用户地址=>挖矿指数，放大1e36
    mapping(address => uint256) public supplierRewardAccrued; //用户已累积挖矿奖励映射，用户地址=>挖矿奖励，单位挖矿奖励代币的最小单位

    address[] private _tokens; //ETF包含的资产列表
    // Token amount required per 1 ETF share，used in the first invest 中文意思：每份ETF份额所需的代币数量，用于首次投资
    uint256[] private _initTokenAmountPerShares; //每份额外所需的代币数量

    //函数修饰器 验证总权重 ETF中所有资产的权重总和必须等于100%
    modifier _checkTotalWeights() {
        address[] memory tokens = _tokens;
        uint24 totalWeights;
        for (uint256 i = 0; i < tokens.length; i++) {
            totalWeights += getTokenTargetWeight[tokens[i]];
        }
        if (totalWeights != HUNDRED_PERCENT) revert InvalidTotalWeights();

        _;
    }

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers(); //禁止初始化 函数被调用 为什么？ 防止实现合约被初始化 为什么防止 实现合约被初始化？ 因为实现合约是一个逻辑合约，不能直接使用
    }

    receive() external payable {} //这是什么意思？ //接收以太币的回退函数  //允许合约接收以太币

    //使用结构体来初始化ETF合约
    struct InitializeParams {
        address owner; //合约所有者地址
        string name; //ETF名称
        string symbol; //ETF符号
        address[] tokens; //ETF包含的资产列表
        uint256[] initTokenAmountPerShares; //每份额外所需的代币数量
        uint256 minMintAmount; //最小认购数量
        address swapRouter; //交换路由地址
        address weth; //WETH地址
        address usdt; //USDT地址
        address etfQuoter; //ETF报价合约地址
        address miningToken; //挖矿奖励代币地址
    }

    //initialize初始化函数  initializer修饰器 确保该函数只能被调用一次
    function initialize(InitializeParams memory params) public initializer {
        __ERC20_init(params.name, params.symbol); //什么意思 这一行 是调用ERC20Upgradeable的初始化函数，设置代币的名称和符号
        __Ownable_init(params.owner); //调用OwnableUpgradeable的初始化函数，设置合约的所有者
        //初始化ETF的基础信息
        _tokens = params.tokens;
        _initTokenAmountPerShares = params.initTokenAmountPerShares;
        minMintAmount = params.minMintAmount;
        swapRouter = params.swapRouter;
        weth = params.weth;
        usdt = params.usdt;
        etfQuoter = params.etfQuoter;
        miningToken = params.miningToken;
    }

    //这是什么的手续费？ 设置投资和赎回手续费
    //只有合约所有者可以调用这个函数
    //feeTo_ 手续费接收地址
    //investFee_ 投资手续费，单位百万分之一
    //redeemFee_ 赎回手续费，单位百万分之一
    function setFee(
        address feeTo_,
        uint24 investFee_,
        uint24 redeemFee_
    ) external onlyOwner {
        feeTo = feeTo_;
        investFee = investFee_;
        redeemFee = redeemFee_;
    }

    //更新最小认购数量
    //只有合约所有者可以调用这个函数
    //newMinMintAmount 新的最小认购数量
    function updateMinMintAmount(uint256 newMinMintAmount) external onlyOwner {
        emit MinMintAmountUpdated(minMintAmount, newMinMintAmount);
        minMintAmount = newMinMintAmount;
    }

    //设置再平衡参数
    //只有合约所有者可以调用这个函数
    //interval_ 再平衡时间间隔，单位秒
    //deviance_ 再平衡偏差，单位百万分之一 v3
    function setPriceFeeds(
        address[] memory tokens,
        address[] memory priceFeeds
    ) external onlyOwner {
        if (tokens.length != priceFeeds.length) revert DifferentArrayLength();
        for (uint256 i = 0; i < tokens.length; i++) {
            getPriceFeed[tokens[i]] = priceFeeds[i];
        }
    }

    //设置资产的目标权重
    //只有合约所有者可以调用这个函数
    //tokens 资产地址列表
    //targetWeights 目标权重列表，单位百万分之一
    function setTokenTargetWeights(
        address[] memory tokens,
        uint24[] memory targetWeights
    ) external onlyOwner {
        if (tokens.length != targetWeights.length) revert InvalidArrayLength();
        for (uint256 i = 0; i < targetWeights.length; i++) {
            getTokenTargetWeight[tokens[i]] = targetWeights[i];
        }
    }

    //更新再平衡时间间隔
    //只有合约所有者可以调用这个函数
    //newInterval 新的再平衡时间间隔，单位秒
    function updateRebalanceInterval(uint256 newInterval) external onlyOwner {
        rebalanceInterval = newInterval;
    }

    //更新再平衡偏差
    //只有合约所有者可以调用这个函数
    //newDeviance 新的再平衡偏差，单位百万分之一
    function updateRebalanceDeviance(uint24 newDeviance) external onlyOwner {
        rebalanceDeviance = newDeviance;
    }

    //添加新的资产到ETF中
    //只有合约所有者可以调用这个函数
    //token 新资产地址
    function addToken(address token) external onlyOwner {
        _addToken(token);
    }

    //移除ETF中的资产
    //只有合约所有者可以调用这个函数
    //token 要移除的资产地址
    function removeToken(address token) external onlyOwner {
        if (
            IERC20(token).balanceOf(address(this)) > 0 ||
            getTokenTargetWeight[token] > 0
        ) revert Forbidden();
        _removeToken(token);
    }

    //更新挖矿速度
    //只有合约所有者可以调用这个函数
    //speed 新的挖矿速度，单位挖矿奖励代币的最小单位
    function updateMiningSpeedPerSecond(uint256 speed) external onlyOwner {
        _updateMiningIndex();
        miningSpeedPerSecond = speed;
    }

    //提取挖矿奖励代币
    //只有合约所有者可以调用这个函数
    //to 接收挖矿奖励代币的地址
    //amount 提取的挖矿奖励代币数量，单位挖矿奖励代币的最小单位
    function withdrawMiningToken(
        address to,
        uint256 amount
    ) external onlyOwner {
        IERC20(miningToken).safeTransfer(to, amount);
    }

    // invest with all tokens, msg.sender need have approved all tokens to this contract
    //投资所有的代币 //msg.sender 需要批准所有代币到这个合约
    //to 接收ETF份额的地址
    //mintAmount 认购的ETF份额数量，单位ETF的最小单位
    function invest(address to, uint256 mintAmount) public {
        uint256[] memory tokenAmounts = _invest(to, mintAmount);
        for (uint256 i = 0; i < _tokens.length; i++) {
            if (tokenAmounts[i] > 0) {
                IERC20(_tokens[i]).safeTransferFrom(
                    msg.sender,
                    address(this),
                    tokenAmounts[i]
                );
            }
        }
    }

    //赎回ETF份额
    //to 接收赎回资产的地址
    //burnAmount 赎回的ETF份额数量，单位ETF的最小单位
    function redeem(address to, uint256 burnAmount) public {
        _redeem(to, burnAmount);
    }

    //使用ETH进行投资
    //to 接收ETF份额的地址
    //mintAmount 认购的ETF份额数量，单位ETF的最小单位
    //swapPaths 交换路径列表，每个路径是一个字节数组，表示从WETH到目标资产的交换路径
    //payable 允许该函数接收以太币
    function investWithETH(
        address to,
        uint256 mintAmount,
        bytes[] memory swapPaths
    ) external payable {
        address[] memory tokens = getTokens();
        if (tokens.length != swapPaths.length) revert InvalidArrayLength();
        uint256[] memory tokenAmounts = getInvestTokenAmounts(mintAmount);

        uint256 maxETHAmount = msg.value;
        IWETH(weth).deposit{value: maxETHAmount}();
        _approveToSwapRouter(weth);

        uint256 totalPaid;
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokenAmounts[i] == 0) continue;
            if (tokens[i] == weth) {
                totalPaid += tokenAmounts[i];
            } else {
                if (!_checkSwapPath(tokens[i], weth, swapPaths[i])) {
                    revert InvalidSwapPath(swapPaths[i]);
                }
                totalPaid += ISwapRouter(swapRouter).exactOutput(
                    ISwapRouter.ExactOutputParams({
                        path: swapPaths[i],
                        recipient: address(this),
                        deadline: block.timestamp,
                        amountOut: tokenAmounts[i],
                        amountInMaximum: type(uint256).max
                    })
                );
            }
        }
        uint256 leftAfterPaid = maxETHAmount - totalPaid;
        if (leftAfterPaid > 0) {
            IWETH(weth).withdraw(leftAfterPaid);
            payable(msg.sender).transfer(leftAfterPaid);
        }

        _invest(to, mintAmount);

        emit InvestedWithETH(to, mintAmount, totalPaid);
    }

    //使用单一代币进行投资
    //srcToken 用于投资的源代币地址
    //to 接收ETF份额的地址
    //mintAmount 认购的ETF份额数量，单位ETF的最小单位
    //maxSrcTokenAmount 用于投资的源代币的最大数量，单位源代币的最小单位
    //swapPaths 交换路径列表，每个路径是一个字节数组，表示从源代币到目标资产的交换路径
    //注意： 1. 用户需要先批准合约从他们的地址中转移源代币  2. 合约会尝试使用源代币交换成ETF所需的各个资产
    //如果交换后剩余的源代币会退还给用户
    function investWithToken(
        address srcToken,
        address to,
        uint256 mintAmount,
        uint256 maxSrcTokenAmount,
        bytes[] memory swapPaths
    ) external {
        address[] memory tokens = getTokens();
        if (tokens.length != swapPaths.length) revert InvalidArrayLength();
        uint256[] memory tokenAmounts = getInvestTokenAmounts(mintAmount);

        IERC20(srcToken).safeTransferFrom(
            msg.sender,
            address(this),
            maxSrcTokenAmount
        );
        _approveToSwapRouter(srcToken);

        uint256 totalPaid;
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokenAmounts[i] == 0) continue;
            if (tokens[i] == srcToken) {
                totalPaid += tokenAmounts[i];
            } else {
                if (!_checkSwapPath(tokens[i], srcToken, swapPaths[i])) {
                    revert InvalidSwapPath(swapPaths[i]);
                }
                totalPaid += ISwapRouter(swapRouter).exactOutput(
                    ISwapRouter.ExactOutputParams({
                        path: swapPaths[i],
                        recipient: address(this),
                        deadline: block.timestamp,
                        amountOut: tokenAmounts[i],
                        amountInMaximum: type(uint256).max
                    })
                );
            }
        }

        uint256 leftAfterPaid = maxSrcTokenAmount - totalPaid;
        if (leftAfterPaid > 0) {
            IERC20(srcToken).safeTransfer(msg.sender, leftAfterPaid);
        }

        _invest(to, mintAmount);

        emit InvestedWithToken(srcToken, to, mintAmount, totalPaid);
    }

    //赎回为ETH
    //to 接收ETH的地址
    //burnAmount 赎回的ETF份额数量，单位ETF的最小单位
    //minETHAmount 最小接受的ETH数量，防止滑点过大
    //swapPaths 交换路径列表，每个路径是一个字节数组，表示从目标资产到WETH的交换路径
    //注意： 1. 合约会将赎回的资产交换为WETH，然后转换为ETH发送给用户
    //2. 用户需要确保提供的交换路径是有效的，否则交易会失败 3. 如果最终收到的ETH数量小于minETHAmount，交易会失败以防止滑点过大
    function redeemToETH(
        address to,
        uint256 burnAmount,
        uint256 minETHAmount,
        bytes[] memory swapPaths
    ) external {
        address[] memory tokens = getTokens();
        if (tokens.length != swapPaths.length) revert InvalidArrayLength();

        uint256[] memory tokenAmounts = _redeem(address(this), burnAmount);

        uint256 totalReceived;
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokenAmounts[i] == 0) continue;
            if (tokens[i] == weth) {
                totalReceived += tokenAmounts[i];
            } else {
                if (!_checkSwapPath(tokens[i], weth, swapPaths[i])) {
                    revert InvalidSwapPath(swapPaths[i]);
                }
                _approveToSwapRouter(tokens[i]);
                totalReceived += ISwapRouter(swapRouter).exactInput(
                    ISwapRouter.ExactInputParams({
                        path: swapPaths[i],
                        recipient: address(this),
                        deadline: block.timestamp,
                        amountIn: tokenAmounts[i],
                        amountOutMinimum: 1
                    })
                );
            }
        }

        if (totalReceived < minETHAmount) revert OverSlippage();
        IWETH(weth).withdraw(totalReceived);
        _safeTransferETH(to, totalReceived);

        emit RedeemedToETH(to, burnAmount, totalReceived);
    }

    //赎回为单一代币
    //dstToken 接收赎回资产的目标代币地址
    //to 接收目标代币的地址
    //burnAmount 赎回的ETF份额数量，单位ETF的最小单位
    //minDstTokenAmount 最小接受的目标代币数量，防止滑点过大
    //swapPaths 交换路径列表，每个路径是一个字节数组，表示从目标资产到目标代币的交换路径
    //注意： 1. 合约会将赎回的资产交换为目标代币发送给用户
    //2. 用户需要确保提供的交换路径是有效的，否则交易会失败 3. 如果最终收到的目标代币数量小于minDstTokenAmount，交易会失败以防止
    function redeemToToken(
        address dstToken,
        address to,
        uint256 burnAmount,
        uint256 minDstTokenAmount,
        bytes[] memory swapPaths
    ) external {
        address[] memory tokens = getTokens();
        if (tokens.length != swapPaths.length) revert InvalidArrayLength();

        uint256[] memory tokenAmounts = _redeem(address(this), burnAmount);

        uint256 totalReceived;
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokenAmounts[i] == 0) continue;
            if (tokens[i] == dstToken) {
                IERC20(tokens[i]).safeTransfer(to, tokenAmounts[i]);
                totalReceived += tokenAmounts[i];
            } else {
                if (!_checkSwapPath(tokens[i], dstToken, swapPaths[i])) {
                    revert InvalidSwapPath(swapPaths[i]);
                }
                _approveToSwapRouter(tokens[i]);
                totalReceived += ISwapRouter(swapRouter).exactInput(
                    ISwapRouter.ExactInputParams({
                        path: swapPaths[i],
                        recipient: to,
                        deadline: block.timestamp,
                        amountIn: tokenAmounts[i],
                        amountOutMinimum: 1
                    })
                );
            }
        }

        if (totalReceived < minDstTokenAmount) revert OverSlippage();

        emit RedeemedToToken(dstToken, to, burnAmount, totalReceived);
    }

    //再平衡ETF资产组合
    //只有在满足再平衡时间间隔且总权重有效的情况下才能调用此函数
    //该函数会根据每个资产的目标权重调整资产组合
    //如果某个资产的实际权重偏离目标权重超过设定的偏差范围，则会进行买入或卖出操作以调整该资产的比例
    function rebalance() external _checkTotalWeights {
        // 当前是否到了允许rebalance的时间 block.timestamp 当前区块的时间戳
        //lastRebalanceTime + rebalanceInterval 上次rebalance时间 + rebalance时间间隔
        if (block.timestamp < lastRebalanceTime + rebalanceInterval) {
            revert NotRebalanceTime();
        }
        lastRebalanceTime = block.timestamp;

        // 计算出每个币的市值和总市值
        (
            address[] memory tokens,
            int256[] memory tokenPrices,
            uint256[] memory tokenMarketValues,
            uint256 totalValues
        ) = getTokenMarketValues();

        // 计算每个币需要rebalance进行swap的数量
        int256[] memory tokenSwapableAmounts = new int256[](tokens.length);
        uint256[] memory reservesBefore = new uint256[](tokens.length);
        for (uint256 i = 0; i < tokens.length; i++) {
            reservesBefore[i] = IERC20(tokens[i]).balanceOf(address(this));

            if (getTokenTargetWeight[tokens[i]] == 0) continue;

            uint256 weightedValue = (totalValues *
                getTokenTargetWeight[tokens[i]]) / HUNDRED_PERCENT;
            uint256 lowerValue = (weightedValue *
                (HUNDRED_PERCENT - rebalanceDeviance)) / HUNDRED_PERCENT;
            uint256 upperValue = (weightedValue *
                (HUNDRED_PERCENT + rebalanceDeviance)) / HUNDRED_PERCENT;
            if (
                tokenMarketValues[i] < lowerValue ||
                tokenMarketValues[i] > upperValue
            ) {
                int256 deltaValue = int256(weightedValue) -
                    int256(tokenMarketValues[i]);
                uint8 tokenDecimals = IERC20Metadata(tokens[i]).decimals();

                if (deltaValue > 0) {
                    tokenSwapableAmounts[i] = int256(
                        uint256(deltaValue).mulDiv(
                            10 ** tokenDecimals,
                            uint256(tokenPrices[i])
                        )
                    );
                } else {
                    tokenSwapableAmounts[i] = -int256(
                        uint256(-deltaValue).mulDiv(
                            10 ** tokenDecimals,
                            uint256(tokenPrices[i])
                        )
                    );
                }
            }
        }

        _swapTokens(tokens, tokenSwapableAmounts);

        uint256[] memory reservesAfter = new uint256[](tokens.length);
        for (uint256 i = 0; i < reservesAfter.length; i++) {
            reservesAfter[i] = IERC20(tokens[i]).balanceOf(address(this));
        }

        emit Rebalanced(reservesBefore, reservesAfter);
    }

    //领取挖矿奖励
    //该函数会计算用户自上次领取以来的挖矿奖励，并将奖励发送给用户
    //用户的挖矿指数和已累积奖励会被更新
    function claimReward() external {
        _updateMiningIndex();
        _updateSupplierIndex(msg.sender);

        uint256 claimable = supplierRewardAccrued[msg.sender];
        if (claimable == 0) revert NothingClaimable();

        supplierRewardAccrued[msg.sender] = 0;
        IERC20(miningToken).safeTransfer(msg.sender, claimable);
        emit RewardClaimed(msg.sender, claimable);
    }

    //获取ETF包含的资产列表
    //返回值是一个地址数组，包含所有ETF中的资产地址
    function getTokens() public view returns (address[] memory) {
        return _tokens;
    }

    //获取每份ETF份额所需的代币数量
    //返回值是一个uint256数组，包含每个资产对应的数量，单位资产的最小单位
    function getInitTokenAmountPerShares()
        public
        view
        returns (uint256[] memory)
    {
        return _initTokenAmountPerShares;
    }

    //根据认购的ETF份额数量计算所需的各个资产数量
    //mintAmount 认购的ETF份额数量，单位ETF的最小单位
    //返回值是一个uint256数组，包含每个资产对应的数量，单位资产的最小单位
    function getInvestTokenAmounts(
        uint256 mintAmount
    ) public view returns (uint256[] memory tokenAmounts) {
        uint256 totalSupply = totalSupply();
        tokenAmounts = new uint256[](_tokens.length);
        for (uint256 i = 0; i < _tokens.length; i++) {
            if (totalSupply > 0) {
                uint256 tokenReserve = IERC20(_tokens[i]).balanceOf(
                    address(this)
                );
                // tokenAmount / tokenReserve = mintAmount / totalSupply
                tokenAmounts[i] = tokenReserve.mulDivRoundingUp(
                    mintAmount,
                    totalSupply
                );
            } else {
                tokenAmounts[i] = mintAmount.mulDivRoundingUp(
                    _initTokenAmountPerShares[i],
                    1e18
                );
            }
        }
    }

    //根据赎回的ETF份额数量计算可获得的各个资产数量
    //burnAmount 赎回的ETF份额数量，单位ETF的最小单位
    //返回值是一个uint256数组，包含每个资产对应的数量，单位资产的最小单位
    function getRedeemTokenAmounts(
        uint256 burnAmount
    ) public view returns (uint256[] memory tokenAmounts) {
        if (redeemFee > 0) {
            uint256 fee = (burnAmount * redeemFee) / HUNDRED_PERCENT;
            burnAmount -= fee;
        }

        uint256 totalSupply = totalSupply();
        tokenAmounts = new uint256[](_tokens.length);
        for (uint256 i = 0; i < _tokens.length; i++) {
            uint256 tokenReserve = IERC20(_tokens[i]).balanceOf(address(this));
            // tokenAmount / tokenReserve = burnAmount / totalSupply
            tokenAmounts[i] = tokenReserve.mulDiv(burnAmount, totalSupply);
        }
    }

    //获取ETF中各个资产的市场价值
    //返回值包括：
    //tokens 资产地址列表
    //tokenPrices 资产价格列表，单位价格的最小单位
    //tokenMarketValues 资产市场价值列表，单位为美元的最小单位
    //totalValues 总市场价值，单位为美元的最小单位
    function getTokenMarketValues()
        public
        view
        returns (
            address[] memory tokens,
            int256[] memory tokenPrices,
            uint256[] memory tokenMarketValues,
            uint256 totalValues
        )
    {
        tokens = getTokens();
        uint256 length = tokens.length;
        tokenPrices = new int256[](length);
        tokenMarketValues = new uint256[](length);
        for (uint256 i = 0; i < length; i++) {
            AggregatorV3Interface priceFeed = AggregatorV3Interface(
                getPriceFeed[tokens[i]]
            );
            if (address(priceFeed) == address(0)) {
                revert PriceFeedNotFound(tokens[i]);
            }
            (, tokenPrices[i], , , ) = priceFeed.latestRoundData();

            uint8 tokenDecimals = IERC20Metadata(tokens[i]).decimals();
            uint256 reserve = IERC20(tokens[i]).balanceOf(address(this));
            tokenMarketValues[i] = reserve.mulDiv(
                uint256(tokenPrices[i]),
                10 ** tokenDecimals
            );
            totalValues += tokenMarketValues[i];
        }
    }

    //获取用户当前可领取的挖矿奖励数量
    //supplier 用户地址
    //返回值是用户当前可领取的挖矿奖励数量，单位挖矿奖励代币的最小单位
    function getClaimableReward(
        address supplier
    ) external view returns (uint256) {
        uint256 claimable = supplierRewardAccrued[msg.sender];

        // 计算最新的全局指数
        uint256 globalLastIndex = miningLastIndex;
        uint256 totalSupply = totalSupply();
        uint256 deltaTime = block.timestamp - lastIndexUpdateTime;
        if (totalSupply > 0 && deltaTime > 0 && miningSpeedPerSecond > 0) {
            uint256 deltaReward = miningSpeedPerSecond * deltaTime;
            uint256 deltaIndex = deltaReward.mulDiv(INDEX_SCALE, totalSupply);
            globalLastIndex += deltaIndex;
        }

        // 计算用户可累加的奖励
        uint256 supplierIndex = supplierLastIndex[supplier];
        uint256 supplierSupply = balanceOf(supplier);
        uint256 supplierDeltaIndex;
        if (supplierIndex > 0 && supplierSupply > 0) {
            supplierDeltaIndex = globalLastIndex - supplierIndex;
            uint256 supplierDeltaReward = supplierSupply.mulDiv(
                supplierDeltaIndex,
                INDEX_SCALE
            );
            claimable += supplierDeltaReward;
        }

        return claimable;
    }

    //内部函数，处理投资逻辑
    //to 接收ETF份额的地址
    //mintAmount 认购的ETF份额数量，单位ETF的最小单位
    //返回值是一个uint256数组，包含每个资产对应的数量，单位资产的最小单位
    function _invest(
        address to,
        uint256 mintAmount
    ) internal returns (uint256[] memory tokenAmounts) {
        if (mintAmount < minMintAmount) revert LessThanMinMintAmount();
        tokenAmounts = getInvestTokenAmounts(mintAmount);
        uint256 fee;
        if (investFee > 0) {
            fee = (mintAmount * investFee) / HUNDRED_PERCENT;
            _mint(feeTo, fee);
            _mint(to, mintAmount - fee);
        } else {
            _mint(to, mintAmount);
        }

        emit Invested(to, mintAmount, fee, tokenAmounts);
    }

    //内部函数，处理赎回逻辑
    //to 接收赎回资产的地址
    //burnAmount 赎回的ETF份额数量，单位ETF的最小单位
    //返回值是一个uint256数组，包含每个资产对应的数量，单位资产的最小单位
    function _redeem(
        address to,
        uint256 burnAmount
    ) internal returns (uint256[] memory tokenAmounts) {
        uint256 totalSupply = totalSupply();
        tokenAmounts = new uint256[](_tokens.length);
        _burn(msg.sender, burnAmount);

        uint256 fee;
        if (redeemFee > 0) {
            fee = (burnAmount * redeemFee) / HUNDRED_PERCENT;
            _mint(feeTo, fee);
        }

        uint256 actuallyBurnAmount = burnAmount - fee;
        for (uint256 i = 0; i < _tokens.length; i++) {
            uint256 tokenReserve = IERC20(_tokens[i]).balanceOf(address(this));
            tokenAmounts[i] = tokenReserve.mulDiv(
                actuallyBurnAmount,
                totalSupply
            );
            if (to != address(this) && tokenAmounts[i] > 0) {
                IERC20(_tokens[i]).safeTransfer(to, tokenAmounts[i]);
            }
        }

        emit Redeemed(msg.sender, to, burnAmount, fee, tokenAmounts);
    }

    //内部函数 增加token代币地址 返回值是代币在数组中的索引
    function _addToken(address token) internal returns (uint256 index) {
        for (uint256 i = 0; i < _tokens.length; i++) {
            if (_tokens[i] == token) revert TokenExists();
        }
        index = _tokens.length;
        _tokens.push(token);
        emit TokenAdded(token, index);
    }

    //内部函数 移除token代币地址 返回值是代币在数组中的索引
    function _removeToken(address token) internal returns (uint256 index) {
        for (uint256 i = 0; i < _tokens.length; i++) {
            if (_tokens[i] == token) {
                index = i;
                _tokens[i] = _tokens[_tokens.length - 1];
                _tokens.pop();
                emit TokenRemoved(token, index);
                return index;
            }
        }
        revert TokenNotFound();
    }

    //授权给swapRouter
    //token 需要授权的代币地址
    function _approveToSwapRouter(address token) internal {
        if (
            IERC20(token).allowance(address(this), swapRouter) <
            type(uint256).max
        ) {
            IERC20(token).forceApprove(swapRouter, type(uint256).max);
        }
    }

    // The first token in the path must be tokenA, the last token must be tokenB
    // tokenA 交换路径的起始代币地址
    // tokenB 交换路径的目标代币地址
    // path 交换路径，字节数组格式
    // 返回值是一个布尔值，表示交换路径是否有效 pure纯函数
    function _checkSwapPath(
        address tokenA,
        address tokenB,
        bytes memory path
    ) internal pure returns (bool) {
        (address firstToken, address secondToken, ) = path.decodeFirstPool();
        if (tokenA == tokenB) {
            if (
                firstToken == tokenA &&
                secondToken == tokenA &&
                !path.hasMultiplePools()
            ) {
                return true;
            } else {
                return false;
            }
        } else {
            if (firstToken != tokenA) return false;
            while (path.hasMultiplePools()) {
                path = path.skipToken();
            }
            (, secondToken, ) = path.decodeFirstPool();
            if (secondToken != tokenB) return false;
            return true;
        }
    }

    //交换代币
    //tokens 需要交换的代币地址列表
    //tokenSwapableAmounts 需要交换的代币数量列表，正数表示买入，负数表示卖出，单位代币的最小单位
    //注意： 1. 该函数会先卖出需要卖出的代币，然后用USDT买入需要买入的代币
    //2. 如果卖出后还有剩余的USDT，会按比例买入各个代币
    //3. 该函数假设USDT是ETF中的一个资产
    //4. 该函数假设所有代币都可以通过USDT进行交换
    //5. 该函数假设swapRouter和etfQuoter已经正确设置
    function _swapTokens(
        address[] memory tokens,
        int256[] memory tokenSwapableAmounts
    ) internal {
        // Step1: Sell tokens, make sure have enought usdt balance to buy
        uint256 usdtRemaining = _sellTokens(usdt, tokens, tokenSwapableAmounts);
        // Step2: Use usdt to buy tokens
        usdtRemaining = _buyTokens(
            usdt,
            tokens,
            tokenSwapableAmounts,
            usdtRemaining
        );
        // If there is still usdt left, buy each token proportionally
        if (usdtRemaining > 0) {
            uint256 usdtLeft = usdtRemaining;
            for (uint256 i = 0; i < tokens.length; i++) {
                uint256 amountIn = (usdtRemaining *
                    getTokenTargetWeight[tokens[i]]) / HUNDRED_PERCENT;
                if (amountIn == 0) continue;
                if (amountIn > usdtLeft) {
                    amountIn = usdtLeft;
                }
                (bytes memory path, ) = IETFQuoter(etfQuoter).quoteExactIn(
                    usdt,
                    tokens[i],
                    amountIn
                );
                ISwapRouter(swapRouter).exactInput(
                    ISwapRouter.ExactInputParams({
                        path: path,
                        recipient: address(this),
                        deadline: block.timestamp,
                        amountIn: amountIn,
                        amountOutMinimum: 1
                    })
                );
                usdtLeft -= amountIn;
                if (usdtLeft == 0) break;
            }
        }
    }

    //买入代币
    //usdt_ 用于买入的USDT地址
    //tokens 需要买入的代币地址列表
    //tokenSwapableAmounts 需要买入的代币数量列表，正数表示买入，负数表示卖出，单位代币的最小单位
    function _sellTokens(
        address usdt_,
        address[] memory tokens,
        int256[] memory tokenSwapableAmounts
    ) internal returns (uint256 usdtRemaining) {
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokenSwapableAmounts[i] < 0) {
                uint256 amountIn = uint256(-tokenSwapableAmounts[i]);
                (bytes memory path, ) = IETFQuoter(etfQuoter).quoteExactIn(
                    tokens[i],
                    usdt_,
                    amountIn
                );
                _approveToSwapRouter(tokens[i]);
                usdtRemaining += ISwapRouter(swapRouter).exactInput(
                    ISwapRouter.ExactInputParams({
                        path: path,
                        recipient: address(this),
                        deadline: block.timestamp,
                        amountIn: amountIn,
                        amountOutMinimum: 1
                    })
                );
            }
        }
    }

    //买入代币 //usdt_ 用于买入的USDT地址
    //tokens 需要买入的代币地址列表
    //tokenSwapableAmounts 需要买入的代币数量列表，正数表示买入，负数表示卖出，单位代币的最小单位
    //usdtRemaining 剩余的USDT数量，单位USDT的最小单位
    function _buyTokens(
        address usdt_,
        address[] memory tokens,
        int256[] memory tokenSwapableAmounts,
        uint256 usdtRemaining
    ) internal returns (uint256 usdtLeft) {
        usdtLeft = usdtRemaining;
        _approveToSwapRouter(usdt);
        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokenSwapableAmounts[i] > 0) {
                (bytes memory path, uint256 amountIn) = IETFQuoter(etfQuoter)
                    .quoteExactOut(
                        usdt_,
                        tokens[i],
                        uint256(tokenSwapableAmounts[i])
                    );
                if (usdtLeft >= amountIn) {
                    usdtLeft -= ISwapRouter(swapRouter).exactOutput(
                        ISwapRouter.ExactOutputParams({
                            path: path,
                            recipient: address(this),
                            deadline: block.timestamp,
                            amountOut: uint256(tokenSwapableAmounts[i]),
                            amountInMaximum: type(uint256).max
                        })
                    );
                } else if (usdtLeft > 0) {
                    (path, ) = IETFQuoter(etfQuoter).quoteExactIn(
                        usdt,
                        tokens[i],
                        usdtLeft
                    );
                    ISwapRouter(swapRouter).exactInput(
                        ISwapRouter.ExactInputParams({
                            path: path,
                            recipient: address(this),
                            deadline: block.timestamp,
                            amountIn: usdtLeft,
                            amountOutMinimum: 1
                        })
                    );
                    usdtLeft = 0;
                    break;
                }
            }
        }
    }

    //_safeTransferETH 内部函数，安全地转移ETH
    //to 接收ETH的地址
    //value 转移的ETH数量，单位wei
    function _safeTransferETH(address to, uint256 value) internal {
        (bool success, ) = to.call{value: value}(new bytes(0));
        if (!success) revert SafeTransferETHFailed();
    }

    //_updateMiningIndex 内部函数，更新全局挖矿指数
    //该函数会根据挖矿速度和时间差计算新的全局挖矿指数
    //如果是第一次更新，会初始化挖矿指数和更新时间
    //如果总供应量为0或挖矿速度为0，只会更新时间
    //否则会计算时间差内的挖矿奖励，并更新全局挖矿指数和更新时间
    function _updateMiningIndex() internal {
        if (miningLastIndex == 0) {
            miningLastIndex = INDEX_SCALE;
            lastIndexUpdateTime = block.timestamp;
        } else {
            uint256 totalSupply = totalSupply();
            uint256 deltaTime = block.timestamp - lastIndexUpdateTime;
            if (totalSupply > 0 && deltaTime > 0 && miningSpeedPerSecond > 0) {
                uint256 deltaReward = miningSpeedPerSecond * deltaTime;
                uint256 deltaIndex = deltaReward.mulDiv(
                    INDEX_SCALE,
                    totalSupply
                );
                miningLastIndex += deltaIndex;
                lastIndexUpdateTime = block.timestamp;
            } else if (deltaTime > 0) {
                lastIndexUpdateTime = block.timestamp;
            }
        }
    }

    //_updateSupplierIndex 内部函数，更新用户的挖矿指数和累积奖励
    //supplier 用户地址
    //该函数会根据用户的持有量和全局挖矿指数计算用户自上次更新以来的挖矿奖励
    //并将奖励累积到用户的已累积奖励中
    //最后会更新用户的挖矿指数为当前的全局挖矿指数
    function _updateSupplierIndex(address supplier) internal {
        uint256 lastIndex = supplierLastIndex[supplier];
        uint256 supply = balanceOf(supplier);
        uint256 deltaIndex;
        if (lastIndex > 0 && supply > 0) {
            deltaIndex = miningLastIndex - lastIndex;
            uint256 deltaReward = supply.mulDiv(deltaIndex, INDEX_SCALE);
            supplierRewardAccrued[supplier] += deltaReward;
        }
        supplierLastIndex[supplier] = miningLastIndex;
        emit SupplierIndexUpdated(supplier, deltaIndex, miningLastIndex);
    }

    // override ERC20 _update function
    //重写ERC20的_update函数
    //该函数在每次代币转移时调用
    //会先更新全局挖矿指数，然后更新发送方和接收方的挖矿指数
    //最后调用父类的_update函数完成代币转移
    function _update(
        address from,
        address to,
        uint256 value
    ) internal override {
        _updateMiningIndex();
        if (from != address(0)) _updateSupplierIndex(from);
        if (to != address(0)) _updateSupplierIndex(to);
        super._update(from, to, value);
    }

    // Storage gaps
    uint256[50] private __gap; //给合约预留存储空间，以便将来升级合约时添加新的状态变量
}
