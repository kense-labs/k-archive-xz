# 高压缩文件接口草案

建议导入名为 `archive_xz`。以下为讨论用伪签名，未承诺 K ABI。

```text
decompress_file(input, options) -> Result
decompress(input, limit, out) -> Result
compress_uncompressed(data, out) -> Result
decompress_named(name, input, options) -> Result
is_xz(input) -> bool
xz_diagnostic(error) -> Diagnostic
```

| 契约 | 含义 |
| --- | --- |
| 输入 | 归档输入与资源预算，首个夹具使用「为高压缩文件构造最小有效归档输入与资源预算，调用 decompress_file。对照组覆盖空文件、嵌套目录与大块数据」 |
| 成功 | 返回数据块与元信息，可按[验收用例](ACCEPTANCE.md)复核 |
| 失败 | 保留错误分类和出错上下文。损坏数据或超过额度时停止 |
| 生命周期 | 调用方持有输入。跨调用保存的数据须显式复制或转移所有权 |
