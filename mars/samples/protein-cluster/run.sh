#!/usr/bin/env bash
# protein-cluster/run.sh — 蛋白路径聚类案例（-t 1，entropy=5，合成样本）
# 用法：bash mars/samples/protein-cluster/run.sh
set -uo pipefail
SAMPLE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SAMPLE_DIR/../../.." && pwd)"
HPCC_PATH="${HPCC_PATH:-/opt/hpcc}"
export LD_LIBRARY_PATH="$HPCC_PATH/ompi/lib:$HPCC_PATH/lib64:$HPCC_PATH/lib:${LD_LIBRARY_PATH:-}"
MPIRUN="$HPCC_PATH/ompi/bin/mpirun"; [ -x "$MPIRUN" ] || MPIRUN="$(command -v mpirun)"
OUT="$(mktemp -d /tmp/ngia-protein-sample.XXXXXX)"
trap 'rm -rf "$OUT"' EXIT
RC=0

echo "== [1/4] makeDB -t 1（protein.fasta → packed，entropy=5）=="
taskset -c 0-7 nice -n 10 "$REPO_DIR/build/makeDB" -f "$SAMPLE_DIR/protein.fasta" \
  -p "$OUT/protein.packed" -t 1 | grep -vE "^\." || true

echo "== [2/4] cluster -m 0 / -m 1 =="
"$MPIRUN" -n 1 "$REPO_DIR/build/cluster" -p "$OUT/protein.packed" \
  -r "$OUT/result_m0.txt" -s 0.95 -m 0 2>&1 | tr '\r' '\n' | grep -vE "^[0-9]*$" | grep -vE "^\s*$" || true
"$MPIRUN" -n 1 "$REPO_DIR/build/cluster" -p "$OUT/protein.packed" \
  -r "$OUT/result_m1.txt" -s 0.95 -m 1 > "$OUT/m1.log" 2>&1 || { echo "[run FAIL] mode1"; RC=1; }
grep -q HCR "$OUT/m1.log" && { echo "[HCR FAIL]"; RC=1; } || echo "[HCR-free]"

echo "== [3/4] 结构检查（期望 3 代表 + 2 成员，代表=seqA/seqB/seqC）=="
NREP=$(grep -c "^>" "$OUT/result_m0.txt" || true)
NMEM=$(grep -c "^  >" "$OUT/result_m0.txt" || true)
REPS=$(grep "^>" "$OUT/result_m0.txt" | tr -d '> ' | tr '\n' ',' || true)
echo "representatives=$NREP members=$NMEM names=$REPS"
if [ "$NREP" = "3" ] && [ "$NMEM" = "2" ] && [ "$REPS" = "seqA_protein_0,seqB_protein_2,seqC_edge_4," ]; then
  echo "[structure PASS] 3 representatives, 2 members, names match"
else
  echo "[structure FAIL] expected 3/2 with seqA_protein_0,seqB_protein_2,seqC_edge_4"; RC=1
fi

echo "== [4/4] roundtrip + mode 一致性 =="
awk '/^>seqA_protein_0/{getline; print; exit}' "$SAMPLE_DIR/protein.fasta" > "$OUT/origA.txt"
awk '/^>seqA_protein_0/{getline; print; exit}' "$OUT/result_m0.txt" > "$OUT/resA.txt"
awk '/^>seqC_edge_4/{getline; print; exit}' "$SAMPLE_DIR/protein.fasta" | tr 'a-z' 'A-Z' > "$OUT/origC.txt"
awk '/^>seqC_edge_4/{getline; print; exit}' "$OUT/result_m0.txt" > "$OUT/resC.txt"
if cmp -s "$OUT/origA.txt" "$OUT/resA.txt"; then
  echo "[roundtrip PASS] seqA exact"
else
  echo "[roundtrip FAIL] seqA"; RC=1
fi
if cmp -s "$OUT/origC.txt" "$OUT/resC.txt"; then
  echo "[roundtrip PASS] seqC case-insensitive (upstream 5-bit design is case-insensitive)"
else
  echo "[roundtrip FAIL] seqC"; RC=1
fi
if cmp -s "$OUT/result_m0.txt" "$OUT/result_m1.txt"; then
  echo "[mode0 == mode1 PASS]"
else
  echo "[mode0 == mode1 FAIL]"; RC=1
fi

[ "$RC" -eq 0 ] && echo "== protein-cluster sample: ALL PASS ==" || echo "== protein-cluster sample: FAIL (rc=$RC) =="
exit "$RC"