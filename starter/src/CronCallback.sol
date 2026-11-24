// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { AbstractCallback } from "@reactive/src/base/AbstractCallback.sol";

/// @title CronCallback — 定时小实验的目标链回调合约，部署在 Sepolia（也可 Base Sepolia）
/// @notice 每个 Cron tick 收一次回调，记录次数与时间戳。
/// @dev    计时一律用 block.timestamp（目标链时间），不用 block.number——
///         这样换到 Base Sepolia 等快链也一致，符合任务里"目标链用时间戳"的要求。
contract CronCallback is AbstractCallback {
    /// @notice 收到一次 tick 回调就发出，这笔交易哈希就是你要交的证据
    event TickReceived(address indexed reactive, uint256 tick, uint256 timestamp, uint256 count);

    uint256 public count;
    uint256 public lastTick;
    uint256 public firstTimestamp;
    uint256 public lastTimestamp;

    /// @param proxy_    本链的 Callback Proxy 地址（见 docs/cheatsheet.md）
    /// @param reactive_ 允许给它发回调的 CronReactive 合约地址
    constructor(IPayable proxy_, address reactive_) payable AbstractCallback(proxy_, reactive_) {}

    /// @notice 只接受本链 Proxy 转发、且来自指定 Reactive 合约的调用
    function onTick(address reactive_, uint256 tick_)
        external
        onlyServiceProvider
        onlyCallbackSender(reactive_)
    {
        if (count == 0) firstTimestamp = block.timestamp;
        count += 1;
        lastTick = tick_;
        lastTimestamp = block.timestamp;
        emit TickReceived(reactive_, tick_, block.timestamp, count);
    }
}
