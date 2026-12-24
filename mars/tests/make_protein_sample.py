#!/usr/bin/env python3
"""make_protein_sample.py — 生成蛋白路径（entropy=5）测试样本。

nGIA 上游样例仅覆盖基因路径（-t 0）；本脚本生成确定性蛋白样本
覆盖 -t 1 路径（5-bit 编码、28 字符表、未知氨基酸跳过、补齐解码）。

样本结构（s=0.95 期望聚类）：
  seqA / seqA2 : 200aa 同模式 + 5 处替换（97.5% 一致 → 同簇）
  seqB / seqB2 : 200aa 不同模式 + 3 处替换（同簇）
  seqC         : 60aa，含 * - x 与大小写混合（边缘字符；与 A/B 远缘 → 独立簇）
  期望：3 簇，代表序列 = seqA(0) / seqB(2) / seqC(4)

用法：python3 make_protein_sample.py > protein.fasta
"""
import random

random.seed(20261224)  # 确定性
AA = "ACDEFGHIKLMNPQRSTUWXYZ"  # nGIA 蛋白表内字符（5-bit 编码 0-25）

def rnd_seq(n):
    return "".join(random.choice(AA) for _ in range(n))

def mutate(seq, n):
    """在 seq 中做 n 处确定性替换（返回新序列）"""
    s = list(seq)
    pos = random.sample(range(len(s)), n)
    for p in pos:
        c = random.choice([c for c in AA if c != s[p]])
        s[p] = c
    return "".join(s)

seqA = rnd_seq(200)
seqA2 = mutate(seqA, 5)
seqB = rnd_seq(200)
seqB2 = mutate(seqB, 3)
# seqC：含 * - 与大小写混合；全部为 nGIA 表内字符
seqC = ("*" + seqA[:10].lower() + "-" + seqB[:10].upper() + "*"
        + rnd_seq(37).lower())
assert len(seqC) == 60, len(seqC)

reads = [("seqA_protein_0", seqA), ("seqA2_protein_1", seqA2),
         ("seqB_protein_2", seqB), ("seqB2_protein_3", seqB2),
         ("seqC_edge_4", seqC)]
for name, seq in reads:
    print(f">{name}")
    print(seq)