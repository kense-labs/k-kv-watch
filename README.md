# k-kv-watch

K0637 · 变更订阅 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

对本地 KB01 日志按前缀逐修订订阅。一次交付该修订的全部匹配项及原始字节偏移，保留提交顺序。支持按已有修订恢复，检查游标的边界和历史 CRC32。预算不足、尾部不完整、历史不符或无变化均不推进游标。调用方保持日志与前缀不变并在处理成功后保存游标。不含远程 Watch、自动重连或持久化确认。

## 架构与安装

根门面 [`kv_watch.k`](kv_watch.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import kv_watch;`：

```sh
k add kense-labs/k-kv-watch --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](kv_watch.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：三次双键提交，四种前缀、四个起点、四个容量与四类历史状态。核对空值、删除、批次完整性、错位、指纹错误、尾部截断、跳过无关修订及失败隔离。另测文件重开恢复、范围读取和续读。未穷尽任意日志、CRC 碰撞或并发写入。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
