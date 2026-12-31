# AGENTS.md — ngia-mars

> 面向 AI agent 与开发者：本仓库是什么、如何编译与测试、迁移概要，以及实机关键坑。
> 本文件不含厂商源码细节与运维凭据。

## 1. 仓库概述

- **项目**：nGIA（Greedy Incremental Alignment 基因/蛋白序列聚类，FGCS 2022，
  SIAT-HPCC/gene-sequence-clustering）。上游**无 tag/版本号**，基线 = upstream main
  commit `205e2443c0f23a78b1461bcdbd1ce9ca91146ab4`（2023-06 末次活动）。
- **Mars 版本**：`ngia205e244-hpcc3.10.2.6`（上游无版本号 → 以 commit 短哈希代版本位；
  发布 tag 由维护者定夺，建议 `v205e244-hpcc3.10.2.6` 形式）。
- **目标栈**：Mars HTHPCC（hpcc），GPU 架构 `htcore1000`（Mars GPU 实测）。
- **迁移概要**：CUDA 原生源码**直移**（上游即 CUDA 原生项目，无符号迁移），
  8 项平台适配（见 §5 与 COVERAGE.md ③）：64-lane warp 归约适配、Thrust 移除、
  managed→双缓冲、私有内存 4KB/线程上限适配（line 栈→全局 scratch）、1024 线程 cap
  守护、jobCount=0 grid 守护、缓冲区 padding、MPI_Finalize 补齐。算法与结果
  **与上游逐位一致**（作者样例数据端到端字节对拍）。
- **分支**：`main`（上游 main 基线 + Mars 适配；上游无 tag，无版本分支）。
- **交付形态**：C/CUDA 工具（`makeDB` + `cluster` 可执行；预编译二进制剔除——
  上游仓库自带的 NVIDIA x86 二进制不入本树，由源码构建）。

## 2. 迁移规则与工具（固化在技能，本文件不赘列）

- 本移植**不需要** `mars-hpcc-convert` 符号迁移（上游为 CUDA 原生代码）。
- 编译链：`mars-hpcc-offline-build` 技能的 cu-bridge 口径（nvcc→cucc→htcc）。
- 平台适配原则（warp 64、私有内存上限、intrinsic 语义）：`mars-hpcc-gpu-specs` /
  `mars-hpcc-dev-cpp` 技能；本仓实证见 §5/§6。
- 发布规范：`mars-hpcc-github` 技能。

## 3. 目录结构

- `cuda/makeDB/` — makeDB 工具（纯 host C+++OpenMP；源码零修改）
- `cuda/cluster/` — cluster 工具（func.cu 适配版 + main.cpp 补 MPI_Finalize；
  上游 Makefile 原样保留=NVIDIA 口径，Mars 构建用 mars/scripts/build_mars.sh）
- `data/` — 上游作者样例数据（gene.fasta / gene.packed / result.txt，验证 oracle）
- `oneAPI/` — 上游 oneAPI 版（原样保留；上游声明停止维护，不移植）
- `mars/` — 移植新增（PROMPT.md / DEPS.md / reports/ / tests/ / samples/ / scripts/）
- `mars/README.orig.md` — 上游 README 备份
- `COVERAGE.md` — 覆盖率总表（树根入口，用户强制）

## 4. 构建指南

### 4.1 前置（SDK / 工具链）

- HTHPCC SDK（/opt/hpcc，含 cu-bridge tools 与 OpenMPI ompi/）
- cu-bridge 安装目录提供 `nvcc` 包装器（验证机：`$HOME/fa-cudir/bin/nvcc` →
  `/opt/hpcc/tools/cu-bridge/bin/cucc`）
- g++（OpenMP）；MPI 头 + libmpi.so（SDK ompi/ 自带，SONAME=libmpi.so.40）

### 4.2 环境变量（完整 export 块）

