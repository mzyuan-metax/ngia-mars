#!/usr/bin/env bash
# pack.sh — nGIA-mars 发布打包（工具二进制 + 文档 + 脚本）
#
# 产物：dist/ngia-mars-<VER>-x86_64.tar.gz
#   VER 默认 = ngia205e244-hpcc<SDK版本>（SDK 版本自 $HPCC_PATH 探测；
#   缺失即 fail-fast——产物名禁不明占位标识）。
# 内容：build/makeDB build/cluster（须先构建）+ LICENSE README.md AGENTS.md
#       COVERAGE.md data/（样例 oracle）+ mars/scripts + mars/tests + mars/reports。
# 注：发布形态（是否附二进制包/如何挂 Release 附件）由维护者按发布规范定夺。
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HPCC_PATH="${HPCC_PATH:-/opt/hpcc}"
DIST_DIR="$REPO_DIR/dist"

# --- SDK 版本探测（fail-fast，禁占位） ---
SDK_VER=""
if [ -f "$HPCC_PATH/version" ]; then
  SDK_VER="$(grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' "$HPCC_PATH/version" | head -1 || true)"
fi
if [ -z "$SDK_VER" ]; then
  # 回退：从 SDK 目录内任何版本文件探测
  SDK_VER="$(cat "$HPCC_PATH"/../version* 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)"
fi
if [ -z "${NGIA_MARS_VER:-}" ]; then
  [ -n "$SDK_VER" ] || { echo "ERROR: cannot detect SDK version; set NGIA_MARS_VER explicitly" >&2; exit 1; }
  NGIA_MARS_VER="ngia205e244-hpcc${SDK_VER}"
fi

[ -x "$REPO_DIR/build/makeDB" ] || { echo "ERROR: build/makeDB missing; run build_mars.sh first" >&2; exit 1; }
[ -x "$REPO_DIR/build/cluster" ] || { echo "ERROR: build/cluster missing; run build_mars.sh first" >&2; exit 1; }

mkdir -p "$DIST_DIR"
PKG="ngia-mars-${NGIA_MARS_VER}-x86_64"
STAGE="$DIST_DIR/$PKG"
rm -rf "$STAGE"
mkdir -p "$STAGE"/{bin,data,mars/scripts,mars/tests,mars/reports}

cp "$REPO_DIR/build/makeDB" "$REPO_DIR/build/cluster" "$STAGE/bin/"
cp "$REPO_DIR/LICENSE" "$REPO_DIR/README.md" "$REPO_DIR/AGENTS.md" "$REPO_DIR/COVERAGE.md" "$STAGE/"
cp -r "$REPO_DIR/data/." "$STAGE/data/"
cp "$REPO_DIR/mars/scripts/build_mars.sh" "$REPO_DIR/mars/scripts/install_deps.sh" "$STAGE/mars/scripts/"
cp "$REPO_DIR"/mars/tests/*.sh "$REPO_DIR"/mars/tests/*.py "$REPO_DIR"/mars/tests/*.cu "$STAGE/mars/tests/" 2>/dev/null || true
cp "$REPO_DIR"/mars/reports/* "$STAGE/mars/reports/"

cat > "$STAGE/README.package.txt" <<EOF
nGIA-mars package: $NGIA_MARS_VER
用法：
  export LD_LIBRARY_PATH=<HPCC_PATH>/ompi/lib:<HPCC_PATH>/lib64:<HPCC_PATH>/lib
  bin/makeDB -f data/gene.fasta -p gene.packed -t 0
  mpirun -n 1 bin/cluster -p gene.packed -r result.txt -s 0.95 -m 0
  cmp result.txt data/result.txt   # 预期字节一致（验证 oracle）
EOF

tar czf "$DIST_DIR/$PKG.tar.gz" -C "$DIST_DIR" "$PKG"
rm -rf "$STAGE"
echo "packed: $DIST_DIR/$PKG.tar.gz"
ls -la "$DIST_DIR/$PKG.tar.gz"