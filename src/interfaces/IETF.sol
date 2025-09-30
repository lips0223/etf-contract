// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

interface IETF {
    error LessThanMinMintAmount(); //少于最小铸币量的错误
    error TokenNotFound(); //代币未找到错误
    error TokenExists(); //代币已存在的错误
    error InvalidSwapPath(bytes swapPath); //不合法的交换路径错误
    error InvalidArrayLength(); //数组长度不合法错误
    error OverSlippage(); //滑点过大错误
    error SafeTransferETHFailed(); //安全转账ETH失败错误
    error DifferentArrayLength(); //不同数组长度错误
    error NotRebalanceTime(); //没有到再平衡时间错误
    error InvalidTotalWeights(); //非法的代币总权重错误
    error Forbidden(); //不允许的操作错误
    error PriceFeedNotFound(address token); //价格源未找到错误
    error NothingClaimable(); //没有代币可领取错误

    //投资，赎回，更新等事件
    event Invested(address to, uint256 mintAmount, uint256 investFee, uint256[] tokenAmounts);
    event Redeemed(address sender, address to, uint256 burnAmount, uint256 redeemFee, uint256[] tokenAmounts); //赎回事件
    event MinMintAmountUpdated(uint256 oldMinMintAmount, uint256 newMinMintAmount); //最小铸币量更新事件
    event TokenAdded(address token, uint256 index); //增加token事件
    event TokenRemoved(address token, uint256 index); //移除token事件
    event InvestedWithETH(address to, uint256 mintAmount, uint256 paidAmount); //用ETH投资事件
    event InvestedWithToken(address indexed srcToken, address to, uint256 mintAmount, uint256 totalPaid); //用ERC20代币投资事件
    event RedeemedToETH(address to, uint256 burnAmount, uint256 receivedAmount); //赎回为ETH事件
    event RedeemedToToken(address indexed dstToken, address to, uint256 burnAmount, uint256 receivedAmount); //赎回为ERC20代币事件
    event Rebalanced(uint256[] reservesBefore, uint256[] reservesAfter); //再平衡事件
    event SupplierIndexUpdated(address indexed supplier, uint256 deltaIndex, uint256 lastIndex); //支持者指数更新事件 也就是用户的挖矿指数更新
    event RewardClaimed(address indexed supplier, uint256 claimedAmount); //可领取奖励事件

    function setFee(address feeTo_, uint24 investFee_, uint24 redeemFee_) external; //设置费用

    function updateMinMintAmount(uint256 newMinMintAmount) external; //更新最小铸币量

    function invest(address to, uint256 mintAmount) external; //投资函数

    function redeem(address to, uint256 burnAmount) external; //赎回函数

    function investWithETH(address to, uint256 mintAmount, bytes[] memory swapPaths) external payable; //用ETH投资函数

    function investWithToken(
        address srcToken,
        address to,
        uint256 mintAmount,
        uint256 maxSrcTokenAmount,
        bytes[] memory swapPaths
    ) external;  //用ERC20代币投资函数

    function redeemToETH(address to, uint256 burnAmount, uint256 minETHAmount, bytes[] memory swapPaths) external; //赎回为ETH函数

    function redeemToToken(
        address dstToken,
        address to,
        uint256 burnAmount,
        uint256 minDstTokenAmount,
        bytes[] memory swapPaths
    ) external; //赎回为ERC20代币函数

    function rebalance() external; //再平衡函数

    function setPriceFeeds(address[] memory tokens, address[] memory priceFeeds) external; //设置价格源函数

    function setTokenTargetWeights(address[] memory tokens, uint24[] memory targetWeights) external; //设置目标代币权重函数

    function updateRebalanceInterval(uint256 newInterval) external; //更新再平衡时间间隔函数

    function updateRebalanceDeviance(uint24 newDeviance) external; //更新再平衡偏差函数

    function addToken(address token) external; //增加ERC20代币函数

    function removeToken(address token) external; //移除ERC20代币函数

    function updateMiningSpeedPerSecond(uint256 speed) external;//更新每秒挖矿速度函数

    function claimReward() external; //领取奖励函数

    function feeTo() external view returns (address); //费用接收地址

    function investFee() external view returns (uint24); //投资费用

    function redeemFee() external view returns (uint24); //赎回费用

    function minMintAmount() external view returns (uint256 minMintAmount); //最小铸币量

    function getTokens() external view returns (address[] memory); //获取代币列表

    function getInitTokenAmountPerShares() external view returns (uint256[] memory); //获取初始代币数量每份额

    function getInvestTokenAmounts(uint256 mintAmount) external view returns (uint256[] memory tokenAmounts); //获取投资代币数量

    function getRedeemTokenAmounts(uint256 burnAmount) external view returns (uint256[] memory tokenAmounts); //获取赎回代币数量

    function swapRouter() external view returns (address); //交易路径路由地址

    function weth() external view returns (address); //weth转换函数

    function usdt() external view returns (address); //usdt地址

    function lastRebalanceTime() external view returns (uint256); //上次再平衡时间

    function rebalanceInterval() external view returns (uint256); //再平衡时间间隔

    function rebalanceDeviance() external view returns (uint24);//再平衡偏差

    function getPriceFeed(address token) external view returns (address priceFeed); //获取价格源地址

    function getTokenTargetWeight(address token) external view returns (uint24 targetWeight); //获取代币目标权重

    function getTokenMarketValues() //获取代币市场价值
        external
        view
        returns (
            address[] memory tokens,
            int256[] memory tokenPrices,
            uint256[] memory tokenMarketValues,
            uint256 totalValues
        );

    function miningToken() external view returns (address); //铸造挖矿代币地址

    function INDEX_SCALE() external view returns (uint256); //指数缩放常量

    function miningSpeedPerSecond() external view returns (uint256); //每秒挖矿速度

    function miningLastIndex() external view returns (uint256);//最后挖矿指数

    function lastIndexUpdateTime() external view returns (uint256);//上次指数更新时间

    function supplierLastIndex(address supplier) external view returns (uint256); //流动性池拥有者最后指数

    function supplierRewardAccrued(address supplier) external view returns (uint256);//LP拥有者已累积奖励

    function getClaimableReward(address supplier) external view returns (uint256);//获取可领取奖励
}