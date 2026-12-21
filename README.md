# k-kv-watch

English | [简体中文](README.zh-CN.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE) [![K >= 0.8.5](https://img.shields.io/badge/K-%3E%3D0.8.5-0f766e.svg)](https://github.com/kense-labs/klang) [![Version](https://img.shields.io/badge/version-v0.2.2-1d4ed8.svg)](CHANGELOG.md) [![E2E Coverage](https://img.shields.io/badge/E2E%20Coverage-100.00%25-16a34a.svg)](tests/e2e.k) [![TLC Verified](https://img.shields.io/badge/TLC%201.7.4-PASS%20x2-16a34a.svg)](verification/README.md)

**K0637** · Pure-K **变更订阅** library (`数据与存储 / 键值存储`) for the [Kense K Language Ecosystem](https://github.com/kense-labs/kense/tree/main/ecosystem).

## Overview

对本地 KB01 日志按前缀逐修订订阅。一次交付该修订的全部匹配项及原始字节偏移，保留提交顺序。支持按已有修订恢复，检查游标的边界和历史 CRC32。预算不足、尾部不完整、历史不符或无变化均不推进游标。调用方保持日志与前缀不变并在处理成功后保存游标。不含远程 Watch、自动重连或持久化确认。

## Architecture

- **Public Facade**: [`kv_watch.k`](kv_watch.k) (`namespace kv_watch;`) exposes stable domain types, diagnostics, and primary APIs.
- **Isolated Internals**: [`internal/`](internal/) (`watch_crc.k, watch_log.k`) encapsulates core algorithms and invariants in package-scoped namespaces for collision-free multi-package imports.
- **Zero Native/FFI Dependencies**: 100% pure K (`>=0.8.5`), offline-lockable via `k.kcl` + `k.lock`.

## Installation & Usage

Install via the K package manager (`k >= 0.8.5`) with SemVer range resolution:

```sh
k add kense-labs/k-kv-watch --version "^0.2.2"
k lock
k audit
```

Import the root module in your K source file:

```k
import kv_watch;
```

See [`tests/e2e.k`](tests/e2e.k) for complete runnable end-to-end examples covering normal flows, error diagnostics, and isolated replay.

## Verification & Quality Gates

| Gate | Status | Evidence |
| --- | --- | --- |
| Pure-K Purity | **PASS** (zero FFI / foreign code) | [`kv_watch.k`](kv_watch.k) |
| End-to-End Tests | **PASS** (**100.00%** `.k` line coverage via `clang --coverage` + `llvm-cov`) | [`tests/e2e.k`](tests/e2e.k) |
| Formal Verification | **PASS x2** (256 bounded observations, TLC 1.7.4 `Prefix` & `Full`, `able-to-fail`, `escape-hatches: 0`) | [`verification/README.md`](verification/README.md) |
| Mutation Testing | **KILLED** (single-site source mutant caught with recorded counterexample) | [`verification/contract.json`](verification/contract.json) |
| Package & SemVer | **PASS** (`k lock`, `k audit`, `k build -O3 --lto --cpu=native`, `k publish --dry-run`, consumer install verified) | [`k.kcl`](k.kcl) · [`CHANGELOG.md`](CHANGELOG.md) |
| Performance | **PASS** (`-O3 --lto --cpu=native`, BCE-optimized pure K) | [`k.kcl`](k.kcl) |


Run all checks locally:

```sh
k task ci
```

Verification domain: 三次双键提交，四种前缀、四个起点、四个容量与四类历史状态。核对空值、删除、批次完整性、错位、指纹错误、尾部截断、跳过无关修订及失败隔离。另测文件重开恢复、范围读取和续读。未穷尽任意日志、CRC 碰撞或并发写入。

## Versioning & Documentation

This package follows [SemVer 2.0.0](https://semver.org/) and the [K Ecosystem Versioning Policy](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md).

- [CHANGELOG](CHANGELOG.md) · [Architecture & Design](DESIGN.md) · [API Specification](API.md) · [Acceptance Criteria](ACCEPTANCE.md)

## License

Licensed under the [MIT License](LICENSE).
