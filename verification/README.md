# 有限域契约验证

- 实现提交 `0e43eeb8fb82315e745d7132ee1e2213463093da`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为对本地 KB01 日志按前缀逐修订订阅。一次交付该修订的全部匹配项及原始字节偏移，保留提交顺序。支持按已有修订恢复，检查游标的边界和历史 CRC32。预算不足、尾部不完整、历史不符或无变化均不推进游标。调用方保持日志与前缀不变并在处理成功后保存游标。不含远程 Watch、自动重连或持久化确认。
- [独立判据及枚举](model.k) 生成 256 个观察值，期望为真的有 23 个，为假的有 233 个。
- 输入边界为三次双键提交，四种前缀、四个起点、四个容量与四类历史状态。核对空值、删除、批次完整性、错位、指纹错误、尾部截断、跳过无关修订及失败隔离。另测文件重开恢复、范围读取和续读。未穷尽任意日志、CRC 碰撞或并发写入。
- 契约文件 SHA-256 为 `038e3ef998875555157a58f0dc26530e6ce5b764aabc52e4706943b60da0ad7d`。

## 结果

```text
states: 511 generated, 256 distinct, 0 left on queue, depth 2
actions (times enabled): Done=255 Evaluate=255
VERDICT: PASS
states: 513 generated, 257 distinct, 0 left on queue, depth 2
actions (times enabled): Done=256 Evaluate=256
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `draft.len > limit` 改为 `draft.len >= limit` 后，第 8 号观察值出现反例。预期 1，实际 0，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
