# k-cloud-watch

English | [简体中文](README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE) [![K >= 0.8.5](https://img.shields.io/badge/K-%3E%3D0.8.5-0f766e.svg)](https://github.com/kense-labs/klang) [![Version](https://img.shields.io/badge/version-v0.2.2-1d4ed8.svg)](CHANGELOG.md) [![E2E Coverage](https://img.shields.io/badge/E2E%20Coverage-100.00%25-16a34a.svg)](tests/e2e.k) [![TLC Verified](https://img.shields.io/badge/TLC%201.7.4-PASS%20x2-16a34a.svg)](verification/README.md)

**K0983** · Pure-K **资源事件监视** library (`开发与运维 / 云平台与编排`) for the [Kense K Language Ecosystem](https://github.com/kense-labs/kense/tree/main/ecosystem).

## Overview

消费单命名空间有序 NDJSON 事件及解码后的 LIST 分页，跟踪至多 64 个资源。Session 遇到 HTTP 或事件 410 时保留旧缓存并切换回列举，核对续页令牌、集合版本、命名空间及重复身份，末页才替换缓存并按集合版本生成监听查询。最多 64 页，每页或每条事件 1 MiB。调用方串行发起请求、丢弃旧连接并释放缓冲。未实现 HTTP 分块解码、鉴权、自动传输重连或跨进程持久化。 WatchList 支持单命名空间或集群级资源的初始事件、同步书签和后续增删改，验证 apiVersion、kind 和身份。初始对象只写临时区，在初始结束书签后一次发布，410 丢弃临时区并保留旧快照。emit 对调用方提供的单行对象生成 NDJSON，失败不追加。仅保存元数据，不验证资源完整字段。传输故障后调用方必须丢弃发送状态、重建流。

## Architecture

- **Public Facade**: [`cloud_watch.k`](cloud_watch.k) (`namespace cloud_watch;`) exposes stable domain types, diagnostics, and primary APIs.
- **Isolated Internals**: [`internal/`](internal/) (`cloud_watch_val.k`) encapsulates core algorithms and invariants in package-scoped namespaces for collision-free multi-package imports.
- **Zero Native/FFI Dependencies**: 100% pure K (`>=0.8.5`), offline-lockable via `k.kcl` + `k.lock`.

## Installation & Usage

Install via the K package manager (`k >= 0.8.5`) with SemVer range resolution:

```sh
k add kense-labs/k-cloud-watch --version "^0.2.2"
k lock
k audit
```

Import the root module in your K source file:

```k
import cloud_watch;
```

See [`tests/e2e.k`](tests/e2e.k) for complete runnable end-to-end examples covering normal flows, error diagnostics, and isolated replay.

## Verification & Quality Gates

| Gate | Status | Evidence |
| --- | --- | --- |
| Pure-K Purity | **PASS** (zero FFI / foreign code) | [`cloud_watch.k`](cloud_watch.k) |
| End-to-End Tests | **PASS** (**100.00%** `.k` line coverage via `clang --coverage` + `llvm-cov`) | [`tests/e2e.k`](tests/e2e.k) |
| Formal Verification | **PASS x2** (264 bounded observations, TLC 1.7.4 `Prefix` & `Full`, `able-to-fail`, `escape-hatches: 0`) | [`verification/README.md`](verification/README.md) |
| Mutation Testing | **KILLED** (single-site source mutant caught with recorded counterexample) | [`verification/contract.json`](verification/contract.json) |
| Package & SemVer | **PASS** (`k lock`, `k audit`, `k build -O3 --lto --cpu=native`, `k publish --dry-run`, consumer install verified) | [`k.kcl`](k.kcl) · [`CHANGELOG.md`](CHANGELOG.md) |
| Performance | **PASS** (`-O3 --lto --cpu=native`, BCE-optimized pure K) | [`k.kcl`](k.kcl) |


Run all checks locally:

```sh
k task ci
```

Verification domain: 五种事件、两种初始状态、UID 相同或不同、命名空间匹配与否和三种资源版本。核对变化标志、计数、版本与失败保留。另在 TCP 回环测试事件拆分、重放、书签、超时和过期错误。 每行后置条件还检查一组分页恢复，组合五类续页、两种 410、名称是否重复、命名空间和三种集合版本。未穷尽任意长度的分页或并发响应。 保留原 120 项检查，增加同步前后、有无对象、六种事件和六类字段组合共 144 项，两组 TLC 范围扩大到 263 和 264。端到端另测 64 条上限、重复事件、错误书签、两次 410 与空集替换。未穷尽并发、任意嵌套 JSON 或传输时序。

## Versioning & Documentation

This package follows [SemVer 2.0.0](https://semver.org/) and the [K Ecosystem Versioning Policy](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md).

- [CHANGELOG](CHANGELOG.md) · [Architecture & Design](DESIGN.md) · [API Specification](API.md) · [Acceptance Criteria](ACCEPTANCE.md)

## License

Licensed under the [MIT License](LICENSE).
