// probe_platform.cu — nGIA 移植平台能力探针（取证用，非功能测试）
//
// 探测项：
//   1) 设备属性（sharedMemPerMultiprocessor / maxThreadsPerMultiProcessor /
//      multiProcessorCount / warpSize）——cluster 过滤参数自动调优的输入
//   2) cudaMallocManaged + cudaMemPrefetchAsync + host 写/kernel 读
//      ——上游 represent 缓冲用法（本移植已改双缓冲，此项为平台能力记录）
//   3) __reduce_add_sync(0xFFFFFFFF) 在 64-lane warp 下的实际语义
//      ——上游 kernel_filter0 用法（本移植已改 shared-mem 分组归约，此项记录）
//
// 编译（cu-bridge）：nvcc -O3 probe_platform.cu -o probe_platform
// 运行：./probe_platform（无需 GPU 排队之外依赖）
#include <cstdio>
#include <cuda_runtime.h>

#define CUDA_CHECK(x) do { cudaError_t e=(x); \
  if(e!=cudaSuccess){printf("CUDA_ERR %s: %s\n", #x, cudaGetErrorString(e)); return 1;} } while(0)

__global__ void k_managed(uint32_t *buf, uint32_t n, uint32_t *out) {
  uint32_t i = blockIdx.x*blockDim.x+threadIdx.x;
  if (i<n) out[i] = buf[i]*2+1;
}

__global__ void k_reduce(uint32_t *out) {
  uint32_t sum = threadIdx.x+1;  // 1..blockDim.x
  uint32_t r = __reduce_add_sync(0xFFFFFFFF, sum);
  if (threadIdx.x==0)  out[0] = r;  // lane0 的归约结果
  if (threadIdx.x==32) out[1] = r;  // lane32 的归约结果
  if (threadIdx.x==31) out[2] = r;  // lane31 的归约结果
}

int main() {
  int ndev=0;
  CUDA_CHECK(cudaGetDeviceCount(&ndev));
  printf("deviceCount=%d\n", ndev);
  cudaDeviceProp prop;
  CUDA_CHECK(cudaGetDeviceProperties(&prop, 0));
  printf("name=%s\n", prop.name);
  printf("sharedMemPerMultiprocessor=%zu\n", (size_t)prop.sharedMemPerMultiprocessor);
  printf("maxThreadsPerMultiProcessor=%d\n", prop.maxThreadsPerMultiProcessor);
  printf("maxThreadsPerBlock=%d\n", prop.maxThreadsPerBlock);
  printf("multiProcessorCount=%d\n", prop.multiProcessorCount);
  printf("warpSize=%d\n", prop.warpSize);

  // ---- 1) managed memory ----
  uint32_t *m=nullptr; const uint32_t N=1024;
  cudaError_t em = cudaMallocManaged(&m, sizeof(uint32_t)*N);
  printf("cudaMallocManaged: %s\n", cudaGetErrorString(em));
  if (em==cudaSuccess) {
    for (uint32_t i=0;i<N;i++) m[i]=i;  // host 写
    cudaError_t ep = cudaMemPrefetchAsync(m, sizeof(uint32_t)*N, 0);
    printf("cudaMemPrefetchAsync: %s\n", cudaGetErrorString(ep));
    uint32_t *out=nullptr; CUDA_CHECK(cudaMalloc(&out, sizeof(uint32_t)*N));
    k_managed<<<(N+127)/128,128>>>(m,N,out);  // kernel 读 managed
    CUDA_CHECK(cudaDeviceSynchronize());
    uint32_t h=0; CUDA_CHECK(cudaMemcpy(&h,out+3,sizeof(uint32_t),cudaMemcpyDeviceToHost));
    printf("managed kernel out[3]=%u (expect 7) -> %s\n", h, h==7?"PASS":"FAIL");
    cudaFree(m); cudaFree(out);
  }

  // ---- 2) __reduce_add_sync ----
  uint32_t *rout=nullptr; CUDA_CHECK(cudaMalloc(&rout, sizeof(uint32_t)*4));
  k_reduce<<<1,64>>>(rout);
  cudaError_t er = cudaDeviceSynchronize();
  printf("__reduce_add_sync launch+sync: %s\n", cudaGetErrorString(er));
  if (er==cudaSuccess) {
    uint32_t h[4]={0,0,0,0};
    CUDA_CHECK(cudaMemcpy(h,rout,sizeof(h),cudaMemcpyDeviceToHost));
    // 32-lane 语义期望：lane0=1+..+32=528；lane31=528；lane32=33+..+64=1552
    // 64-lane 全 warp 归约期望：lane0=lane31=lane32=1+..+64=2080
    printf("reduce out: lane0=%u lane31=%u lane32=%u\n", h[0], h[2], h[1]);
    if (h[0]==528 && h[2]==528 && h[1]==1552)
      printf("reduce semantics: 32-lane-group (mask 限定低 32 位)\n");
    else if (h[0]==2080 && h[1]==2080)
      printf("reduce semantics: 64-lane full warp (mask 被忽略/扩展)\n");
    else
      printf("reduce semantics: OTHER (见上值)\n");
  }
  cudaFree(rout);
  printf("PROBE_DONE\n");
  return 0;
}