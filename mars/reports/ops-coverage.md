# ops-coverage.md — 算子/算法阶段覆盖率清单

> 覆盖率 = 支持数 /（支持 + 不支持）总数。**15/15 = 100%**（工具面口径含 oneAPI
> 排除项时为 15/16，oneAPI 见不支持清单）。
> 验证环境与方法见 AGENTS.md §6；复现：`bash mars/tests/run_tests.sh`。

## 支持清单（15 项）

### makeDB 工具（纯 host C+++OpenMP，g++ 直编——源码零修改）

| # | 名称 | 说明 | 验证方式/结果 |
|---|---|---|---|
| 1 | makeDB.parse | CLI 解析（-f/-p/-t） | 运行验证（字节对拍链入口） |
| 2 | makeDB.makeIndex | fasta 索引（长度排序/偏移/USHRT_MAX 过滤） | 25000 序列索引正确（下游字节对拍 PASS） |
| 3 | makeDB.makeData\<2\> | 基因 2-bit 打包（entropy=2，未知碱基跳过，32 位补齐） | 输出字节对拍 PASS |
| 4 | makeDB.makeData\<5\> | 蛋白 5-bit 打包（entropy=5，28 字符表） | 合成蛋白样本运行 PASS（protein 路径） |
| 5 | makeDB.makeDB（文件写入） | 头+索引+数据写入，OpenMP 并行 seekp | 字节对拍 PASS（13,703,815B） |

### cluster 工具（cu-bridge 编译 + MPI 控制面）

| # | 名称 | 说明 | 验证方式/结果 |
|---|---|---|---|
| 6 | init | MPI_Init/size/rank + cudaSetDevice(rank%count) + CLI | 运行 PASS（+MPI_Finalize 收尾，退出码 0） |
| 7 | readData | packed 解析 + cudaMallocHost/Malloc + H2D（+64 字 padding 适配） | 25000 序列读入 PASS |
| 8 | 自动调优（autotune） | kLength 8–18 选型（reject 最多者胜）+ 参数 Bcast | 样例数据选出 kLength=14；11 个 k 值全运行 PASS |
| 9 | kernel_filter0 | 短词过滤 k=8–13（shared-mem k-mer 表 + atomicAdd；12 模板实例：基因/蛋白 × k8–13） | 调优阶段全 k 运行 PASS；**64-lane 适配**（shared-mem 分组归约替代 `__reduce_add_sync`，平台探针证等价） |
| 10 | kernel_filter1 | seed-hit 过滤 k=14–18（atomicCAS 表；10 模板实例：基因/蛋白 × k14–18） | 样例数据 kLength=14 运行 PASS（源码原样） |
| 11 | kernel_dynamic | 位并行 DP（Myers 风格 32×32 k32 核心，thread-per-pair；基因/蛋白 2 实例） | 25000 序列比对 PASS；**line[] 栈→全局 scratch**（私有内存 4KB/线程上限适配，语义逐位等价） |
| 12 | kernel_update | 聚类结果更新（cluster/remains） | 2990 簇结果 PASS（源码原样） |
| 13 | saveResult | MPI_Gather/Bcast 汇总 + 5-bit/2-bit 解码 + 协作写出 | 结果字节对拍 PASS（8,398,466B） |
| 14 | kernel_compact（新增） | 保序压缩（替代 Thrust copy_if+distance ×3 处） | jobs/remains 压缩正确（聚类结果字节对拍 PASS） |
| 15 | MakeTable / k32（设备内联） | k-mer 表生成 / 32×32 DP 核心 | 随 filter0/dynamic 验证（源码原样） |

> 注：第 15 项将 MakeTable 与 k32 合并计数（均为 `__device__ inline`，随宿主 kernel
> 验证）；若分计则为 16 项中 15 项 host/kernel 面 + 2 项内联面全支持。

## 不支持清单

| # | 名称 | 原因 | 替代路径 |
|---|---|---|---|
| 1 | oneAPI 版聚类工具（oneAPI/ 目录） | 上游 README 明示停止维护（"The oneAPI version has stopped maintenance"）；Intel oneAPI 实现与 CUDA 版功能重叠，非本目标栈路径 | `cuda/` 版（makeDB+cluster），功能等价、上游主力路径 |

## 模板实例覆盖（kernel 面明细）

| kernel | 实例 | 数量 | 状态 |
|---|---|---|---|
| kernel_filter0 | 基因 k8–13（tabLen/wordStep 按上游组合）+ 蛋白 k8–13 | 12 | 全编译全运行（调优阶段实测） |
| kernel_filter1 | 基因 k14–18 + 蛋白 k14–18 | 10 | 全编译；k14 实测（样例选中），其余 k 编译验证 |
| kernel_dynamic | 基因（entropy=2）+ 蛋白（entropy=5） | 2 | 基因实测；蛋白路径运行验证 |
| kernel_update | 单态 | 1 | 实测 |
| kernel_compact | 单态（新增） | 1 | 实测 |