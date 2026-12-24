# cli-coverage.md — 命令行参数覆盖率清单

> 覆盖率 = 支持数 /（支持 + 不支持）总数。**7/7 = 100%**。
> 机器可读版：`cli-coverage.csv`（同目录）。

## 支持清单（7 项）

### makeDB（`makeDB -f <fasta> -p <packed> -t <type>`）

| # | 参数 | 短名 | 取值 | 默认 | 状态 | 验证 |
|---|---|---|---|---|---|---|
| 1 | `--fasta` | `-f` | 文件路径 | 必填 | ✅ | 25000 序列 fasta 实测 |
| 2 | `--packed` | `-p` | 输出路径 | 必填 | ✅ | 字节对拍 PASS |
| 3 | `--type` | `-t` | 0=基因 / 1=蛋白（range 0-1） | 0 | ✅ | 0 实测（字节对拍）；1 实测（protein 样本） |

### cluster（`mpirun -n K ./cluster -p <packed> -r <result> -s <sim> -m <mode>`）

| # | 参数 | 短名 | 取值 | 默认 | 状态 | 验证 |
|---|---|---|---|---|---|---|
| 4 | `--packed` | `-p` | 文件路径 | 必填 | ✅ | 作者 gene.packed 实测 |
| 5 | `--result` | `-r` | 输出路径 | 必填 | ✅ | 字节对拍 PASS |
| 6 | `--similarity` | `-s` | 0.1–1.0（range） | 0.9 | ✅ | 0.95 实测（mode0/mode1） |
| 7 | `--mode` | `-m` | 0=fast / 1=precise（range） | 0 | ✅ | 0 与 1 均实测（结果均字节对拍） |

> 非 CLI 的运行时接口：MPI rank/size（mpirun 注入，`rank%deviceCount` 自动选卡）——
> -n 1 / -n 2 实测。`--help` 由 cmdline.h 内建（上游行为，保留）。

## 不支持清单

| # | 参数 | 原因 |
|---|---|---|
| — | （无——CLI 参数面 100% 支持） | — |