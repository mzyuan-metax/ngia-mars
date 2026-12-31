# ngia-mars

[English](README.md)

## 1. 概述

1. **上游定位**：[SIAT-HPCC/gene-sequence-clustering](https://github.com/SIAT-HPCC/gene-sequence-clustering)
   （nGIA，novel Greedy Incremental Alignment）是精准且快速的基因/蛋白序列聚类
   工具（FGCS 2022）：序列相似度由比对判定，比对前先经 k-mer 过滤器筛除；全部
   计算密集阶段（k-mer 过滤、位并行动态规划比对、簇更新）在 GPU 上运行，MPI
   仅作控制面。
2. **工具链**：两个可执行文件——`makeDB`（fasta → packed 2-bit/5-bit 数据库；
   host CPU + OpenMP）与 `cluster`（贪心增量聚类；GPU + MPI 控制面）。
3. **本仓库**：nGIA 到 Mars HTHPCC 平台的移植（cu-bridge 编译链），交付
   C/CUDA 可执行文件。上游预编译 NVIDIA x86 二进制不随树发布，由源码构建；
   算法与结果与上游逐位一致（作者样例数据端到端字节对拍）。

> 上游源：[SIAT-HPCC/gene-sequence-clustering](https://github.com/SIAT-HPCC/gene-sequence-clustering)
> （MIT 许可证）。

### 版本

| 分支 | 版本 | 特性要点 |
|---|---|---|
| `main` | 上游 main 基线（commit `205e244`，上游无 tag） | makeDB + cluster 全管线落地 Mars HTHPCC；作者样例数据端到端字节一致验证 |

> 上游无 release tag，基线钉定在上游 main 上述 commit。版本线与发布标识
> （含 SDK 版本）见 [AGENTS.md](AGENTS.md) 与 tags；本节只记上游版本，
> README 全文不出现 SDK 版本号。

## 2. 特性

**支持**：

1. `makeDB`：fasta → packed 数据库；基因型（2-bit 熵编码，`-t 0`）与蛋白型
   （5-bit 熵编码，`-t 1`）；OpenMP 并行打包；序列最长 65535 单元（上游限制）。
2. `cluster`：贪心增量聚类，双模式——快速（`-m 0`，k-mer 过滤 + 比对）与
   精确（`-m 1`，仅比对）；过滤器参数自动调优（k-mer 长度 8–18 选择）；
   位并行（Myers 风格，32×32 块）DP 比对。
3. 过滤器：短词过滤（k-mer 长度 8–13，共享内存 k-mer 表）与种子命中过滤
   （k-mer 长度 14–18，atomic-CAS 表），基因/蛋白两型均支持。
4. MPI 控制面：进程数自动 GPU 分配（`rank % deviceCount`）；Barrier /
   Broadcast / Gather 集合通信（载荷全为 host 整数；无需 CUDA-aware MPI）。
5. 单卡/多卡 Mars GPU 多进程运行（已验证：`mpirun -n 1` 与 `-n 2`）。

**不支持 / 已知限制**（逐项原因见 [COVERAGE.md](COVERAGE.md) 与
[mars/reports/](mars/reports/)）：

1. oneAPI 版本——上游目录 `oneAPI/` 原样保留；上游声明已停止维护（请走
   CUDA 路径）。
2. 不链接 Thrust（以内置等价物替代：`cudaMemset` 与紧凑 kernel）；
   `cudaMallocManaged` 经平台探针可用，但移植采用显式 host+device 双缓冲以
   保可移植性。
3. 多节点 MPI 未验证（控制面载荷全为 host 整数、理论可跨机，但未做多机
   测试）。
4. 上游论文性能基线为其他厂商机型，本平台无直接对照——实测数值如实记录于
   [AGENTS.md](AGENTS.md) §6。

## 3. 功能

1. 从基因/蛋白 fasta 文件构建聚类数据库（`makeDB`）。
2. 按相似度阈值贪心增量比对聚类（`cluster -s 0.1–1.0`），输出去冗余结果
   文件（代表序列带内容，冗余成员仅名字）。
3. 跨进程/rank 扩展：每 rank 持有数据库的一个跨步分片；代表序列广播；
   结果收集协作写出。

**测试覆盖**（本项目涉及类别）：

| 覆盖类别 | 覆盖率 | 清单 |
|---|---|---|
| 算法阶段 / 算子 | 15/15（100%） | [ops-coverage.md](mars/reports/ops-coverage.md) |
| 函数 API | 15/15（100%） | [api-coverage.md](mars/reports/api-coverage.md) |
| 命令行参数 | 7/7（100%） | [cli-coverage.md](mars/reports/cli-coverage.md) |

> 机读覆盖数据：[mars/reports/api-coverage.csv](mars/reports/api-coverage.csv)、
> [mars/reports/api-coverage.json](mars/reports/api-coverage.json)、
> [mars/reports/cli-coverage.csv](mars/reports/cli-coverage.csv)。不支持项含
> 原因见各清单与 [COVERAGE.md](COVERAGE.md)。逐项数据与方法见
> [AGENTS.md](AGENTS.md) §6；复现入口：`mars/tests/run_tests.sh`。

## 4. 提示词

将以下提示词交给 AI agent（完整版与约束见
[mars/PROMPT.md](mars/PROMPT.md)）：

```text
Install and verify nGIA on a Mars HTHPCC machine, step by step, reporting each
step and stopping on first failure:
1. Detect environment: Mars GPU driver and HTHPCC SDK in place (ht-smi, /opt/hpcc);
2. Obtain source: clone this repository (ngia-mars);
3. Build: bash mars/scripts/build_mars.sh (produces build/makeDB and build/cluster);
4. Install: none required (self-contained executables; MPI runtime from the SDK);
5. Run Demo and verify: run makeDB + cluster on data/gene.fasta and compare the
   result with data/result.txt (mars/tests/run_tests.sh runs the full check).
```

## 5. 编译

```bash
bash mars/scripts/build_mars.sh   # 产物 build/makeDB 与 build/cluster
```

> 前置：HTHPCC SDK（含 cu-bridge `nvcc` 包装器）与 MPI 开发环境（头文件 +
> `libmpi.so`）；见第 8 节。完整构建环境与实机注意事项：
> [AGENTS.md](AGENTS.md)。

## 6. 验证

```bash
bash mars/tests/run_tests.sh   # makeDB 字节对拍 + cluster 结果对拍（vs 作者数据）
```

1. 测试条件：Mars GPU 真机；作者样例数据（`data/gene.fasta`，25000 序列）。
2. 对拍参照：作者数据——`makeDB` 输出与 `data/gene.packed` 字节一致；
   `cluster`（`-s 0.95`，mode 0 与 mode 1）输出与 `data/result.txt` 字节一致。
3. 逐项测试数据：[AGENTS.md](AGENTS.md) §6；覆盖清单：`mars/reports/`。

## 7. 运行（Demo）

```bash
# 1) 从 fasta 构建数据库
./build/makeDB -f data/gene.fasta -p gene.packed -t 0
# 2) 聚类（单进程单卡）
mpirun -n 1 ./build/cluster -p gene.packed -r result.txt -s 0.95 -m 0
```

1. Demo 案例（作者数据 + 蛋白路径样本，含实跑输出记录）：
   [mars/samples/](mars/samples/)。
2. 算子性能（作者样例数据，Mars GPU 实测）：makeDB 0.07s / cluster mode0
   16.25s / mode1 11.10s / `-n 2` 12.6s（详见
   [AGENTS.md](AGENTS.md) §6；管线墙钟基线：
   [mars/PERF.md](mars/PERF.md)）。

## 8. Requirements

1. **硬件**：Mars GPU（`mpirun -n 1` 单卡即可；多卡支持多进程扩展）。
2. **软件门槛**：HTHPCC SDK ≥ 3.10.2.6（最低版本约束；精确构建版本见
   [AGENTS.md](AGENTS.md) §1）；Mars GPU 驱动在位。
3. **关键依赖**（完整精确版本：[mars/DEPS.md](mars/DEPS.md)；安装：
   `mars/scripts/install_deps.sh`）：

| 依赖 | 版本 | 说明 |
|---|---|---|
| MPI 运行时（OpenMPI，`libmpi.so.40`） | SDK 自带 | 控制面（Barrier/Bcast/Gather） |
| GNU C++（`g++`）+ OpenMP | 系统 | makeDB host 构建 |
| cu-bridge（`nvcc`→`cucc`→`htcc`） | SDK 工具 | cluster 设备端编译 |

## 9. Release 情况

1. 上游无 release tag（基线 = 上游 main commit）；发布由仓库 tag 承载
   （命名见 [AGENTS.md](AGENTS.md)）。
2. 交付形态：C/CUDA 可执行文件（`makeDB` + `cluster`）；预编译产物附件见
   [Releases](../../releases) 页。
3. 许可与引用：见 [LICENSE](LICENSE)（MIT）；如本工具对您的研究有帮助，
   请引用原始工作：

```bibtex
@article{ju2022ngia,
  title   = {nGIA: A novel Greedy Incremental Alignment based algorithm for gene sequence clustering},
  author  = {Ju, Z. and Zhang, H. and Meng, J. and others},
  journal = {Future Generation Computer Systems},
  volume  = {136},
  pages   = {221--230},
  year    = {2022}
}
```

## Disclaimer / 免责声明

本仓库代码基于上游开源项目适配修改，仅供研究测试使用。运行产生的任何系统异常、GPU 硬件损坏、数据丢失等风险，均由使用者自行承担，仓库维护者不承担相关责任。使用即表示同意本声明。联系邮箱：labelnet@foxmail.com。

The code in this repository is adapted from upstream open-source projects for research and testing only. Users shall bear all risks including system exceptions, GPU hardware damage, data loss, etc. The maintainers are not liable for any damages. By using this code, you agree to this disclaimer. Contact: labelnet@foxmail.com.
