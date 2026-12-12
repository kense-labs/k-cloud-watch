# 有限域契约验证

- 实现提交 `335bc17e35ed262b0e26400ec932faa4b9f5e07b`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为消费单命名空间有序 NDJSON 事件及解码后的 LIST 分页，跟踪至多 64 个资源。Session 遇到 HTTP 或事件 410 时保留旧缓存并切换回列举，核对续页令牌、集合版本、命名空间及重复身份，末页才替换缓存并按集合版本生成监听查询。最多 64 页，每页或每条事件 1 MiB。调用方串行发起请求、丢弃旧连接并释放缓冲。未实现 HTTP 分块解码、鉴权、自动传输重连或跨进程持久化。 WatchList 支持单命名空间或集群级资源的初始事件、同步书签和后续增删改，验证 apiVersion、kind 和身份。初始对象只写临时区，在初始结束书签后一次发布，410 丢弃临时区并保留旧快照。emit 对调用方提供的单行对象生成 NDJSON，失败不追加。仅保存元数据，不验证资源完整字段。传输故障后调用方必须丢弃发送状态、重建流。
- [独立判据及枚举](model.k) 生成 264 个观察值，期望为真的有 50 个，为假的有 214 个。
- 输入边界为五种事件、两种初始状态、UID 相同或不同、命名空间匹配与否和三种资源版本。核对变化标志、计数、版本与失败保留。另在 TCP 回环测试事件拆分、重放、书签、超时和过期错误。 每行后置条件还检查一组分页恢复，组合五类续页、两种 410、名称是否重复、命名空间和三种集合版本。未穷尽任意长度的分页或并发响应。 保留原 120 项检查，增加同步前后、有无对象、六种事件和六类字段组合共 144 项，两组 TLC 范围扩大到 263 和 264。端到端另测 64 条上限、重复事件、错误书签、两次 410 与空集替换。未穷尽并发、任意嵌套 JSON 或传输时序。
- 契约文件 SHA-256 为 `313a2bcb78fef367893a955152030bbe2037ac7753dae8afcd3db6246c95add5`。

## 结果

```text
states: 527 generated, 264 distinct, 0 left on queue, depth 2
actions (times enabled): Done=263 Evaluate=263
VERDICT: PASS
states: 529 generated, 265 distinct, 0 left on queue, depth 2
actions (times enabled): Done=264 Evaluate=264
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `w.synced == end` 改为 `w.synced != end` 后，第 138 号观察值出现反例。预期 1，实际 0，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
