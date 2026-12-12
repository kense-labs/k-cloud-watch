# 有限域契约验证

- 实现提交 `b14e81325e3ba228b57533ebc5f91c0ec81df2f4`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为消费已解码的单资源类型、单命名空间有序 NDJSON 事件，跟踪至多 64 个名称、UID 和不透明版本。支持 ADDED、MODIFIED、DELETED 和 BOOKMARK，错误码 410 提示重新列举。每条最大 1 MiB，调用方持有连接和缓冲，终止或出错后须释放。未处理 HTTP 分块、鉴权、重连或自动重新列举。
- [独立判据及枚举](model.k) 生成 120 个观察值，期望为真的有 36 个，为假的有 84 个。
- 输入边界为五种事件、两种初始状态、UID 相同或不同、命名空间匹配与否和三种资源版本。核对变化标志、计数、版本与失败保留。另在 TCP 回环测试事件拆分、重放、书签、超时和过期错误。
- 契约文件 SHA-256 为 `c37126dd90c68c019f330c2250b99812e3f37cd387d2b5dfa8cdb390b421d0cf`。

## 结果

```text
states: 239 generated, 120 distinct, 0 left on queue, depth 2
actions (times enabled): Done=119 Evaluate=119
VERDICT: PASS
states: 241 generated, 121 distinct, 0 left on queue, depth 2
actions (times enabled): Done=120 Evaluate=120
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `event == "BOOKMARK"` 改为 `event == "IGNORE"` 后，第 72 号观察值出现反例。预期 1，实际 0，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
