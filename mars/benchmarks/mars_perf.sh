#!/usr/bin/env bash
# ngia-mars perf baseline: makeDB + cluster(GPU) wall times on protein sample.
set -u
W=/home/test/ngia-mars-work
B=$W/src/build
FASTA=$W/protein.fasta
export HPCC_PATH=/opt/hpcc
export LD_LIBRARY_PATH=/opt/hpcc/ompi/lib:/opt/hpcc/lib64:/opt/hpcc/lib:/opt/hpcc/htgpu_llvm/lib
export PATH=/opt/hpcc/htgpu_llvm/bin:$PATH
export CUDA_VISIBLE_DEVICES=${NGIA_TEST_GPU:-0}
MPIRUN=$(command -v mpirun || echo $HPCC_PATH/ompi/bin/mpirun)
t0=$(date +%s.%N)
$B/makeDB $FASTA /tmp/ngia-bench.packed >/dev/null 2>&1
t1=$(date +%s.%N)
echo "makeDB_s=$(echo "$t1 - $t0" | bc)"
t0=$(date +%s.%N)
$MPIRUN -n 1 $B/cluster -p /tmp/ngia-bench.packed -r /tmp/ngia-bench-result.txt -s 0.95 -m 0 >/tmp/ngia-bench-cluster.log 2>&1
t1=$(date +%s.%N)
echo "cluster_m0_s=$(echo "$t1 - $t0" | bc)"
t0=$(date +%s.%N)
$MPIRUN -n 1 $B/cluster -p /tmp/ngia-bench.packed -r /tmp/ngia-bench-result1.txt -s 0.95 -m 1 >/tmp/ngia-bench-cluster1.log 2>&1
t1=$(date +%s.%N)
echo "cluster_m1_s=$(echo "$t1 - $t0" | bc)"
echo NGIA_PERF_OK
