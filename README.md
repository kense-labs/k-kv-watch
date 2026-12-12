# k-kv-watch

K0637 · 变更订阅 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

对本地 KB01 日志按前缀逐修订订阅。一次交付该修订的全部匹配项及原始字节偏移，保留提交顺序。支持按已有修订恢复，检查游标的边界和历史 CRC32。预算不足、尾部不完整、历史不符或无变化均不推进游标。调用方保持日志与前缀不变并在处理成功后保存游标。不含远程 Watch、自动重连或持久化确认。

## 使用与验证

在消费项目运行 `k add kense-labs/k-kv-watch` 和 `k lock`，然后在源码中使用 `import kv_watch;`。

[实现](kv_watch.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

三次双键提交，四种前缀、四个起点、四个容量与四类历史状态。核对空值、删除、批次完整性、错位、指纹错误、尾部截断、跳过无关修订及失败隔离。另测文件重开恢复、范围读取和续读。未穷尽任意日志、CRC 碰撞或并发写入。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
