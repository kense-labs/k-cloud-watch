# k-cloud-watch

[English](README.md) | 简体中文

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE) [![K >= 0.8.5](https://img.shields.io/badge/K-%3E%3D0.8.5-0f766e.svg)](https://github.com/kense-labs/klang) [![版本](https://img.shields.io/badge/version-v0.2.2-1d4ed8.svg)](CHANGELOG.md) [![端到端覆盖率](https://img.shields.io/badge/E2E%20Coverage-100.00%25-16a34a.svg)](tests/e2e.k) [![形式化验证](https://img.shields.io/badge/TLC%201.7.4-PASS%20x2-16a34a.svg)](verification/README.md)

**K0983** · K 语言 **资源事件监视** 纯 K 库（所属领域：开发与运维 / 云平台与编排），隶属 [Kense K 语言生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)。

## 功能简介

消费单命名空间有序 NDJSON 事件及解码后的 LIST 分页，跟踪至多 64 个资源。Session 遇到 HTTP 或事件 410 时保留旧缓存并切换回列举，核对续页令牌、集合版本、命名空间及重复身份，末页才替换缓存并按集合版本生成监听查询。最多 64 页，每页或每条事件 1 MiB。调用方串行发起请求、丢弃旧连接并释放缓冲。未实现 HTTP 分块解码、鉴权、自动传输重连或跨进程持久化。 WatchList 支持单命名空间或集群级资源的初始事件、同步书签和后续增删改，验证 apiVersion、kind 和身份。初始对象只写临时区，在初始结束书签后一次发布，410 丢弃临时区并保留旧快照。emit 对调用方提供的单行对象生成 NDJSON，失败不追加。仅保存元数据，不验证资源完整字段。传输故障后调用方必须丢弃发送状态、重建流。

## 架构设计

- **公开门面**：[`cloud_watch.k`](cloud_watch.k)（`namespace cloud_watch;`）对外提供稳定的领域类型、错误诊断与核心 API。
- **隔离内部层**：[`internal/`](internal/)（`cloud_watch_val.k`）采用包级唯一命名空间封装核心算法与不变量，确保多包联合导入零命名冲突。
- **纯 K 零原生依赖**：100% 纯 K（`>=0.8.5`）实现，零 FFI / 零外部非 K 源码，支持 `k.kcl` + `k.lock` 离线确定性锁定。

## 安装与使用

通过最新版 K 语言包管理器（`k >= 0.8.5`）按 SemVer 语义化版本范围安装：

```sh
k add kense-labs/k-cloud-watch --version "^0.2.2"
k lock
k audit
```

在 K 源码中直接导入根模块使用：

```k
import cloud_watch;
```

完整的可运行端到端调用示例（含正常流程、错误诊断与隔离重放）请参见 [`tests/e2e.k`](tests/e2e.k)。

## 测试覆盖率与形式化验证

| 质量门禁 | 状态 | 证据文件 |
| --- | --- | --- |
| 纯 K 纯净度 | **PASS**（零 FFI、零外部非 K 代码） | [`cloud_watch.k`](cloud_watch.k) |
| 端到端测试 | **PASS**（`clang --coverage` + `llvm-cov` 实测 `.k` 源码行覆盖率 **100.00%**） | [`tests/e2e.k`](tests/e2e.k) |
| 形式化验证 | **PASS x2**（264 项有限域观察值，TLC 1.7.4 `Prefix`/`Full` 双规模通过、`able-to-fail` 与 `escape-hatches: 0`） | [`verification/README.md`](verification/README.md) |
| 源码变异测试 | **KILLED**（单点语义变异被独立判据捕获并记录反例） | [`verification/contract.json`](verification/contract.json) |
| 包管理与演进 | **PASS**（`k lock`、`k audit`、`k build -O3 --lto --cpu=native`、`k publish --dry-run` 与消费方安装全通过） | [`k.kcl`](k.kcl) · [`CHANGELOG.md`](CHANGELOG.md) |
| 性能优化 | **PASS**（`-O3 --lto --cpu=native` 原生 LTO 编译与 BCE 边界检查消除） | [`k.kcl`](k.kcl) |


在仓库根目录执行一键本地验证：

```sh
k task ci
```

形式化验证域：五种事件、两种初始状态、UID 相同或不同、命名空间匹配与否和三种资源版本。核对变化标志、计数、版本与失败保留。另在 TCP 回环测试事件拆分、重放、书签、超时和过期错误。 每行后置条件还检查一组分页恢复，组合五类续页、两种 410、名称是否重复、命名空间和三种集合版本。未穷尽任意长度的分页或并发响应。 保留原 120 项检查，增加同步前后、有无对象、六种事件和六类字段组合共 144 项，两组 TLC 范围扩大到 263 和 264。端到端另测 64 条上限、重复事件、错误书签、两次 410 与空集替换。未穷尽并发、任意嵌套 JSON 或传输时序。

## 版本演进与文档

本仓库严格遵循 [SemVer 2.0.0](https://semver.org/) 与 [K 生态版本演进规范](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。

- [变更日志](CHANGELOG.md) · [设计文档](DESIGN.md) · [接口契约](API.md) · [验收标准](ACCEPTANCE.md)

## 开源协议

本项目采用 [MIT 协议](LICENSE) 开源。
