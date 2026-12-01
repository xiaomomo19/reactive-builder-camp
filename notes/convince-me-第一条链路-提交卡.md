# Convince Me · 第一条完整链路 · 提交卡

> 复制下面三块贴到提交框即可。合约与演示均为本项目自己的代码（非示例改名）。

## ① 项目仓库链接

https://github.com/xiaomomo19/convince-me

## ② 三笔交易链接（case #1：大连海水复检，凑钱达标 → 自动抽签）

| 环节 | 链 | 交易 |
|---|---|---|
| 源链事件 `Funded`（凑钱达标） | Sepolia | https://sepolia.etherscan.io/tx/0x4d7a8ecb3068b9a79fd52803ca90b55850682887859d83ea8d12c65ec97b80e7 |
| Reactive `react()`（判断 + 产随机种子 + 请求回调） | Lasna | https://lasna.reactscan.net/tx/0xb57f43661187702ac166e2a7628546fbbf6dc89c37e7e6afa098c2580a56a549 |
| 目标链动作 `Drawn`（回调落地，抽签结果上账） | Sepolia | https://sepolia.etherscan.io/tx/0x3812985710ddc291c8158f7aa1c7e6c6ac7f2ce73903ef8a0a571a635fe4349c |

三笔真实链上成功（均 status=success）。合约地址：源链 `CaseFunding` 0x37772f08…00C3、Reactive `DrawReactive` 0xC67896d8…6A6A、目标链 `CaseLedger` 0xa4b6d65b…7f80。

## ③ 时序图（文字流程图）

```text
出资人
  │ ① createCase(选档) + fund() 凑钱达标
  ▼
Sepolia · CaseFunding ──emit Funded(caseId, 标的, 档位)──┐
  │                                                      │
  │                                    ② Reactive 节点读到 Funded 日志
  │                                                      ▼
  │                             Lasna · DrawReactive.react()
  │                             判断：金额达标 → 产随机种子 → 请求跨链回调
  │                                                      │
  │                                                      │ ③ Callback Proxy
  │                                                      ▼
  │                             Sepolia · CaseLedger.onDrawn()
  │                             按名单快照 + 声明档位随机抽一家实验室
  │                             ──emit Drawn(实验室)──┐
  └─────────────────────────────────────────────────────┘
                                                         ▼
                                              抽签结果上账，永久可查
```

一个源链事件（Funded）→ react() 判断（金额达标、产随机种子）→ 一个目标链动作（onDrawn 抽签上账）。三笔交易对应三个环节。
