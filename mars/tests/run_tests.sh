#!/usr/bin/env bash
# run_tests.sh — nGIA-mars 一键验证（Mars HTHPCC 真机）
#
# 覆盖（与 COVERAGE.md / mars/reports/ 对应）：
#   T1 makeDB 字节对拍     ：gene.fasta → packed vs 作者 data/gene.packed
#   T2 cluster mode0 对拍  ：-n 1 -m 0 -s 0.95 vs 作者 data/result.txt + HCR 零
#   T3 cluster mode1 对拍  ：-n 1 -m 1 -s 0.95 vs 作者 data/result.txt
#   T4 protein 路径        ：-t 1（entropy=5）合成样本 → 3 簇结构 + roundtrip
#   T5（可选，RUN_N2=1）   ：-n 2 多进程 MPI 控制面 vs 作者 data/result.txt
#
# 用法：
#   bash mars/tests/run_tests.sh            # T1–T4
#   RUN_N2=1 bash mars/tests/run_tests.sh   # 含 T5
# 环境：
#   HPCC_PATH（默认 /opt/hpcc）、BUILD_DIR（默认 <repo>/build）、
#   TEST_WORKDIR（默认 <repo>/build/test-out）
# 共享机器：GPU 段建议由调度器包裹（ht-smi 门控 + timeout）；本脚本不抢卡。
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
HPCC_PATH="${HPCC_PATH:-/opt/hpcc}"
BUILD_DIR="${BUILD_DIR:-$REPO_DIR/build}"
WORK="${TEST_WORKDIR:-$BUILD_DIR/test-out}"
MPIRUN="$HPCC_PATH/ompi/bin/mpirun"
[ -x "$MPIRUN" ] || MPIRUN="$(command -v mpirun || true)"
export LD_LIBRARY_PATH="$HPCC_PATH/ompi/lib:$HPCC_PATH/lib64:$HPCC_PATH/lib:${LD_LIBRARY_PATH:-}"

MAKEDB="$BUILD_DIR/makeDB"
CLUSTER="$BUILD_DIR/cluster"
PASS=0; FAIL=0; SKIP=0
ok()   { echo "[PASS] $1"; PASS=$((PASS+1)); }
bad()  { echo "[FAIL] $1"; FAIL=$((FAIL+1)); }
skip() { echo "[SKIP] $1"; SKIP=$((SKIP+1)); }

[ -x "$MAKEDB" ] && [ -x "$CLUSTER" ] || { echo "ERROR: build artifacts missing; run mars/scripts/build_mars.sh"; exit 2; }
[ -x "$MPIRUN" ] || { echo "ERROR: mpirun not found"; exit 2; }
mkdir -p "$WORK"

echo "== nGIA-mars 验证（工作目录 $WORK）=="

# ---------- T1 makeDB 字节对拍 ----------
echo "-- T1 makeDB 字节对拍 --"
if taskset -c 0-7 nice -n 10 "$MAKEDB" -f "$REPO_DIR/data/gene.fasta" \
     -p "$WORK/gene_ours.packed" -t 0 > "$WORK/t1.log" 2>&1 \
   && cmp -s "$WORK/gene_ours.packed" "$REPO_DIR/data/gene.packed"; then
  ok "T1 makeDB output byte-identical to author gene.packed"
else
  bad "T1 makeDB output differs from author gene.packed"
fi

# ---------- T2 cluster mode0 ----------
echo "-- T2 cluster -n1 -m0 -s0.95 --"
if "$MPIRUN" -n 1 "$CLUSTER" -p "$WORK/gene_ours.packed" \
     -r "$WORK/result_m0.txt" -s 0.95 -m 0 > "$WORK/t2.log" 2>&1; then
  if cmp -s "$WORK/result_m0.txt" "$REPO_DIR/data/result.txt"; then
    ok "T2 cluster mode0 result byte-identical to author result.txt"
  else
    bad "T2 cluster mode0 result differs from author result.txt"
  fi
  if grep -q "HCR" "$WORK/t2.log"; then
    bad "T2 HCR errors in log ($(grep -c HCR "$WORK/t2.log") lines)"
  else
    ok "T2 log HCR-free"
  fi
else
  bad "T2 cluster mode0 run failed (see $WORK/t2.log)"
fi

