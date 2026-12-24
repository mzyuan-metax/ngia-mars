# gene-cluster — 基因序列端到端聚类案例（作者样例 + oracle 字节对拍）

## 是什么

用上游作者样例数据（`data/gene.fasta`，25000 条细菌基因序列，1251–1587bp）跑完整
nGIA 管线：makeDB 建库 → cluster 聚类（-s 0.95，mode 0/1）→ 与作者 oracle
（`data/gene.packed` / `data/result.txt`）字节对拍。预期全部 **byte-identical**。

## 怎么跑

```bash
# 仓库根目录执行（需先 bash mars/scripts/build_mars.sh）
bash mars/samples/gene-cluster/run.sh
```

run.sh 做四件事：
1. makeDB 建库 → 与 `data/gene.packed` cmp；
2. cluster -n 1 -m 0 -s 0.95 → 与 `data/result.txt` cmp + 日志 HCR 检查；
3. cluster -n 1 -m 1 -s 0.95（精确模式）→ 与 `data/result.txt` cmp；
4. 打印 sha256 与簇数。

## 预期输出（真机实测记录见 results/）

```
find 25000 sequences
longest:  1587
shortest: 1251
kLength:  14          # 自动调优选出的过滤 k-mer 长度
cluster:  2990        # 簇数（代表序列数）
<16~17 seconds>       # mode 0（含自动调优）；mode 1 约 11s
[cmp PASS] makeDB output == data/gene.packed
[cmp PASS] cluster mode0 result == data/result.txt
[cmp PASS] cluster mode1 result == data/result.txt
[HCR-free]
```

结果文件格式：首两行为非冗余代表序列（`>名称` + 序列内容）；行首两空格的行为
冗余成员（仅名称）。`results/gene_result_head.txt` 为真机输出头部摘录。

## 耗时参考（Mars GPU 单卡，2026-12-24 实测）

| 步骤 | 耗时 |
|---|---|
| makeDB（40MB fasta，8 核 OpenMP） | 0.07s |
| cluster mode 0（2990 簇） | 16.25s |
| cluster mode 1（精确） | 11.10s |