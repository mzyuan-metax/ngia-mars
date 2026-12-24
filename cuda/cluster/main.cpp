#include "func.h"  // 数据结构与函数
#include "timer.h"  // 计时器
#include <mpi.h>  // [MARS] MPI_Finalize

int main(int argc, char **argv) {
  Timer timer; timer.start();  // 计时
  Option option;  // 输入参数
  init(argc, argv, option);  // 读输入 初始化显卡
  Data data;
  readData(option, data);  // 读数据
  clustering(option, data);  // 聚类
  saveResult(option, data);  // 保存结果
  timer.getDuration();  // 耗时
  MPI_Finalize();  // [MARS] MPI 收尾（上游缺失——OpenMPI 下 init 未 finalize
                   // 会被 prterun 判为异常终止；MPICH 宽松故上游未暴露。
                   // 不影响计算结果，仅退出码清洁）
}
