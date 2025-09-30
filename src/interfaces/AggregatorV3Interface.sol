// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

// solhint-disable-next-line interface-starts-with-i
//chinlink 预言机接口，定义了一组标准函数，用于与 Chainlink 预言机合约进行交互，获取去中心化的外部数据（如价格信息）。
interface AggregatorV3Interface {
    function decimals() external view returns (uint8); //返回数据的精度（如价格数据通常返回 8 或 18，表示小数点后 8 位或 18 位）。

    function description() external view returns (string memory); //返回数据的描述（如 "ETH / USD"）

    function version() external view returns (uint256); //返回预言机接口的版本号，用于区分不同版本的接口实现，确保兼容性。

    //用于获取指定轮次（Round） 的历史数据。
    //Chainlink 预言机的数据是按 “轮次” 更新的，每一轮次对应一组数据（包括价格、时间戳、数据有效性等）。通过 getRoundData，开发者可以查询某一历史轮次的具体信息，用于数据分析、审计或历史价格回溯。
    function getRoundData(
        uint80 _roundId
    )
        external
        view
        returns (
            uint80 roundId, //轮次 ID；
            int256 answer, //answer,    //数据值（如价格）；
            uint256 startedAt, //轮次开始时间戳；
            uint256 updatedAt, //updatedAt,
            uint80 answeredInRound //最终确认数据的轮次 ID。
        );

    //获取最新的一轮数据（如最新价格、时间戳等），返回值包括价格、数据更新时间、数据有效性等信息。
    function latestRoundData()
        external
        view
        returns (
            uint80 roundId,
            int256 answer,
            uint256 startedAt,
            uint256 updatedAt,
            uint80 answeredInRound
        );
}
