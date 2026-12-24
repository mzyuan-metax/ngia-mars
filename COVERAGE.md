# COVERAGE.md — nGIA-mars 移植覆盖率总表

> 用户强制覆盖率文档（树根入口）。明细清单在 `mars/reports/`，机器可读数据在
> `mars/reports/*.csv` / `*.json`，测试代码在 `mars/tests/`（一键复现：
> `bash mars/tests/run_tests.sh`）。验证环境：Mars GPU 真机（HTHPCC SDK 3.10.2.6，
> 见 AGENTS.md §6）。
>
> 上游基线：[SIAT-HPCC/gene-sequence-clustering](https://github.com/SIAT-HPCC/gene-sequence-clustering)
> commit `205e2443c0f23a78b1461bcdbd1ce9ca91146ab4`（main，无 tag）。

## ① 算子覆盖率（算法阶段 vs 上游全集）：15/15 = 100%

### makeDB 阶段（5/5）

| # | 阶段 | 状态 | 验证 |
|---|---|---|---|
| 1 | CLI 解析（parse） | ✅ 源码原样 | 运行验证 |
| 2 | fasta 索引（makeIndex，长度排序/偏移） | ✅ 源码原样 | 25000 序列索引正确（下游字节对拍） |
| 3 | 基因 2-bit 打包（makeData\<2\>，entropy=2） | ✅ 源码原样 | 输出字节对拍 PASS |
| 4 | 蛋白 5-bit 打包（makeData\<5\>，entropy=5） | ✅ 源码原样 | 合成样本运行 PASS（protein 路径） |
| 5 | packed 文件写入（头+索引+数据，OpenMP 并行） | ✅ 源码原样 | 字节对拍 PASS |

### cluster 算法阶段（8/8）

| # | 阶段 | kernel/函数 | 状态 | 验证 |
|---|---|---|---|---|
| 1 | 初始化（MPI+GPU+CLI） | init | ✅（+MPI_Finalize 收尾） | 运行 PASS |
| 2 | packed 读入 + H2D | readData | ✅（+64 字 padding） | 25000 序列读入 PASS |
| 3 | 过滤参数自动调优（kLength 8–18 选型） | host 循环 + filter kernel | ✅ | 样例数据选出 kLength=14 |
| 4 | 短词过滤（k=8–13，shared-mem k-mer 表） | kernel_filter0（12 模板实例：基因/蛋白 × k8–13） | ✅ 64-lane 适配（shared-mem 分组归约替代 `__reduce_add_sync`） | 调优阶段全 k 运行 PASS |
| 5 | seed-hit 过滤（k=14–18，atomicCAS 表） | kernel_filter1（10 模板实例：基因/蛋白 × k14–18） | ✅ 源码原样 | 样例数据 kLength=14 运行 PASS |
| 6 | 位并行 DP 比对（Myers 风格 32×32，k32 核心） | kernel_dynamic（基因/蛋白 2 实例）+ k32 | ✅ line[] 栈→全局 scratch（私有内存 4KB/线程上限适配） | 25000 序列比对 PASS |
| 7 | 聚类结果更新 | kernel_update | ✅ 源码原样 | 2990 簇结果 PASS |
| 8 | 结果汇总+解码+写出（MPI Gather/Bcast） | saveResult | ✅ 源码原样 | 结果字节对拍 PASS |

### 工具面（2/2）

| 工具 | 状态 | 说明 |
|---|---|---|
| makeDB | ✅ | 纯 host C+++OpenMP，g++ 直编 |
| cluster | ✅ | cu-bridge（nvcc→cucc→htcc）+ MPI 控制面 |
| ~~oneAPI 版~~ | ❌ 不移植 | 上游声明停止维护（见 ③） |

## ② API 覆盖率（函数接口 + CLI 参数）：接口 15/15 = 100%，CLI 7/7 = 100%

**人读表**：见 `mars/reports/api-coverage.md` 与 `mars/reports/cli-coverage.md`。

**机器可读**：

- `mars/reports/api-coverage.csv` / `mars/reports/api-coverage.json` — 函数接口逐项
  （名称/类别/支持/验证方式/不支持原因）
- `mars/reports/cli-coverage.csv` — CLI 参数逐项

要点：

- func.h 公共接口 4/4：`init` / `readData` / `clustering` / `saveResult`
- 上游 kernel 集 4/4 全移植（filter0/filter1/dynamic/update），全部模板实例保留
  （24 个过滤实例 + 2 个 dynamic + 1 个 update）；新增 `kernel_compact` 1 个
  （替代 Thrust copy_if×3 处）
- 设备内联 2/2：`MakeTable` / `k32`（源码原样）
- makeDB 内部函数 5/5：`parse` / `makeIndex` / `makeData<2>` / `makeData<5>` / `makeDB`
- CLI：makeDB `-f`/`-p`/`-t`（3/3）+ cluster `-p`/`-r`/`-s`/`-m`（4/4）= 7/7
  （另有 MPI 隐式 rank/size，非 CLI 参数）

## ③ 不支持 / 未采用清单（逐项原因 + 替代路径）

| # | 项 | 类型 | 原因 | 替代路径 |
|---|---|---|---|---|
| 1 | oneAPI 版（oneAPI/ 目录工具） | 不移植 | 上游 README 明示"oneAPI version has stopped maintenance"（Intel oneAPI 实现，与 CUDA 版功能重叠） | `cuda/` 版（makeDB+cluster），功能等价且为上游主力路径 |
| 2 | Thrust（fill/copy_if/distance/device_pointer_cast） | 不采用（依赖移除） | hcThrust 存在代际缺口风险；上游用法极浅（3 处），可完全绕开 | `cudaMemset(0xFF)` 替代 fill(-1)；`kernel_compact`（单线程保序压缩）替代 copy_if+distance |
| 3 | cudaMallocManaged + cudaMemPrefetchAsync | 不采用（平台支持但改用双缓冲） | 平台探针实测 managed+prefetch 可用（PASS）；但双缓冲（host 页锁定 + device 显式 H2D）语义更显式、可移植性更强，MPI_Bcast 载荷本就需 host 缓冲；每轮多 ≤40KB 拷贝，开销可忽略 | representH（cudaMallocHost，MPI/host 写）+ representD（cudaMalloc，kernel 读） |
| 4 | `__reduce_add_sync` intrinsic | 不采用（改等价实现） | 64-lane warp 平台可移植性；平台探针实测该 intrinsic 为 32-lane 分组语义（lane0=528/lane32=1552），shared-mem 分组归约与之逐位等价（整数加法交换结合），不依赖 intrinsic 未文档化行为 | kernel_filter0 内 shared-mem 32 线程分组归约（清槽→atomicAdd→leader 取回） |
| 5 | 栈上 line[2048]（8KB/线程 DP 行状态） | 适配改写 | 系统私有内存上限 4KB/线程（mars.ko pri_mem_sz），上游 9KB/线程栈帧 kernel 无法启动（HCR 错误实证）；共享机不可重载驱动模块 | line 改全局 scratch 缓冲（lineScratch+index*wordsPerThread）；local memory 本为全局后端+缓存，带宽窗行区域 L1 常驻，语义与性能同量级 |
| 6 | 多节点 MPI（跨机 mpirun） | 未验证 | 控制面载荷全为 host int（Barrier/Bcast/Gather），理论上跨机可用；本轮无多机环境/未测 | 单机多进程已验证（-n 2 PASS）；跨机属上游未声明场景，诚实标注未验证 |
| 7 | 一进程一卡多卡（rank%deviceCount，deviceCount>1 进程分布） | 未实测 | GPU 资源纪律（单卡排队验证；另一卡有残留内存策略不动）；非技术缺口——设备选择为 3 行 host 代码，-n 1/-n 2 已覆盖 rank%deviceCount 逻辑 | 单卡 -n 1 / -n 2 已 PASS；多卡部署时按上游 rank%deviceCount 自动分布 |

## 验证数据摘要（真机，详见 AGENTS.md §6）

| 验证项 | 结果 |
|---|---|
| makeDB：gene.fasta → packed | **字节一致**（cmp，13,703,815B；25000 序列 1251–1587bp；0.07s） |
| cluster -n1 -m0 -s0.95：结果 vs 作者 result.txt | **字节一致**（8,398,466B；2990 簇；16.25s；HCR 零） |
| cluster -n1 -m1 -s0.95（精确模式） | **字节一致**（11.10s；过滤近似零误拒实证） |
| cluster -n2（MPI 控制面多进程） | 见 AGENTS.md §6（结果更新） |
| protein 路径（-t 1，entropy=5） | 见 AGENTS.md §6（结果更新） |
| 平台探针（managed/reduce/设备属性） | PASS（warpSize=64；managed 可用；reduce=32-lane 分组语义） |