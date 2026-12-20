# k-cloud-watch

K0983 · 资源事件监视 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

消费单命名空间有序 NDJSON 事件及解码后的 LIST 分页，跟踪至多 64 个资源。Session 遇到 HTTP 或事件 410 时保留旧缓存并切换回列举，核对续页令牌、集合版本、命名空间及重复身份，末页才替换缓存并按集合版本生成监听查询。最多 64 页，每页或每条事件 1 MiB。调用方串行发起请求、丢弃旧连接并释放缓冲。未实现 HTTP 分块解码、鉴权、自动传输重连或跨进程持久化。 WatchList 支持单命名空间或集群级资源的初始事件、同步书签和后续增删改，验证 apiVersion、kind 和身份。初始对象只写临时区，在初始结束书签后一次发布，410 丢弃临时区并保留旧快照。emit 对调用方提供的单行对象生成 NDJSON，失败不追加。仅保存元数据，不验证资源完整字段。传输故障后调用方必须丢弃发送状态、重建流。

## 架构与安装

根门面 [`cloud_watch.k`](cloud_watch.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import cloud_watch;`：

```sh
k add kense-labs/k-cloud-watch --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](cloud_watch.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：五种事件、两种初始状态、UID 相同或不同、命名空间匹配与否和三种资源版本。核对变化标志、计数、版本与失败保留。另在 TCP 回环测试事件拆分、重放、书签、超时和过期错误。 每行后置条件还检查一组分页恢复，组合五类续页、两种 410、名称是否重复、命名空间和三种集合版本。未穷尽任意长度的分页或并发响应。 保留原 120 项检查，增加同步前后、有无对象、六种事件和六类字段组合共 144 项，两组 TLC 范围扩大到 263 和 264。端到端另测 64 条上限、重复事件、错误书签、两次 410 与空集替换。未穷尽并发、任意嵌套 JSON 或传输时序。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
