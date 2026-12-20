# k-archive-xz

K0289 · 高压缩文件 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

按 https://tukaani.org/xz/xz-file-format.txt 解码串联 XZ 流，支持 LZMA2、Delta、无校验、CRC32、CRC64 和 SHA-256。逐块核对长度、填充、索引与页脚，限制累计输出和块数。具名入口拒绝路径越界。仅在内存操作，不支持 BCJ 指令过滤器、外部字典与分段输入。

## 架构与安装

根门面 [`archive_xz.k`](archive_xz.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import archive_xz;`：

```sh
k add kense-labs/k-archive-xz --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](archive_xz.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：系统 xz 生成 0–11 字节载荷，交叉三档限额和六类正常与损坏状态，再以压缩样本所有前缀交叉两档输出额度。端到端另测 128 KiB 双块、Delta、流拼接、空文件、块头损坏、非法压缩数据、路径越界及独立重放。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