# ---------- T3 cluster mode1 ----------
echo "-- T3 cluster -n1 -m1 -s0.95 --"
if "$MPIRUN" -n 1 "$CLUSTER" -p "$WORK/gene_ours.packed" \
     -r "$WORK/result_m1.txt" -s 0.95 -m 1 > "$WORK/t3.log" 2>&1; then
  if cmp -s "$WORK/result_m1.txt" "$REPO_DIR/data/result.txt"; then
    ok "T3 cluster mode1 result byte-identical to author result.txt"
  else
    bad "T3 cluster mode1 result differs from author result.txt"
  fi
else
  bad "T3 cluster mode1 run failed (see $WORK/t3.log)"
fi

# ---------- T4 protein 路径 ----------
echo "-- T4 protein path (-t 1, entropy=5) --"
PYGEN="$REPO_DIR/mars/tests/make_protein_sample.py"
if [ -f "$PYGEN" ]; then
  python3 "$PYGEN" > "$WORK/protein.fasta" 2>"$WORK/t4gen.log" \
    && taskset -c 0-7 nice -n 10 "$MAKEDB" -f "$WORK/protein.fasta" \
         -p "$WORK/protein.packed" -t 1 > "$WORK/t4makedb.log" 2>&1 \
    && "$MPIRUN" -n 1 "$CLUSTER" -p "$WORK/protein.packed" \
         -r "$WORK/protein_result.txt" -s 0.95 -m 0 > "$WORK/t4.log" 2>&1
  RC=$?
  if [ "$RC" -eq 0 ]; then
    NREP=$(grep -c "^>" "$WORK/protein_result.txt" || true)
    NMEM=$(grep -c "^  >" "$WORK/protein_result.txt" || true)
    if [ "$NREP" = "3" ] && [ "$NMEM" = "2" ]; then
      ok "T4 protein clustering structure correct (3 representatives, 2 members)"
    else
      bad "T4 protein structure wrong (reps=$NREP members=$NMEM, expect 3/2)"
    fi
    # roundtrip：seqA 代表序列精确一致；seqC 大小写不敏感一致（上游编码大小写不敏感）
    awk '/^>seqA_protein_0/{getline; print; exit}' "$WORK/protein.fasta" > "$WORK/origA.txt"
    awk '/^>seqA_protein_0/{getline; print; exit}' "$WORK/protein_result.txt" > "$WORK/resA.txt"
    awk '/^>seqC_edge_4/{getline; print; exit}' "$WORK/protein.fasta" | tr 'a-z' 'A-Z' > "$WORK/origC.txt"
    awk '/^>seqC_edge_4/{getline; print; exit}' "$WORK/protein_result.txt" > "$WORK/resC.txt"
    if cmp -s "$WORK/origA.txt" "$WORK/resA.txt" && cmp -s "$WORK/origC.txt" "$WORK/resC.txt"; then
      ok "T4 decode roundtrip (seqA exact; seqC case-insensitive per upstream design)"
    else
      bad "T4 decode roundtrip mismatch"
    fi
    grep -q "HCR" "$WORK/t4.log" && bad "T4 HCR errors in log" || ok "T4 log HCR-free"
  else
    bad "T4 protein pipeline failed rc=$RC (see $WORK/t4*.log)"
  fi
else
  skip "T4 protein generator missing"
fi

# ---------- T5（可选）-n 2 ----------
if [ "${RUN_N2:-0}" = "1" ]; then
  echo "-- T5 cluster -n2 (MPI control plane) --"
  if "$MPIRUN" -n 2 "$CLUSTER" -p "$WORK/gene_ours.packed" \
       -r "$WORK/result_n2.txt" -s 0.95 -m 0 > "$WORK/t5.log" 2>&1; then
    if cmp -s "$WORK/result_n2.txt" "$REPO_DIR/data/result.txt"; then
      ok "T5 cluster -n2 result byte-identical to author result.txt"
    else
      bad "T5 cluster -n2 result differs from author result.txt"
    fi
  else
    bad "T5 cluster -n2 run failed (see $WORK/t5.log)"
  fi
else
  skip "T5 (-n 2; set RUN_N2=1 to enable)"
fi

echo "== 汇总：PASS=$PASS FAIL=$FAIL SKIP=$SKIP =="
[ "$FAIL" -eq 0 ] || exit 1
exit 0