#!/usr/bin/env bash
# build_mars.sh — nGIA 工具构建（Mars HTHPCC 平台）
#
# 产物：
#   build/makeDB  —— fasta → packed 数据库（纯 host C+++OpenMP，g++ 直编）
#   build/cluster —— 贪心增量聚类（cu-bridge 编译链 nvcc→cucc→htcc + MPI 控制面）
#
# 环境（可覆盖）：
#   HPCC_PATH   HTHPCC SDK 根（默认 /opt/hpcc）
#   CUDA_HOME   cu-bridge 安装目录，提供 nvcc 包装器（默认 $HOME/fa-cudir）
#   MPI_INC     MPI 头文件目录（默认 $HPCC_PATH/ompi/include）
#   MPI_LIB_DIR MPI 库目录（默认 $HPCC_PATH/ompi/lib，含 libmpi.so/libmpi.so.40）
#   BUILD_DIR   产物目录（默认 <repo>/build）
#   JOBS        并行度（默认 4；共享机器建议配合 taskset/nice 使用）
#
# 说明：上游 Makefile（-arch=sm_80 + /usr/local 路径）为 NVIDIA 口径，原样保留；
# 本脚本为 Mars 构建口径（无 -arch——目标架构由 cu-bridge/htcc 决定）。
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export HPCC_PATH="${HPCC_PATH:-/opt/hpcc}"
export CUDA_HOME="${CUDA_HOME:-$HOME/fa-cudir}"
export PATH="$CUDA_HOME/bin:$HPCC_PATH/htgpu_llvm/bin:$HPCC_PATH/bin:$PATH"
export HTCC_TOOLCHAIN_PROGRAM_TIMEOUT="${HTCC_TOOLCHAIN_PROGRAM_TIMEOUT:-1200}"
MPI_INC="${MPI_INC:-$HPCC_PATH/ompi/include}"
MPI_LIB_DIR="${MPI_LIB_DIR:-$HPCC_PATH/ompi/lib}"
BUILD_DIR="${BUILD_DIR:-$REPO_DIR/build}"
JOBS="${JOBS:-4}"

command -v nvcc >/dev/null 2>&1 || { echo "ERROR: nvcc (cu-bridge) not in PATH; set CUDA_HOME" >&2; exit 1; }
[ -f "$MPI_INC/mpi.h" ] || { echo "ERROR: mpi.h not found under $MPI_INC; set MPI_INC" >&2; exit 1; }
[ -e "$MPI_LIB_DIR/libmpi.so" ] || { echo "ERROR: libmpi.so not found under $MPI_LIB_DIR; set MPI_LIB_DIR" >&2; exit 1; }

mkdir -p "$BUILD_DIR"

echo "== [1/2] makeDB (host C++ + OpenMP) =="
taskset -c "0-$((JOBS-1))" nice -n 10 \
  g++ -O3 -fopenmp "$REPO_DIR/cuda/makeDB/makeDB.cpp" -o "$BUILD_DIR/makeDB"

echo "== [2/2] cluster (cu-bridge + MPI control plane) =="
taskset -c "0-$((JOBS-1))" nice -n 10 \
  nvcc -O3 "$REPO_DIR/cuda/cluster/main.cpp" "$REPO_DIR/cuda/cluster/func.cu" \
    -I"$MPI_INC" -L"$MPI_LIB_DIR" -lmpi -o "$BUILD_DIR/cluster"

echo "== build ok =="
ls -la "$BUILD_DIR/makeDB" "$BUILD_DIR/cluster"