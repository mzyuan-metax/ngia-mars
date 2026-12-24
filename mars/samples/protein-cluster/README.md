# protein-cluster — 蛋白路径聚类案例（-t 1，entropy=5，合成样本）

## 是什么

上游样例仅覆盖基因路径；本案例用**合成蛋白样本**（`protein.fasta`，5 条序列，
由 `mars/tests/make_protein_sample.py` 确定性生成，seed=20261224）覆盖蛋白路径：
5-bit 编码（entropy=5）、28 字符表、`*`/`-` 边缘字符、大小写混排。

样本结构（s=0.95 期望）：
- `seqA_protein_0` / `seqA2_protein_1`：200aa 同模式 + 5 处替换（97.5% 一致 → 同簇）
- `seqB_protein_2` / `seqB2_protein_3`：200aa 不同模式 + 3 处替换（同簇）
- `seqC_edge_4`：60aa，含 `*`/`-`/大小写（与 A/B 远缘 → 独立簇）

**期望：3 簇，代表 = seqA(0) / seqB(2) / seqC(4)**。

## 怎么跑

```bash
# 仓库根目录执行（需先 bash mars/scripts/build_mars.sh）
bash mars/samples/protein-cluster/run.sh
```

run.sh：makeDB -t 1 建库 → cluster -m 0 与 -m 1 → 结构检查（3 代表 + 2 成员、
代表名匹配）→ 解码 roundtrip（seqA 精确；seqC 大小写不敏感——上游 5-bit 编码
大小写不敏感设计，非缺陷）→ mode0 vs mode1 一致性。

## 预期输出（真机实测记录见 results/）

```
find 5 sequences
longest:  200
shortest: 60
kLength:  18          # 蛋白路径自动调优选出（与基因数据 k=14 不同）
cluster:  3
<0.2 seconds>
[structure PASS] 3 representatives, 2 members
[roundtrip PASS] seqA exact; seqC case-insensitive (upstream design)
[mode0 == mode1 PASS]
```

## 注意

- 蛋白编码大小写不敏感（{'a',0}≡{'A',0}）：输入大小写混排时输出统一大写
  （上游设计，AGENTS.md §5.8①）。
- 序列中含表外字符（数字等）会被 makeDB 跳过（netLength < length），解码时
  以 'N'（基因）/对应表字符补齐——上游行为，未改动。