```bash
export HPCC_PATH=/opt/hpcc
export CUDA_HOME=$HOME/fa-cudir          # cu-bridge 安装目录（nvcc 包装器）
export PATH=$CUDA_HOME/bin:$HPCC_PATH/htgpu_llvm/bin:/opt/hpcc/bin:$PATH
export HTCC_TOOLCHAIN_PROGRAM_TIMEOUT=1200
export LD_LIBRARY_PATH=/opt/hpcc/ompi/lib:/opt/hpcc/lib64:/opt/hpcc/lib
```

### 4.3 构建步骤

```bash
bash mars/scripts/build_mars.sh    # 产物 build/makeDB + build/cluster
# 或手工：
g++ -O3 -fopenmp cuda/makeDB/makeDB.cpp -o build/makeDB
nvcc -O3 cuda/cluster/main.cpp cuda/cluster/func.cu \
  -I$HPCC_PATH/ompi/include -L$HPCC_PATH/ompi/lib -lmpi -o build/cluster
```

注意：**无 `-arch=sm_80`**（上游 Makefile 为 NVIDIA 口径）；目标架构由 cu-bridge/htcc
决定。htcc 会提示 `argument unused during compilation: '--offload-arch=native'`——
无害 warning。

### 4.4 运行（MPI）

```bash
export LD_LIBRARY_PATH=/opt/hpcc/ompi/lib:/opt/hpcc/lib64:/opt/hpcc/lib
./build/makeDB -f data/gene.fasta -p gene.packed -t 0
mpirun -n 1 ./build/cluster -p gene.packed -r result.txt -s 0.95 -m 0
# 多卡：mpirun -n K（K≤GPU 数），rank%deviceCount 自动分布；
# 单卡多进程亦可（CUDA_VISIBLE_DEVICES=<id> 门控有效，已实证）
```

### 4.5 资源提示（实机踩坑）

- 共享机器：构建/运行限核（`taskset -c 0-7 nice -n 10`）+ 降 -j。
- GPU 测试前 `ht-smi` 查空闲；外部负载存在时排队（`htkwCreateQueueBlock ioctl ...
  timeout` 无限重试是撞卡症状）；GPU 任务用调度器（如 gpu-run.sh）+ 内层 timeout。
- makeDB 为 CPU/OpenMP 密集（40MB fasta 8 核 0.07s）；cluster 为 GPU 密集。

## 5. 已知问题与规避（实机编译/运行总结）

1. **kernel_dynamic 无法启动**：`hc_platform.cpp:91 [HCR][E] ... private memory ...
   system is set to: 4 KB/Thread, kernel request: 9 KB/thread`——上游
   `uint32_t line[2048]`（8KB）+ 局部变量 ≈ 9KB/线程栈帧 > 系统私有内存上限
   （mars.ko pri_mem_sz=4KB，共享机不可重载模块）。→ 规避：line 改全局 scratch
   （`lineScratch + index*wordsPerThread`；host 按 `remainCount × (longest+31)/32`
   分配一次）。语义逐位等价；local memory 本为全局后端+缓存，带宽窗行区域 L1 常驻。
2. **mpirun 退出码 1 但计算实际完成**：上游缺失 `MPI_Finalize()`——OpenMPI prterun
   判 "exited without calling finalize" 异常终止（MPICH 宽松故上游未暴露）。
   → 规避：main.cpp 补 `MPI_Finalize()`（run4 退出码 0 实证）。
3. **k=18 时 block 线程数超限**：自动调优公式 `thread = maxThreadsPerMultiProcessor/
   block` 在 k=18（block=1）时得 2048 > maxThreadsPerBlock=1024 → launch 必失败。
   → 规避：`thread = min(thread, 1024)` cap 守护（上游 RTX 30 系参数下为 no-op，
   本平台实际生效）。
4. **libmpi 符号链接**：SDK ompi/lib 自带 libmpi.so → libmpi.so.40.40.8（SONAME=
   libmpi.so.40）；若环境缺失符号链接，自建链接目录 + LD_LIBRARY_PATH（tilelang-mars
   同型先例）。
