# ngia-mars

[中文版](README_CN.md)

## 1. Overview

1. **Upstream**: [SIAT-HPCC/gene-sequence-clustering](https://github.com/SIAT-HPCC/gene-sequence-clustering)
   (nGIA, novel Greedy Incremental Alignment) is an accurate and fast gene/protein
   sequence clustering tool (FGCS 2022). Sequence similarity is determined by
   alignment, with k-mer based filters applied before alignment; all compute-heavy
   stages (k-mer filtering, bit-parallel dynamic-programming alignment, cluster
   update) run on the GPU, with MPI used only as a control plane.
2. **Toolchain**: two executables — `makeDB` (fasta → packed 2-bit/5-bit database;
   host CPU + OpenMP) and `cluster` (greedy incremental clustering; GPU + MPI
   control plane).
3. **This repository**: port of nGIA to the Mars HTHPCC platform (cu-bridge build
   chain), delivered as C/CUDA executables. Upstream prebuilt NVIDIA x86 binaries
   are not shipped; build from source. Algorithms and results are bit-identical
   to upstream (end-to-end byte-compare against the author sample data).

> Upstream source: [SIAT-HPCC/gene-sequence-clustering](https://github.com/SIAT-HPCC/gene-sequence-clustering)
> (MIT License).

### Version

| Branch | Version | Highlights |
|---|---|---|
| `main` | upstream main baseline (commit `205e244`, no upstream tag) | makeDB + cluster full pipeline on Mars HTHPCC; author sample data end-to-end byte-identical verification |

> Upstream has no release tags; the baseline is pinned to the upstream main
> commit above. Version line and release identifiers (including SDK version):
> see [AGENTS.md](AGENTS.md) and tags; this section records upstream versions
> only, and no SDK version appears elsewhere in this README.

## 2. Features

**Supported**:

1. `makeDB`: fasta → packed database; gene type (2-bit entropy, `-t 0`) and
   protein type (5-bit entropy, `-t 1`); OpenMP-parallel packing; sequences up
   to 65535 units (upstream limit).
2. `cluster`: greedy incremental clustering with two modes — fast (`-m 0`,
   k-mer filter + alignment) and precise (`-m 1`, alignment only); automatic
   filter-parameter tuning (k-mer length 8–18 selection); bit-parallel
   (Myers-style, 32×32 block) DP alignment.
3. Filters: short-word filter (k-mer length 8–13, shared-memory k-mer table)
   and seed-hit filter (k-mer length 14–18, atomic-CAS table), for both gene
   and protein types.
4. MPI control plane: process-count auto GPU assignment (`rank % deviceCount`),
   Barrier / Broadcast / Gather collectives (host-integer payloads only; no
   CUDA-aware MPI required).
5. Multi-process execution on one or more Mars GPUs (verified: `mpirun -n 1`
   and `-n 2`).

**Not supported / known limitations** (per-item reasons: [COVERAGE.md](COVERAGE.md)
and [mars/reports/](mars/reports/)):

1. oneAPI variant — upstream directory `oneAPI/` kept as-is; upstream states
   maintenance has stopped (use the CUDA path instead).
2. Thrust is not linked (replaced by built-in equivalents: `cudaMemset` and a
   compact kernel); `cudaMallocManaged` is supported by the platform probe but
   the port uses an explicit host+device double buffer for portability.
3. Multi-node MPI runs are not verified (control plane is host-integer only and
   should work, but no multi-node test was performed).
4. Performance baseline of the upstream paper is a different vendor's machine;
   no direct reference exists on this platform — measured numbers are recorded
   as-is in [AGENTS.md](AGENTS.md) §6.

## 3. Functionality

1. Build a clustering database from a gene or protein fasta file (`makeDB`).
2. Cluster sequences by greedy incremental alignment with a similarity
   threshold (`cluster -s 0.1–1.0`), producing a non-redundant result file
   (representative sequences with content, redundant members as names only).
3. Scale across processes/ranks: each rank owns a stride of the database;
   representatives are broadcast; results are gathered and written cooperatively.

**Test coverage** (categories involved in this project):

| Coverage category | Coverage | Lists |
|---|---|---|
| Algorithm stages / operators | 15/15 (100%) | [ops-coverage.md](mars/reports/ops-coverage.md) |
| Function API | 15/15 (100%) | [api-coverage.md](mars/reports/api-coverage.md) |
| Command-line arguments | 7/7 (100%) | [cli-coverage.md](mars/reports/cli-coverage.md) |

> Machine-readable coverage data: [mars/reports/api-coverage.csv](mars/reports/api-coverage.csv),
> [mars/reports/api-coverage.json](mars/reports/api-coverage.json),
> [mars/reports/cli-coverage.csv](mars/reports/cli-coverage.csv). Unsupported
> items with reasons are listed in each report and in
> [COVERAGE.md](COVERAGE.md). Per-item data and methods:
> [AGENTS.md](AGENTS.md) §6; reproduction entry: `mars/tests/run_tests.sh`.

## 4. Prompt

Copy the prompt below to an AI agent (full version and constraints:
[mars/PROMPT.md](mars/PROMPT.md)):

```text
Install and verify nGIA on a Mars HTHPCC machine, step by step, reporting each
step and stopping on first failure:
1. Detect environment: Mars GPU driver and HTHPCC SDK in place (ht-smi, /opt/hpcc);
2. Obtain source: clone this repository (ngia-mars);
3. Build: bash mars/scripts/build_mars.sh (produces build/makeDB and build/cluster);
4. Install: none required (self-contained executables; MPI runtime from the SDK);
5. Run Demo and verify: run makeDB + cluster on data/gene.fasta and compare the
   result with data/result.txt (mars/tests/run_tests.sh runs the full check).
```

## 5. Build

```bash
bash mars/scripts/build_mars.sh   # produces build/makeDB and build/cluster
```

> Prerequisites: HTHPCC SDK with cu-bridge (`nvcc` wrapper) and an MPI
> development environment (headers + `libmpi.so`); see section 8. Full build
> environment and real-machine notes: [AGENTS.md](AGENTS.md).

## 6. Verification

```bash
bash mars/tests/run_tests.sh   # makeDB byte-compare + cluster result-compare vs author data
```

1. Test conditions: Mars GPU machine; author sample data (`data/gene.fasta`,
   25000 sequences).
2. Cross-check references: author data — `makeDB` output is byte-identical to
   `data/gene.packed`, and `cluster` (`-s 0.95`, modes 0 and 1) output is
   byte-identical to `data/result.txt`.
3. Per-item test data: [AGENTS.md](AGENTS.md) §6; coverage lists:
   `mars/reports/`.

## 7. Run (Demo)

```bash
# 1) Build database from fasta
./build/makeDB -f data/gene.fasta -p gene.packed -t 0
# 2) Cluster (single process, single GPU)
mpirun -n 1 ./build/cluster -p gene.packed -r result.txt -s 0.95 -m 0
```

1. Demo cases (author data + protein-path sample, with recorded real-run
   outputs): [mars/samples/](mars/samples/).
2. Operator performance (author sample data, Mars GPU measured): makeDB 0.07s /
   cluster mode0 16.25s / mode1 11.10s / `-n 2` 12.6s (details:
   [AGENTS.md](AGENTS.md) §6; pipeline wall-time baseline:
   [mars/PERF.md](mars/PERF.md)).

## 8. Requirements

1. **Hardware**: Mars GPU (1 GPU sufficient for `mpirun -n 1`; more GPUs enable
   multi-process scaling).
2. **Software baseline**: HTHPCC SDK ≥ 3.10.2.6 (minimum version constraint;
   exact build version: [AGENTS.md](AGENTS.md) §1); Mars GPU driver in place.
3. **Key dependencies** (full exact versions: [mars/DEPS.md](mars/DEPS.md);
   install: `mars/scripts/install_deps.sh`):

| Dependency | Version | Notes |
|---|---|---|
| MPI runtime (OpenMPI, `libmpi.so.40`) | SDK-provided | control plane (Barrier/Bcast/Gather) |
| GNU C++ (`g++`) + OpenMP | system | makeDB host build |
| cu-bridge (`nvcc`→`cucc`→`htcc`) | SDK tools | cluster device compilation |

## 9. Release Status

1. Upstream has no release tag (baseline = upstream main commit); releases are
   carried by repository tags (naming: see [AGENTS.md](AGENTS.md)).
2. Delivery form: C/CUDA executables (`makeDB` + `cluster`); prebuilt artifact
   attachments: see the [Releases](../../releases) page.
3. License and citation: see [LICENSE](LICENSE) (MIT); if this tool assists
   your research, please cite the original work:

```bibtex
@article{ju2022ngia,
  title   = {nGIA: A novel Greedy Incremental Alignment based algorithm for gene sequence clustering},
  author  = {Ju, Z. and Zhang, H. and Meng, J. and others},
  journal = {Future Generation Computer Systems},
  volume  = {136},
  pages   = {221--230},
  year    = {2022}
}
```

## Disclaimer / 免责声明

本仓库代码基于上游开源项目适配修改，仅供研究测试使用。运行产生的任何系统异常、GPU 硬件损坏、数据丢失等风险，均由使用者自行承担，仓库维护者不承担相关责任。使用即表示同意本声明。联系邮箱：labelnet@foxmail.com。

The code in this repository is adapted from upstream open-source projects for research and testing only. Users shall bear all risks including system exceptions, GPU hardware damage, data loss, etc. The maintainers are not liable for any damages. By using this code, you agree to this disclaimer. Contact: labelnet@foxmail.com.
