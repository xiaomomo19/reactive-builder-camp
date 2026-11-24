// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { AbstractReactive } from "@reactive/src/base/AbstractReactive.sol";

/// @title CronReactive — 定时（Cron）小实验的 Reactive 侧合约，部署在 Lasna
/// @notice 订阅 Lasna 自带的 Cron「闹钟」事件，每个 tick 请求一次目标链回调；
///         跑满 limit 次后自己取消订阅，防止无限执行、烧光预付的 lREACT。
/// @dev    Cron 事件由系统地址 0x...fffFfF 发出，chainId 是 Lasna 自己（block.chainid）。
///         每个 tick 都要计费，所以 limit 一定要设小、订阅要能停。
contract CronReactive is AbstractReactive {
    error NotOwner();
    error ZeroAddress();

    /// @notice 每个 tick 发出，在 Reactscan 上能看到 react() 真的跑了
    event Tick(uint256 indexed reactiveBlock, uint256 remaining);
    /// @notice 达到上限、退订时发出，证明合约自己停下来了
    event Stopped(uint256 atBlock, uint256 totalTicks);

    /// @dev Cron 事件固定来自这个系统地址（不是 0x8888…8888，那是订阅/付费的系统合约）
    address public constant CRON_SOURCE = 0x0000000000000000000000000000000000fffFfF;

    address public immutable OWNER;
    uint256 public immutable CRON_TOPIC_0;
    uint256 public immutable DEST_CHAIN_ID;
    uint64 public constant CALLBACK_GAS_LIMIT = 1_000_000;

    /// @notice 目标链回调合约（部署顺序：本合约 → 回调合约 → 回来 setRecipient）
    address public recipient;
    uint256 public immutable LIMIT;
    /// @notice 剩余可执行的 tick 次数，归零即退订
    uint256 public remaining;
    uint256 public tickCount;
    uint256 public lastTickBlock;
    bool public stopped;

    modifier onlyOwner() {
        if (msg.sender != OWNER) revert NotOwner();
        _;
    }

    /// @param destChainId_ 目标链 chainId（回调合约所在链，如 Sepolia 11155111）
    /// @param cronTopic0_  Cron topic0，例如 Cron10 = 0x04463f...3307b687
    /// @param limit_       最多执行多少次后自动退订
    constructor(uint256 destChainId_, uint256 cronTopic0_, uint256 limit_) payable {
        OWNER = msg.sender;
        DEST_CHAIN_ID = destChainId_;
        CRON_TOPIC_0 = cronTopic0_;
        LIMIT = limit_;
        remaining = limit_;
        SYSTEM.subscribe(block.chainid, CRON_SOURCE, cronTopic0_, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE);
    }

    function setRecipient(address recipient_) external onlyOwner {
        if (recipient_ == address(0)) revert ZeroAddress();
        recipient = recipient_;
    }

    /// @inheritdoc IReactive
    function react(LogRecord calldata log_) external onlySystem {
        // 只认 Cron 这一个订阅（防御性检查）；别的事件用 return 过滤，不 revert（revert 照样收费）
        if (log_.topic0 != CRON_TOPIC_0) return;
        if (stopped || remaining == 0) return;
        // 还没绑定回调地址时不计数、不请求，避免部署间隙白白浪费次数
        if (recipient == address(0)) return;

        tickCount += 1;
        lastTickBlock = block.number;
        remaining -= 1;
        emit Tick(block.number, remaining);

        // 关键：归零就退订——这才是"自动停止"，不会无限跑下去
        if (remaining == 0) {
            stopped = true;
            SYSTEM.unsubscribe(block.chainid, CRON_SOURCE, CRON_TOPIC_0, REACTIVE_IGNORE, REACTIVE_IGNORE, REACTIVE_IGNORE);
            emit Stopped(block.number, tickCount);
        }

        // payload 第一个参数 address(0) 是占位符，Callback Proxy 会替换成本合约地址供目标链鉴权
        bytes memory payload = abi.encodeWithSignature("onTick(address,uint256)", address(0), tickCount);
        SYSTEM.requestCallbackV_1_0(
            ISystemContract.CallbackConfiguration_V_1_0({
                chainId: DEST_CHAIN_ID,
                recipient: recipient,
                gasLimit: CALLBACK_GAS_LIMIT,
                payload: payload
            })
        );
    }
}