5. **MakeTable 潜在越界读（上游缺陷）**：取 word 时读相邻字 `read[order+entropy+e]`，
   对最后一条序列可越界读至分配区末尾外（NVIDIA 分配粒度下无害，其他平台或 trap）。
   → 规避：bufferH/bufferD/representD 分配 +64 uint32 清零 padding。越界读只影响被
   `i+j<netLength` 守护的写入——结果不变（字节对拍实证）。
6. **jobCount==0 时 grid=0 launch**：上游潜在非法 launch（错误被忽略）。→ 规避：
   `if (jobCount > 0)` 守护（与上游"错误忽略"语义一致）。
7. **撞卡症状**：`htkwCreateQueueBlock ioctl create queue block timeout ... Retrying`
   无限循环 = 目标卡有外部负载。→ 规避：ht-smi 门控 + 排队 + 内层 timeout；
   严禁抢卡。
8. **上游行为特征（非缺陷，保留）**：① 蛋白 5-bit 编码表**大小写不敏感**
   （{'a',0}≡{'A',0}，28 字符表），解码仅输出大写——roundtrip 对大小写有损
   （seqC 实证：大小写不敏感等价 PASS）；② stdout `similarlity` 拼写（上游原样）；
   ③ 序列最长 65535（USHRT_MAX，上游 makeDB 限制）。

## 6. 验证状态（真卡已完成）

验证环境：Mars GPU ×2（htcore1000），HTHPCC SDK 3.10.2.6（KMD 3.100.2），
OpenMPI（libmpi.so.40.40.8），g++ 11.4，cu-bridge（nvcc→cucc→htcc），
单卡 `CUDA_VISIBLE_DEVICES` 门控（deviceCount=1 实证）。

- ✅ **makeDB 字节对拍**：gene.fasta（25000 序列，1251–1587bp）→ packed 与作者
  `data/gene.packed` **cmp 字节一致**（13,703,815B）；耗时 0.07s（8 核 OpenMP）。
- ✅ **cluster -n 1 -m 0 -s 0.95 字节对拍**：结果与作者 `data/result.txt` **cmp 字节
  一致**（8,398,466B；2990 簇；自动调优选 kLength=14）；16.25s（复跑 16.09s）；
  **HCR 零**（日志 grep=0）。
- ✅ **cluster -n 1 -m 1（精确模式）字节对拍**：与作者结果**字节一致**（2990 簇；
  11.10s）——过滤近似（mode 0）与精确 DP（mode 1）结果一致 = 过滤器零误拒实证。
- ✅ **cluster -n 2（MPI 控制面多进程）**：结果与作者**字节一致**（12.6s/进程；
  EXIT=0）——work-split（i%size==rank）/Gather/Bcast/协作写出全路径验证。
- ✅ **protein 路径（-t 1，entropy=5）**：合成样本（5 序列：2 对近缘 + 1 边缘序列，
  含 `*`/`-`/大小写）→ makeDB 0.001s；cluster 3 簇（期望结构 {A,A2},{B,B2},{C}
  全对，代表=seqA/seqB/seqC）；自动调优选 kLength=18（与基因数据 k=14 不同——
  entropy=5 分支独立生效）；mode0==mode1；解码 roundtrip：seqA 精确一致、seqC
  大小写不敏感一致（上游设计，§5.8①）；HCR 零。
- ✅ **平台探针**（mars/tests/probe_platform.cu）：warpSize=64；
  sharedMemPerMultiprocessor=65536；maxThreadsPerMultiProcessor=2048；
  maxThreadsPerBlock=1024；multiProcessorCount=104；cudaMallocManaged+
  cudaMemPrefetch **可用**（host 写/kernel 读 PASS）；`__reduce_add_sync(0xFFFFFFFF)`
  = **32-lane 分组语义**（lane0=528=1+..+32、lane32=1552=33+..+64）——与移植版
  shared-mem 分组归约逐位等价。
