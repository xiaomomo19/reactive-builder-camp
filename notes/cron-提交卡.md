# 定时 Cron 小实验 · 提交卡（照着填链接即可）

> 已全部填好，直接复制即可。

① Reactive 合约地址（Lasna）：
`0x327F4A549d29aAAD1a77c72eD0859732AB1ba82C`  → https://lasna.reactscan.net/address/0x327F4A549d29aAAD1a77c72eD0859732AB1ba82C

② 目标链回调合约地址（Sepolia）：
`0x3950C42479bE087260D927fA3Ffb8956eC4AC465`  → https://sepolia.etherscan.io/address/0x3950C42479bE087260D927fA3Ffb8956eC4AC465

③ 触发交易链接（目标链 TickReceived，共三次）：
- 第 1 次：https://sepolia.etherscan.io/tx/0x38a6e8af7c9c2137a0e015999fc624f5297a3370f940c46c0248b46bcecafe2d
- 第 2 次：https://sepolia.etherscan.io/tx/0x7232f625611752fdf80a03edf2918201ea1dd032a6786bd2676d4ac7aa032d23
- 第 3 次：https://sepolia.etherscan.io/tx/0xfce01ec3b5f67dbcf3c4326bbe5b81496a810c985a51dd221e6dee831ca01ceb

④ 防止无限执行 / 耗尽余额的说明（可直接复制）：

合约构造时设定最多执行 3 次（limit）。每次 Cron tick 触发 react() 时 remaining 减 1，减到 0 后立即调用 SYSTEM.unsubscribe() 取消 Cron 订阅，网络不再唤醒合约，从根源停止。react() 开头还有 stopped/remaining 兜底判断，用 return 而非 revert（revert 照样收费）。预付的 lREACT 和目标链回调 gas 都只够这几次，费用有硬上界，不会耗尽余额。目标链计时使用 block.timestamp，兼容 Base Sepolia 等快链。

⑤ 链上状态佐证（已核对，已附截图）：
- tickCount = 3、remaining = 0、stopped = true → 证明跑满自动停
- count = 3 → 目标链回调恰好三次，没有多跑
- debt = 0 → 费用已结清
