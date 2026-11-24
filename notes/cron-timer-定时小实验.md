# 定时 Cron 小实验（路线 A）大白话版

## 这个作业到底要什么

给合约装一个**闹钟**：每隔一会儿它自己响一次、自己往外发一笔回调。跑够次数后**自己把闹钟关掉**。交作业时给：合约地址 + 至少两次触发的交易链接 + 一段"我怎么防止它无限跑"的说明。

## 三样东西，各在哪条链

| 合约 | 部署在哪 | 干啥 |
|---|---|---|
| CronReactive | Lasna（Reactive 链） | 订阅 Cron 闹钟，每响一次就请求一次回调；跑满 N 次自动退订 |
| CronCallback | Sepolia（目标链） | 收到回调，记下次数和时间戳，发出 TickReceived 事件当证据 |

Cron 事件不是你部署的合约发的，是 **Reactive 网络自带的一个系统地址**（`0x...fffFfF`）定时发的，我们只是去"订阅"它。这跟 D3/D4 订阅你自己部署的合约事件不同，但 `subscribe → react → 回调` 这套骨架完全一样。

## 三步部署（沿用你已经跑通的命令行路线）

先复制一份环境、填好私钥（这本营一直只用测试钱包，私钥填满就 `source`）：

```bash
cd /d/Work/AI/reactive-builder-camp/starter
cp .env .env.cron.bak          # 备份一下当前环境（可选但建议）
# 编辑 .env：确认 PRIVATE_KEY、LASNA_RPC_URL、SEPOLIA_RPC_URL、CALLBACK_PROXY、DEST_CHAIN_ID 都在
set -a; source .env; set +a
```

> Cron 频率默认 `Cron10`（约 10 秒一次），最多 `CRON_LIMIT=3` 次。想更快看到结果可用 Cron1（约 1 秒），想更慢用 Cron100（约 2 分钟）。不填就是 Cron10。

**① Lasna 部署闹钟合约**（带 lREACT 预付款，余额不足就把 `REACTIVE_FUND` 调低）：

```bash
forge script script/DeployCron.s.sol:DeployCronReactive --rpc-url $LASNA_RPC_URL --broadcast
# 输出 CRON_REACTIVE_ADDR=0x... → 填进 .env 的 CRON_REACTIVE_ADDR，重新 source
```

**② Sepolia 部署回调合约**（带一点 ETH 付回调 gas）：

```bash
forge script script/DeployCron.s.sol:DeployCronCallback --rpc-url $SEPOLIA_RPC_URL --broadcast
# 输出 CRON_CALLBACK_ADDR=0x... → 填进 .env 的 CRON_CALLBACK_ADDR，重新 source
```

**③ 回 Lasna 绑定回调地址**（绑定后，下一个 tick 起就开始自动触发）：

```bash
forge script script/DeployCron.s.sol:SetCronRecipient --rpc-url $LASNA_RPC_URL --broadcast
```

## 等结果 & 查证据

绑定后等 30 秒左右（Cron10 约 10 秒一次，3 次约半分钟），然后查目标链回调：

```bash
# 目标链回调次数（应到 3 就停）
cast call -r $SEPOLIA_RPC_URL $CRON_CALLBACK_ADDR 'count()(uint256)'

# 目标链上查 TickReceived 事件，拿这几笔交易哈希当证据
cast logs -r $SEPOLIA_RPC_URL --address $CRON_CALLBACK_ADDR "TickReceived(address,uint256,uint256,uint256)" --from-block <部署回调时的区块号>

# Lasna 上看 react 合约状态：tickCount 应等于 3，remaining=0，stopped=true
cast call -r $LASNA_RPC_URL $CRON_REACTIVE_ADDR 'tickCount()(uint256)'
cast call -r $LASNA_RPC_URL $CRON_REACTIVE_ADDR 'remaining()(uint256)'
cast call -r $LASNA_RPC_URL $CRON_REACTIVE_ADDR 'stopped()(bool)'
```

去浏览器确认交易链接：
- 目标链回调：`https://sepolia.etherscan.io/tx/<TickReceived 那笔的 hash>`（挑两次）
- Reactive 侧：`https://lasna.reactscan.net/address/<CRON_REACTIVE_ADDR>`，能看到 react 交易和退订

## 怎么防止无限执行 / 耗尽余额（这段直接抄进提交）

三层保险，写进合约里：

1. **次数硬上限**：构造时定 `limit`（这里是 3），`react()` 里每执行一次 `remaining -= 1`，减到 0 就**主动 `unsubscribe` 取消 Cron 订阅**。订阅一取消，网络就不再把它叫醒，从根上停住。
2. **兜底早退**：`react()` 开头有 `if (stopped || remaining == 0) return;`，即使退订生效前又混入一个 tick，也直接返回、不再请求回调（用 `return` 不用 `revert`，因为 revert 照样收费）。
3. **余额保护**：预付一笔 lREACT（`REACTIVE_FUND`），每个 tick 从里面扣费；次数封顶意味着总扣费有上界，不会无限烧。目标链回调由接收方用 ETH 付 gas，同样只有 3 次。

补充：目标链计时用的是 `block.timestamp`（链上时间戳），不是 `block.number`，这样就算换到 Base Sepolia 这种快链也一致，符合题目要求。

## 和 D4 有什么不同（帮你串起来）

- D4 是**别人发事件**才触发一次；这里是**网络定时发事件**，不用任何人动手，所以叫"定时执行"。
- 骨架一样：`subscribe → react() → requestCallbackV_1_0 → 目标链回调`。
- 新东西只有一个：订阅的是 Cron 系统地址 + Cron topic；以及 `unsubscribe` 自己关闹钟。
