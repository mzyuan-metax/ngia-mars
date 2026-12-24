#!/usr/bin/env bash
# install_deps.sh — nGIA-mars 依赖检查/安装（离线感知）
#
# 本项目为纯 C/CUDA 工具，无 Python 依赖；本脚本只做环境在位检查：
#   - HTHPCC SDK（/opt/hpcc 或 $HPCC_PATH）：htcc/cu-bridge/htgpu_llvm
#   - MPI 开发环境（mpi.h + libmpi.so）
#   - g++（OpenMP）
# 真卡机（air-gapped）上 SDK 与 MPI 均随 SDK 提供——无需联网安装；
# 若 MPI 缺失且存在本地 wheelhouse/ deb 缓存，脚本提示离线路径（不自动联网）。
set -euo pipefail

HPCC_PATH="${HPCC_PATH:-/opt/hpcc}"
MPI_INC="${MPI_INC:-$HPCC_PATH/ompi/include}"
MPI_LIB_DIR="${MPI_LIB_DIR:-$HPCC_PATH/ompi/lib}"
FAIL=0

check() { # check <描述> <命令...>
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "[OK]   $desc"; else echo "[MISS] $desc"; FAIL=1; fi
}

echo "== nGIA-mars 依赖检查 =="
check "HTHPCC SDK 目录 ($HPCC_PATH)" test -d "$HPCC_PATH"
check "htcc 编译器" test -x "$HPCC_PATH/htgpu_llvm/bin/htcc"
check "cu-bridge (cucc)" test -x "$HPCC_PATH/tools/cu-bridge/bin/cucc"
check "MPI 头文件 ($MPI_INC/mpi.h)" test -f "$MPI_INC/mpi.h"
check "MPI 库 ($MPI_LIB_DIR/libmpi.so)" test -e "$MPI_LIB_DIR/libmpi.so"
check "g++ (OpenMP)" bash -c 'command -v g++ && echo | g++ -fopenmp -x c++ - -o /dev/null'

if [ "$FAIL" -ne 0 ]; then
  cat >&2 <<'EOF'

[MISS] 项处理：
  - SDK/cu-bridge/MPI 缺失 → 安装 HTHPCC SDK（含 ompi 与 tools/cu-bridge）后重试；
  - 环境变量覆盖：HPCC_PATH / MPI_INC / MPI_LIB_DIR / CUDA_HOME（cu-bridge 包装目录）；
  - 离线机器：所有依赖随 SDK 提供，无联网安装步骤。
EOF
  exit 1
fi
echo "== 全部依赖在位 =="