# 变更订阅接口草案

建议导入名为 `kv_watch`。以下为讨论用伪签名，未承诺 K ABI。

```text
next_change(input, options) -> Result
watch_diagnostic(error) -> Diagnostic
```

| 契约 | 含义 |
| --- | --- |
| 输入 | 键与读写操作，首个夹具使用「为变更订阅构造最小有效键与读写操作，调用 next_change。对照组覆盖覆盖写、空值和不存在的键」 |
| 成功 | 返回值和版本信息，可按[验收用例](ACCEPTANCE.md)复核 |
| 失败 | 保留错误分类和出错上下文。失败批次不可部分可见 |
| 生命周期 | 调用方持有输入。跨调用保存的数据须显式复制或转移所有权 |
