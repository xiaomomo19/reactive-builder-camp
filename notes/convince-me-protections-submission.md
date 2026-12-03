# 作业提交：给项目加保护（防误触发 / 防重复 / 设上限）

项目：**ConvinceMe — 不信？那就再验一次**（Reactive Network 三段状态机复检众筹）
仓库：`https://github.com/xiaomomo19/convince-me` · 分支 `main`
Solidity 0.8.29 / Foundry · 全量 `forge test`：**81 passed, 0 failed**

> 本次只新增专项测试与文档，**合约代码一行未改**：三条保护在现有合约里已实现，且链上合约刚部署完毕，改代码会要求重部署、已录的演示与前端地址全部作废。

---

## 1. 三条保护落在哪里

| 作业要求 | 本项目里的等价条件 | 代码位置 | 设计取舍 |
| --- | --- | --- | --- |
| **只在该触发的时候触发**（如价格低于某数才卖、只认指定地址） | 本项目没有价格，条件换成：只认 Lasna 系统合约投递者、只认订阅的**合约地址 + topic0**、档位必须 ≤ 3、事件带的时间戳必须在合理区间、动钱只认指定账本地址 | `src/DrawReactive.sol:181-198`（`react()` 白名单）、`:205-223`（档位/时间复查）、`src/CaseFunding.sol:100-108`（`onlyLedger` / `onlyOwner`）、`src/CaseLedger.sol:199-205`（`onlyServiceProvider + onlyCallbackSender`） | Reactive 里**条件不满足用 return 静默丢弃，不用 revert** —— revert 的交易照样扣 lREACT，会给攻击者留一条烧钱通道 |
| **同一件事不做两次** | 同一个 `Funded` 事件重复投递、同一条抽签回调在目标链重放、重复出资、重复打款/退款 | `src/DrawReactive.sol:205-208`（`watchDeadline != 0` → `Skipped(dup)`）、`src/CaseLedger.sol:206-209`（`onDrawn` 已抽签直接 return）、`src/CaseFunding.sol:189-203` / `:206-211` / `:232-237`（`funded` / `paid` / `refunded` 一次性开关）、`:386-404`（订阅退订幂等） | 两层都挡：Lasna 侧少发一次回调（省钱），Sepolia 侧即使被重放也不重复动钱 |
| **金额设上限**（单次最多动多少、总共最多动多少） | `MAX_PAYOUT = 0.0006 ETH`（单笔结算，= 最高档赏金 0.0003 + 一份罚款 0.0003）、`MAX_TOTAL_SETTLED = 0.01 ETH`（累计）；另外 `fund()` 不允许超募 | `src/CaseFunding.sol:45-49`（常量）、`:123-128`（`_settleGuard()`，`payout` / `refundTimeout` / `refundFault` 每次动钱前都过）、`:189-203`（`OverFund`） | 单笔上界按「赏金 + 一份押金」取，累计上界按演示 10 单留余量；异常状态下也不会被反复提款 |

---

## 2. 测试代码链接

- **专项测试（本次新增，17 个用例）**：<https://github.com/xiaomomo19/convince-me/blob/main/test/Guardrails.t.sol>
- 原有回归测试（64 个用例，也覆盖这些路径）：<https://github.com/xiaomomo19/convince-me/blob/main/test/ConvinceMe.t.sol>

`test/Guardrails.t.sol` 按作业口径分成 G1 / G2 / G3 三组，**每组都有一个「正常执行」和一个「应该被拦下」**：

| 组 | 正常执行 | 被拦下 |
| --- | --- | --- |
| G1 触发条件 | `test_G1_allow_legitFundedEventIsProcessed` | 伪造合约地址 / 错误 topic0 / 非系统调用者 / 时间戳离谱 / 档位越界 / 非账本地址想动钱（6 个） |
| G2 去重 | `test_G2_allow_firstEventExecutesOnce` | 重复 `Funded` / 重放抽签回调 / 凑满后再出资 / 重复打款 / 重复退款（5 个） |
| G3 金额上限 | `test_G3_allow_settlementWithinCapsSucceeds` | 单笔超 `MAX_PAYOUT` / 累计超 `MAX_TOTAL_SETTLED` / 超募（3 个） |

测试用 Foundry 的 `vm.etch` 把 Lasna 系统合约 `0x8888…8888` 换成本地替身，`GuardrailProxy` 模拟目标链 Callback Proxy 投递回调；`FundingHarness` 只暴露 `internal _settleGuard()` 用于精确打上限边界，**不改动任何生产合约**。

---

## 3. `forge test` 输出（真实运行）

```bash
cd /d/Work/AI/ConvinceMeCase/convince-me
forge test --match-contract GuardrailsTest -vv
```

