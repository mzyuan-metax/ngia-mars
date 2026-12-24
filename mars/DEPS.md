# DEPS.md — nGIA-mars 依赖清单（C++/混合项目）

> 单一事实源（§6A.6）。上游原有构建文件（cuda/*/Makefile）保留原位（NVIDIA 口径）；
> 本文件为 Mars HTHPCC 构建的依赖与版本。安装检查脚本：`mars/scripts/install_deps.sh`。

## 构建依赖

| 依赖 | 版本（验证机实测） | 用途 | 来源 |
|---|---|---|---|
| HTHPCC SDK | 3.10.2.6（构建/验证版本；最低约束见 README §8） | htcc 工具链 + cu-bridge（nvcc→cucc→htcc）+ OpenMPI | /opt/hpcc |
| GNU C++（g++） | 11.4（Ubuntu 22.04） | makeDB 编译（-O3 -fopenmp）+ cluster host 侧 | 系统 |
| OpenMP | g++ 内建（libgomp） | makeDB 并行打包 | 系统 |
| MPI（OpenMPI） | 40.40.8（libmpi.so.40，SONAME=libmpi.so.40） | cluster 控制面（Barrier/Bcast/Gather） | SDK ompi/（头 ompi/include，库 ompi/lib） |
| cu-bridge | SDK tools（$HPCC_PATH/tools/cu-bridge；验证机包装目录 $HOME/fa-cudir） | .cu 编译链 | SDK |

## 运行依赖

| 依赖 | 版本 | 用途 |
|---|---|---|
| Mars GPU 驱动 | 3.100.2（与 SDK 3.10.2.6 配套） | cluster GPU 执行 |
| libmpi.so.40 运行时 | 40.40.8 | cluster MPI 控制面（LD_LIBRARY_PATH 含 ompi/lib） |
| CUDA 兼容运行时库 | SDK 自带（libhccompiler.so 等，/opt/hpcc/lib） | cluster 设备内存/launch |

## 不采用的上游依赖（替代实现，见 COVERAGE.md ③）

| 上游依赖 | 替代 | 原因 |
|---|---|---|
| Thrust（fill/copy_if/distance） | cudaMemset + kernel_compact | hcThrust 代际缺口风险；用法浅可完全绕开 |
| cudaMallocManaged/cudaMemPrefetchAsync | cudaMallocHost + cudaMalloc 双缓冲 | 平台支持（探针 PASS）但双缓冲语义更显式、可移植 |
| __reduce_add_sync | shared-mem 32 线程分组归约 | 64-lane 可移植性；平台实测语义等价 |

## 无 Python 依赖

本项目为纯 C/CUDA 工具——无 requirements.txt；验证辅助脚本（make_protein_sample.py）
仅用 Python3 标准库（random），无第三方包。