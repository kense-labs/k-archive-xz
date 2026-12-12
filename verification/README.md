# 有限域契约验证

- 实现提交 `58baf338ed5357c92f4f9a761df9729031b664d4`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为按 https://tukaani.org/xz/xz-file-format.txt 解码串联 XZ 流，支持 LZMA2、Delta、无校验、CRC32、CRC64 和 SHA-256。逐块核对长度、填充、索引与页脚，限制累计输出和块数。具名入口拒绝路径越界。仅在内存操作，不支持 BCJ 指令过滤器、外部字典与分段输入。
- [独立判据及枚举](model.k) 生成 370 个观察值，期望为真的有 25 个，为假的有 345 个。
- 输入边界为系统 xz 生成 0–11 字节载荷，交叉三档限额和六类正常与损坏状态，再以压缩样本所有前缀交叉两档输出额度。端到端另测 128 KiB 双块、Delta、流拼接、空文件、块头损坏、非法压缩数据、路径越界及独立重放。
- 契约文件 SHA-256 为 `87eb4ed0323db64f7f36dbb714139b1c6bcddc6dffac6f0e6187fa62784bd334`。

## 结果

```text
states: 739 generated, 370 distinct, 0 left on queue, depth 2
actions (times enabled): Done=369 Evaluate=369
VERDICT: PASS
states: 741 generated, 371 distinct, 0 left on queue, depth 2
actions (times enabled): Done=370 Evaluate=370
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `pending.len >= max_blocks` 改为 `pending.len + 1 >= max_blocks` 后，第 369 号观察值出现反例。预期 1，实际 0，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
