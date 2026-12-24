# PROMPT.md — nGIA-mars 完整提示词

> README「提示词」节的完整版。约束与背景见 [AGENTS.md](../AGENTS.md)；
> 覆盖率与验证口径见 [COVERAGE.md](../COVERAGE.md)。

## 安装与验证（真机，按序执行、每步报告结果、失败即止）

```text
在 Mars HTHPCC 真机环境安装并验证 nGIA（ngia-mars），按序执行、每步报告结果、失败即止：

1. 检测运行环境：
   - ht-smi 确认 Mars GPU 在位且目标卡空闲（Process 段无进程；有外部负载则排队等待，
     严禁抢卡——htkwCreateQueueBlock timeout 为撞卡症状）；
   - 确认 HTHPCC SDK（/opt/hpcc）与 cu-bridge（nvcc 包装器）在位；
   - 确认 MPI 开发环境（mpi.h + libmpi.so，SDK ompi/ 自带）。

2. 获取源码：git clone <本仓库 URL>（ngia-mars）；进入仓库根目录。

3. 编译：
   export HPCC_PATH=/opt/hpcc
   export CUDA_HOME=<cu-bridge 安装目录>   # 提供 nvcc 包装器
   export PATH=$CUDA_HOME/bin:$HPCC_PATH/htgpu_llvm/bin:/opt/hpcc/bin:$PATH
   export HTCC_TOOLCHAIN_PROGRAM_TIMEOUT=1200
   bash mars/scripts/build_mars.sh
   # 产物：build/makeDB（g++ 直编）+ build/cluster（cu-bridge + MPI）
   # 共享机器建议限核：taskset -c 0-7 nice -n 10 bash mars/scripts/build_mars.sh

4. 安装：无需安装步骤（自足可执行文件）；运行前：
   export LD_LIBRARY_PATH=/opt/hpcc/ompi/lib:/opt/hpcc/lib64:/opt/hpcc/lib

5. 运行 Demo 并验证：
   bash mars/tests/run_tests.sh
   # 预期：
   #  - makeDB 对 data/gene.fasta 的打包输出与 data/gene.packed 字节一致；
   #  - cluster（-n 1 -m 0 -s 0.95）结果与 data/result.txt 字节一致（2990 簇）；
   #  - cluster -m 1（精确模式）结果同样字节一致；
   #  - 运行日志 HCR 错误数为 0。
   # 附加（可选）：protein 路径与 -n 2 多进程验证见 mars/samples/gene-cluster/。
```

## 日常使用提示词（聚类任务）

```text
用 nGIA 对基因/蛋白 fasta 做去冗余聚类：
1. 建库：./build/makeDB -f <input.fasta> -p <db.packed> -t <0:基因|1:蛋白>；
2. 聚类：mpirun -n <K> ./build/cluster -p <db.packed> -r <result.txt> -s <0.1-1.0> -m <0:fast|1:precise>；
3. 结果：<result.txt> 首两行为非冗余代表序列（>名称 + 序列内容），
   行首两空格的为冗余成员（仅名称）。
注意：蛋白编码大小写不敏感（输出统一大写）；序列最长 65535。
```

## 关键约束（agent 须知）

- 编译与运行一律在真机（Mars GPU 环境）；本地仅源码编辑与文档。
- GPU 测试遵守排队纪律（ht-smi 门控 + 调度器 + timeout）；测试毕按 PID 释放，
  复核 no process found；禁 pkill -f。
- 本移植的 8 项平台适配与实证依据见 AGENTS.md §5；不得回退适配（如恢复栈上
  line[2048]——会触发私有内存 4KB/线程上限启动失败）。