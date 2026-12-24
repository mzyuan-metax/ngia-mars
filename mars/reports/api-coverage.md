# api-coverage.md — 函数接口覆盖率清单

> 覆盖率 = 支持数 /（支持 + 不支持）总数。**15/15 = 100%**。
> 机器可读版：`api-coverage.csv` / `api-coverage.json`（同目录）。
> nGIA 为 CLI 工具（无对外库 API）；本清单覆盖「公共函数接口 + kernel 接口 +
> 设备内联接口」全集（func.h 声明 + func.cu 定义 + makeDB.cpp 函数）。

## 支持清单（15 项）

### cluster 公共接口（func.h 声明，4/4）

| # | 接口 | 签名 | 状态 | 验证 |
|---|---|---|---|---|
| 1 | `init` | `void init(int argc, char **argv, Option &option)` | ✅（源码原样 + main.cpp 补 MPI_Finalize） | 运行 PASS |
| 2 | `readData` | `void readData(const Option &option, Data &data)` | ✅（+64 字 padding 适配） | 25000 序列 PASS |
| 3 | `clustering` | `void clustering(const Option &option, Data &data)` | ✅（Thrust 绕开 + lineScratch + representD 适配） | 2990 簇字节对拍 PASS |
| 4 | `saveResult` | `void saveResult(Option &option, Data &data)` | ✅（源码原样） | 结果字节对拍 PASS |

### cluster kernel 接口（4/4 上游 kernel 全移植，全模板实例保留）

| # | kernel | 实例数 | 状态 | 验证 |
|---|---|---|---|---|
| 5 | `kernel_filter0<entropy,kLength,tabLen,wordStep>` | 12（基因/蛋白 × k8–13） | ✅ 64-lane 适配 | 调优阶段实测 |
| 6 | `kernel_filter1<entropy,kLength,wordStep>` | 10（基因/蛋白 × k14–18） | ✅ 源码原样 | k14 实测 |
| 7 | `kernel_dynamic<entropy>` | 2（基因/蛋白） | ✅ lineScratch 适配 | 基因实测+蛋白运行 |
| 8 | `kernel_update` | 1 | ✅ 源码原样 | 实测 |

### 设备内联接口（2/2）+ 新增

| # | 接口 | 状态 | 验证 |
|---|---|---|---|
| 9 | `MakeTable<entropy,kLength,tabLen,wordStep>`（device inline） | ✅ 源码原样 | 随 filter0 实测 |
| 10 | `k32<entropy>`（device inline） | ✅ 源码原样 | 随 dynamic 实测 |
| 11 | `kernel_compact`（**新增**，替代 Thrust copy_if+distance ×3） | ✅ | 实测（聚类字节对拍） |

### makeDB 函数接口（5/5，源码零修改）

| # | 接口 | 状态 | 验证 |
|---|---|---|---|
| 12 | `parse` | ✅ 原样 | 运行 PASS |
| 13 | `makeIndex` | ✅ 原样 | 运行 PASS |
| 14 | `makeData<2>` / `makeData<5>`（模板双实例） | ✅ 原样 | 基因字节对拍 + 蛋白运行 |
| 15 | `makeDB`（文件生成） | ✅ 原样 | 字节对拍 PASS |

> 计数口径：func.h 公共接口 4 + 上游 kernel 4 + 设备内联 2 + 新增 compact 1 +
> makeDB 函数 4（parse/makeIndex/makeData 双实例计 1/makeDB）= 15。
> MPI 接口（Init/Comm_size/Comm_rank/Barrier/Bcast/Gather/Finalize）为 MPI 标准库
> 调用，非本项目 API 面；Finalize 为移植补充（见 AGENTS.md §5）。

## 不支持清单

| # | 名称 | 原因 | 替代路径 |
|---|---|---|---|
| — | （无——函数接口面 100% 支持） | — | — |

> Thrust 接口（fill/copy_if/distance/device_pointer_cast）与 cudaMallocManaged/
> Prefetch、`__reduce_add_sync` 属「上游依赖不采用」而非「接口不支持」——
> 功能全部以等价实现覆盖（见 COVERAGE.md ③ 与 AGENTS.md §5）。