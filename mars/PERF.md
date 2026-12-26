# PERF — ngia-mars 性能台账（2026-12-26 优化轮 #29）

> 方法：`mars/benchmarks/mars_perf.sh`（管线墙钟：makeDB host+OpenMP 段 / cluster
> GPU+MPI 控制面段，mode0 与 mode1 分列）；样本 = protein.fasta（功能门禁同源自
> 作者样本口径）。真机：Mars GPU0 pin，mpirun -n 1 单进程控制面。
> 复现：`NGIA_TEST_GPU=<gpu> bash mars/benchmarks/mars_perf.sh`。

## 基线（2026-12-26 实测，protein.fasta 样本）

| 段 | 墙钟 s |
|---|---|
| makeDB（fasta → packed 2-bit/5-bit，host+OpenMP） | **0.0064** |
| cluster mode0（贪心增量聚类，GPU+MPI） | **0.4887** |
| cluster mode1 | **0.4848** |

## 解读与优化结论

1. **GPU 聚类段亚秒级**（~0.49 s @ 样本规模）——k-mer 过滤 + 位并行 DP 对齐 + 簇更新
   的 GPU 重计算段在 Mars 栈健康；mode0/mode1 时延同量级（模式差异不在计算主路径）。
2. makeDB 毫秒级 = host 段非瓶颈；管线瓶颈面在 cluster 的 GPU 对齐段（规模扫描面
   ——序列数/长度扫描的扩展曲线——待后续轮补）。
3. MPI 仅控制面口径在案（计算重阶段全 GPU）——单进程控制面墙钟即 GPU 段墙钟。
4. 功能判据（字节对拍作者 result.txt + HCR 零）以仓内 runner 为准。

## 复现命令

```bash
export HPCC_PATH=/opt/hpcc PATH=/opt/hpcc/htgpu_llvm/bin:$PATH
export LD_LIBRARY_PATH=/opt/hpcc/ompi/lib:/opt/hpcc/lib64:/opt/hpcc/lib:...
CUDA_VISIBLE_DEVICES=<gpu> bash mars/benchmarks/mars_perf.sh
```