- ✅ **性能实测**（作者基线为 RTX 30 系机器，论文 FGCS 2022 136:221-230；本仓无
  上游性能数据可引——诚实记录本平台绝对值，无直接对照）：

  | 项 | 数据 | 备注 |
  |---|---|---|
  | makeDB（25000 序列/40MB） | 0.07s | 8 核 OpenMP，CPU |
  | cluster mode0 -n1 | 16.25s | 2990 簇；含自动调优（11 个 k 值试跑） |
  | cluster mode1 -n1 | 11.10s | 无过滤——本数据规模下反而更快（调优+过滤开销未摊薄） |
  | cluster mode0 -n2 | 12.6s | 单卡 2 进程（GPU 共享） |
  | protein 5 序列 | 0.16s | 冒烟级 |

- **测试覆盖明细**：五类覆盖率清单见 `mars/reports/`（ops/api/cli-coverage.md +
  api-coverage.csv/json + cli-coverage.csv；不支持项含原因见 COVERAGE.md ③）；
  测试代码见 `mars/tests/`（一键复现 `bash mars/tests/run_tests.sh`）；覆盖率总结
  同步至 README「功能」节（算子 15/15、API 15/15、CLI 7/7，均 100%）。

### 审计记录

| 日期 | 场景 | 对象 | 结论 | 命中/误报定性 | 处理 |
|---|---|---|---|---|---|
| 2027-01-01 | 全树红线（audit.sh） | README 规范化轮（中英双版） | PASS（零真命中，误报已定性） | 禁串检查 10 命中 + X 系型号检查 20 命中，全部位于上游作者样例数据 `data/gene.fasta` / `data/result.txt`（NCBI 序列头：菌种名 *Streptococcus/Porphyromonas/Neisseria macacae* 含 "maca" 子串、菌株名 "str. X341" 等、NCBI 登录号 X58302.1）——自然词/科学命名误报，同型先例：Whatchamacallit（maca 子串）、X60/X100/X200（上游文档 CPU 核名）；数据文件为字节对拍验证 oracle，不得改动 | 定性放行留痕；不修改 audit.sh 规则（规则性改动须审批闸） |
| 2027-01-01 | 文本审计（audit.sh --text） | commit `docs: add Chinese README and normalize structure` | PASS | 零命中（无版本号/厂商标识/GPU 型号） | — |

## 7. 已知限制 / 边界

- **领域定位**：niche 生信工具（基因/蛋白序列去冗余聚类）；价值取决于用户需求面。
- **性能基线**：上游论文基线为 RTX 30 系机器；本平台无直接对照数据，实测绝对值
  见 §6（mode1 快于 mode0 为本数据规模特有现象，大数据集下过滤价值会显现）。
- **多节点 MPI 未验证**：控制面载荷全为 host int（Barrier/Bcast/Gather），理论
  跨机可用；本轮无多机环境。单机多进程（-n 2）已验证。
- **一进程一卡多卡分布未实测**：`rank%deviceCount` 逻辑经 -n 1/-n 2 覆盖（单卡
  场景）；多卡各一进程未测（GPU 资源纪律），非技术缺口。
- **序列长度上限 65535**：上游 makeDB USHRT_MAX 限制（未改动）。
- **蛋白编码大小写不敏感**：上游设计（§5.8①）——输入大小写混排时输出统一大写。
- **lineScratch 显存上界**：`remainCount × (longest+31)/32 × 4B`（样例数据 5MB；
  极端 65536bp × 大序列集时按此公式评估，64GB 显存内充裕）。
- **上游预编译二进制未随树发布**（NVIDIA x86 产物；由源码构建替代）。

## 8. 相关技能

- `mars-hpcc-offline-build`（cu-bridge 编译链 / 真卡验证方法论）
- `mars-hpcc-github`（仓库/发布规范）
- `mars-hpcc-gpu-specs`（warp 64 / 私有内存 / 编译口径）
- `mars-hpcc-dev-cpp`（intrinsic/执行空间参考）
- `mars-hpcc-dev-runtime`（hc_runtime API 对照）