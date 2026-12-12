# k-cloud-watch

K0983 · 资源事件监视 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

消费已解码的单资源类型、单命名空间有序 NDJSON 事件，跟踪至多 64 个名称、UID 和不透明版本。支持 ADDED、MODIFIED、DELETED 和 BOOKMARK，错误码 410 提示重新列举。每条最大 1 MiB，调用方持有连接和缓冲，终止或出错后须释放。未处理 HTTP 分块、鉴权、重连或自动重新列举。

## 使用与验证

在消费项目运行 `k add kense-labs/k-cloud-watch` 和 `k lock`，然后在源码中使用 `import cloud_watch;`。

[实现](cloud_watch.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

五种事件、两种初始状态、UID 相同或不同、命名空间匹配与否和三种资源版本。核对变化标志、计数、版本与失败保留。另在 TCP 回环测试事件拆分、重放、书签、超时和过期错误。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