```
Ran 17 tests for test/Guardrails.t.sol:GuardrailsTest
[PASS] test_G1_allow_legitFundedEventIsProcessed() (gas: 1318311)
[PASS] test_G1_block_illegalTierIsIgnored() (gas: 62897)
[PASS] test_G1_block_implausibleTimestampIsSkipped() (gas: 72431)
[PASS] test_G1_block_nonSystemCallerCannotReact() (gas: 38450)
[PASS] test_G1_block_rightContractButWrongTopic() (gas: 70133)
[PASS] test_G1_block_sameTopicButForeignContract() (gas: 85066)
[PASS] test_G1_block_wrongCallerCannotMoveMoney() (gas: 1294845)
[PASS] test_G2_allow_firstEventExecutesOnce() (gas: 1300688)
[PASS] test_G2_block_doublePayoutRejected() (gas: 1379389)
[PASS] test_G2_block_doubleRefundRejected() (gas: 1381962)
[PASS] test_G2_block_duplicateFundedEventDoesNotExecuteTwice() (gas: 1357232)
[PASS] test_G2_block_fundAfterTargetRejected() (gas: 415690)
[PASS] test_G2_block_replayedDrawCallbackDoesNotDoubleCount() (gas: 1353033)
[PASS] test_G3_allow_settlementWithinCapsSucceeds() (gas: 1400438)
[PASS] test_G3_block_cumulativeCapStopsFurtherSettlement() (gas: 516976)
[PASS] test_G3_block_overFundRejected() (gas: 266271)
[PASS] test_G3_block_singleSettlementAboveCap() (gas: 38107)
Suite result: ok. 17 passed; 0 failed; 0 skipped; finished in 6.66ms (25.11ms CPU time)
```

全量（含原有 64 个回归用例）：

```bash
forge test
```

```
Suite result: ok. 17 passed; 0 failed; 0 skipped
Suite result: ok. 64 passed; 0 failed; 0 skipped
Ran 2 test suites in 11.28ms (13.42ms CPU time): 81 tests passed, 0 failed, 0 skipped (81 total tests)
```

> **截图**：作业要的 `forge test` 截图请在终端跑上面任意一条命令后自行截取；上面的输出就是本机真实运行结果，可直接对照。

---

## 4. README「出问题怎么办」链接

**README 精简版（评委向，提交这两个）**：

- 出问题怎么办（README 英文标题 `When Things Go Wrong`）：<https://github.com/xiaomomo19/convince-me/blob/main/README.md#when-things-go-wrong>
- 三条保护与测试证明（README 英文标题 `Three Guardrails and Test Evidence`）：<https://github.com/xiaomomo19/convince-me/blob/main/README.md#three-guardrails-and-test-evidence>

> 中文原文完整保留在 `README.zh.md` / `docs/*.zh.md`；中文版对应锚点为 `README.zh.md#出问题怎么办` 与 `README.zh.md#三条保护与测试证明`。

**详细版**（充值命令、补救通道、部署踩坑、81 个测试覆盖清单）：<https://github.com/xiaomomo19/convince-me/blob/main/docs/RUNBOOK.md>

> README 已按「评委先看得懂」重排（336 行 → 214 行）：主文档只重写叙述措辞，规则与边界、运维手册、全部交易哈希的**技术原文**分别完整保留在 `docs/RULES.md` / `docs/RUNBOOK.md` / `docs/ONCHAIN.md`，信息没有丢弃。README 与 docs 现已英文化（中文原文见 `README.zh.md` / `docs/*.zh.md`），锚点按英文标题生成；若不跳转，打开 README 直接搜标题即可。

README 段落里已写清作业要求的三件事：

1. **合约余额用完会自动停**：Reactive 每个 Cron tick 扣 lREACT，`debt(DrawReactive)` 大于余额时网络**静默暂停投递**，不再触发 `react()`、也不再扣费；但 `cronSubscribed` 仍是 `true`（影子状态，别被骗），要看 `lastTickAt` 判断停了多久。
2. **怎么充值恢复**：直接给 `DrawReactive` 地址转 lREACT 还债，用 `cast call 0x8888…8888 "debt(address)(uint256)" $DRAW_REACTIVE_ADDR` 查到 0 才算真恢复；只想止血可调 `emergencyUnsubscribe()`（仅部署者，不依赖 tick）。
3. **目标链交易失败会怎样**：Lasna 发回调的那个 tick 已划掉待办、退订 Cron；Sepolia 侧回调因 gas 不足或 revert 失败时**钱不动、状态不变**。两条补救通道：任何人 `retryCallback(caseId)` 重发最后一次回调（只重发通知，账本照旧做时间复查与幂等）；部署钱包 `forceSettle(caseId, fault)` 人工兜底，`fault=true` 走 100% 无责退款、不抽成不罚押金。另有 30 分钟 `MAX_WATCH` 强制作废兜底。

