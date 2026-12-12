# k-cloud-watch

K0983 · 资源事件监视 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

消费单命名空间有序 NDJSON 事件及解码后的 LIST 分页，跟踪至多 64 个资源。Session 遇到 HTTP 或事件 410 时保留旧缓存并切换回列举，核对续页令牌、集合版本、命名空间及重复身份，末页才替换缓存并按集合版本生成监听查询。最多 64 页，每页或每条事件 1 MiB。调用方串行发起请求、丢弃旧连接并释放缓冲。未实现 HTTP 分块解码、鉴权、自动传输重连或跨进程持久化。 WatchList 支持单命名空间或集群级资源的初始事件、同步书签和后续增删改，验证 apiVersion、kind 和身份。初始对象只写临时区，在初始结束书签后一次发布，410 丢弃临时区并保留旧快照。emit 对调用方提供的单行对象生成 NDJSON，失败不追加。仅保存元数据，不验证资源完整字段。传输故障后调用方必须丢弃发送状态、重建流。

## 使用与验证

在消费项目运行 `k add kense-labs/k-cloud-watch` 和 `k lock`，然后在源码中使用 `import cloud_watch;`。

[实现](cloud_watch.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

五种事件、两种初始状态、UID 相同或不同、命名空间匹配与否和三种资源版本。核对变化标志、计数、版本与失败保留。另在 TCP 回环测试事件拆分、重放、书签、超时和过期错误。 每行后置条件还检查一组分页恢复，组合五类续页、两种 410、名称是否重复、命名空间和三种集合版本。未穷尽任意长度的分页或并发响应。 保留原 120 项检查，增加同步前后、有无对象、六种事件和六类字段组合共 144 项，两组 TLC 范围扩大到 263 和 264。端到端另测 64 条上限、重复事件、错误书签、两次 410 与空集替换。未穷尽并发、任意嵌套 JSON 或传输时序。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
