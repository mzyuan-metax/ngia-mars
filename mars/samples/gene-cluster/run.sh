#!/usr/bin/env bash
# gene-cluster/run.sh — 基因序列端到端聚类案例（作者样例 + oracle 字节对拍）
# 用法：bash mars/samples/gene-cluster/run.sh   （仓库根目录或任意位置均可）
set -uo pipefail
SAMPLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SAMPLE_DIR/../../.." && pwd)"
HPCC_PATH="${HPCC_PATH:-/opt/hpcc}"
export LD_LIBRARY_PATH="$HPCC_PATH/ompi/lib:$HPCC_PATH/lib64:$HPCC_PATH/lib:${LD_LIBRARY_PATH:-}"
MPIRUN="$HPCC_PATH/ompi/bin/mpirun"; [ -x "$MPIRUN" ] || MPIRUN="$(command -v mpirun)"
OUT="$(mktemp -d /tmp/ngia-gene-sample.XXXXXX)"
trap 'rm -rf "$OUT"' EXIT
RC=0

echo "== [1/4] makeDB（gene.fasta → packed）=="
taskset -c 0-7 nice -n 10 "$REPO_DIR/build/makeDB" -f "$REPO_DIR/data/gene.fasta" \
  -p "$OUT/gene.packed" -t 0 | grep -vE "^\." || true
if cmp -s "$OUT/gene.packed" "$REPO_DIR/data/gene.packed"; then
  echo "[cmp PASS] makeDB output == data/gene.packed"
else
  echo "[cmp FAIL] makeDB output differs"; RC=1
fi

echo "== [2/4] cluster mode 0（-n 1 -s 0.95 -m 0）=="
"$MPIRUN" -n 1 "$REPO_DIR/build/cluster" -p "$OUT/gene.packed" \
  -r "$OUT/result_m0.txt" -s 0.95 -m 0 2>&1 | tr '\r' '\n' | grep -vE "^[0-9]*$" | grep -vE "^\s*$" || true
if cmp -s "$OUT/result_m0.txt" "$REPO_DIR/data/result.txt"; then
  echo "[cmp PASS] cluster mode0 result == data/result.txt"
else
  echo "[cmp FAIL] cluster mode0 result differs"; RC=1
fi

echo "== [3/4] cluster mode 1（精确模式）=="
"$MPIRUN" -n 1 "$REPO_DIR/build/cluster" -p "$OUT/gene.packed" \
  -r "$OUT/result_m1.txt" -s 0.95 -m 1 > "$OUT/m1.log" 2>&1 || { echo "[run FAIL] mode1"; RC=1; }
if cmp -s "$OUT/result_m1.txt" "$REPO_DIR/data/result.txt"; then
  echo "[cmp PASS] cluster mode1 result == data/result.txt"
else
  echo "[cmp FAIL] cluster mode1 result differs"; RC=1
fi
grep -q HCR "$OUT/m1.log" && { echo "[HCR FAIL]"; RC=1; } || echo "[HCR-free]"

echo "== [4/4] sha256 与簇数 =="
sha256sum "$OUT/gene.packed" "$REPO_DIR/data/gene.packed" | awk '{print $1, $2}'
sha256sum "$OUT/result_m0.txt" "$REPO_DIR/data/result.txt" | awk '{print $1, $2}'
grep -c "^>" "$OUT/result_m0.txt" | xargs echo "representatives (clusters):"

[ "$RC" -eq 0 ] && echo "== gene-cluster sample: ALL PASS ==" || echo "== gene-cluster sample: FAIL (rc=$RC) =="
exit "$RC"