> **2026-12-03 本版重新部署信息已同步**：三个新合约地址在 README「真链验证」；8 笔部署交易哈希、本轮 3 单案例（1 超时 + 2 成功）的每步哈希在 `docs/ONCHAIN.md`；5/5/5 窗口、81 个测试、实充 10 lREACT 均已同步。旧版（2026-12-01）地址与哈希已全部替换。

---

## 5. 失败模式说明

**A. 被保护逻辑拦下的情况（测试覆盖）**

| 场景 | 拦在哪里 | 表现 | 代价 |
| --- | --- | --- | --- |
| 伪造事件：topic0 对但 emitter 是陌生合约 | `react()` 合约地址白名单 | 静默 return，不建待办、不发回调 | 0（不 revert，避免白扣 lREACT） |
| 地址对但 topic0 不是订阅的四类 | `react()` 分支过滤 | 静默 return | 0 |
| 非系统合约直接调 `react()` | `onlySystem` | revert | 调用失败 |
| 事件时间戳离谱（未来 2 天）/ 档位 > 3 | `_onFunded()` 数据校验 | `Skipped(badtime)` / 静默丢弃，不建待办 | 0 |
| 非指定账本地址想打款 | `onlyLedger` | `OnlyLedger()` revert | 调用失败 |
| 同一 `caseId` 的 `Funded` 来两次 | `watchDeadline != 0` | `Skipped(dup)`，回调数、订阅数、待办数都不变 | 0 |
| 抽签回调在 Sepolia 重放 | `onDrawn()` 幂等 | 直接 return，`drawnCount` 与资金不变 | 0 |
| 凑满后再出资 / 重复打款 / 重复退款 | `funded` / `paid` / `refunded` | `CaseClosed` / `AlreadyPaid` / `AlreadyRefunded` | 调用失败，钱不重复动 |
| 单笔结算 > 0.0006 ETH | `_settleGuard()` | `PayoutCapExceeded`，`totalSettled` 不变 | 调用失败 |
| 累计结算 > 0.01 ETH | `_settleGuard()` | `SettlementCapExceeded`，状态回滚 | 调用失败 |
| 出资超过档位缺口 | `fund()` | `OverFund`，`raised` 不变 | 调用失败 |

**B. 运行期故障模式（README「出问题怎么办」+ `docs/RUNBOOK.md`）**

| 故障 | 系统表现 | 对资金的影响 | 恢复 |
| --- | --- | --- | --- |
| DrawReactive 的 lREACT 余额耗尽 / 欠费 | 网络静默停投递，`react()` 与 Cron tick 都不再来；`cronSubscribed` 仍显示 `true`、但不再产生新费用 | 钱停在 `CaseFunding`，不自动结算；链上时间仍走，故恢复后按 `lastTickAt` 测停摆时长补时，补不回来则 100% 全额无责退款、**不罚押金** | 给合约地址转 lREACT 还债，`debt()` 归零；必要时 `emergencyUnsubscribe()` 先止血 |
| 目标链（Sepolia）回调失败 / gas 不足 / revert | Lasna 侧已划掉待办并退订 Cron，Sepolia 侧钱不动、状态不变 | case 卡住，不会重复扣款 | `retryCallback(caseId)` 重发通知，或 `forceSettle(caseId, fault)` 人工兜底 |
| 待办异常挂超过 30 分钟 | `MAX_WATCH` 触发 `onForceVoid` 强制作废 | 100% 全额无责退款，不抽成、不罚押金 | 自动，无需人工 |

**边界说明**：抽签用的是 `txHash + 块号 + caseId` 的伪随机（公开可查、非密码学安全），金额与窗口都是测试网微额演示值；真实上线需换成可验证随机源并按检测报价重设档位与押金。

---

## 6. 提交前必做

1. **链接现在还是「预期链接」**：`test/Guardrails.t.sol`、`README.md`、`SUBMISSION.md` 以及新增的 `docs/RULES.md` / `docs/RUNBOOK.md` / `docs/ONCHAIN.md` 都是本地新增/修改，尚未 commit / push（按约定由你自己提交）。push 到 `main` 后上面的 GitHub 链接才会生效。
2. **截图自己截**：终端跑 `forge test --match-contract GuardrailsTest -vv` 或 `forge test`，截包含 `Suite result: ok` / `81 tests passed` 的窗口。
3. **不需要重部署**：合约与 `.env` 未改，链上地址、前端 `VITE_*` 配置、已录的 case 2 / case 3 演示全部保持有效。
