# k-archive-xz

K0289 · 高压缩文件 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

按 https://tukaani.org/xz/xz-file-format.txt 解码串联 XZ 流，支持 LZMA2、Delta、无校验、CRC32、CRC64 和 SHA-256。逐块核对长度、填充、索引与页脚，限制累计输出和块数。具名入口拒绝路径越界。仅在内存操作，不支持 BCJ 指令过滤器、外部字典与分段输入。

## 使用与验证

在消费项目运行 `k add kense-labs/k-archive-xz` 和 `k lock`，然后在源码中使用 `import archive_xz;`。

[实现](archive_xz.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

系统 xz 生成 0–11 字节载荷，交叉三档限额和六类正常与损坏状态，再以压缩样本所有前缀交叉两档输出额度。端到端另测 128 KiB 双块、Delta、流拼接、空文件、块头损坏、非法压缩数据、路径越界及独立重放。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
