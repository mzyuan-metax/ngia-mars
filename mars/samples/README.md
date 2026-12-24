# Samples — nGIA-mars 案例总述

| 案例 | 输入 | 说明 | 运行 |
|---|---|---|---|
| [gene-cluster/](gene-cluster/) | `data/gene.fasta`（上游作者样例，25000 序列） | 端到端聚类 + 作者 oracle 字节对拍 | `bash gene-cluster/run.sh` |
| [protein-cluster/](protein-cluster/) | `protein-cluster/protein.fasta`（合成蛋白样本，5 序列） | 蛋白路径（-t 1，entropy=5）+ 结构/roundtrip 验证 | `bash protein-cluster/run.sh` |

两个案例均覆盖完整工具链（makeDB → cluster → 结果检查）；`results/` 内为真机
（Mars GPU 单卡）一次真实运行的日志摘录、结果文件（或摘录 + sha256）。

前置：`bash mars/scripts/build_mars.sh` 已构建 `build/makeDB` 与 `build/cluster`；
运行环境 `LD_LIBRARY_PATH` 含 SDK ompi/lib（run.sh 自动设置）。共享机器上 GPU
段请经调度器/排队执行（见 AGENTS.md §4.5）。