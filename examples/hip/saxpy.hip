// SPDX-License-Identifier: MIT
//
// Computes y = a * x + y with a HIP kernel and with rocBLAS's saxpy, and
// checks both results against the CPU.
#include <hip/hip_runtime.h>
#include <rocblas/rocblas.h>

#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <vector>

#define HIP_CHECK(call)                                                      \
  do {                                                                       \
    hipError_t error = (call);                                               \
    if (error != hipSuccess) {                                               \
      std::fprintf(stderr, "%s: %s\n", #call, hipGetErrorString(error));     \
      std::exit(1);                                                          \
    }                                                                        \
  } while (0)

#define ROCBLAS_CHECK(call)                                                  \
  do {                                                                       \
    rocblas_status status = (call);                                          \
    if (status != rocblas_status_success) {                                  \
      std::fprintf(stderr, "%s: %s\n", #call, rocblas_status_to_string(status)); \
      std::exit(1);                                                          \
    }                                                                        \
  } while (0)

__global__ void saxpy(int n, float a, const float *x, float *y) {
  int i = blockIdx.x * blockDim.x + threadIdx.x;
  if (i < n) y[i] = a * x[i] + y[i];
}

static bool matches(const std::vector<float> &result,
                    const std::vector<float> &expected) {
  for (size_t i = 0; i < result.size(); ++i)
    if (std::fabs(result[i] - expected[i]) > 1e-5f * std::fabs(expected[i]))
      return false;
  return true;
}

int main() {
  const int n = 1 << 20;
  const float a = 2.5f;
  std::vector<float> x(n), y(n), expected(n), result(n);
  for (int i = 0; i < n; ++i) {
    x[i] = 0.001f * i;
    y[i] = 1.0f;
    expected[i] = a * x[i] + y[i];
  }

  hipDeviceProp_t properties;
  HIP_CHECK(hipGetDeviceProperties(&properties, 0));
  std::printf("GPU: %s (%s)\n", properties.name, properties.gcnArchName);

  float *dx, *dy;
  HIP_CHECK(hipMalloc(&dx, n * sizeof(float)));
  HIP_CHECK(hipMalloc(&dy, n * sizeof(float)));
  HIP_CHECK(hipMemcpy(dx, x.data(), n * sizeof(float), hipMemcpyHostToDevice));

  // The HIP kernel.
  HIP_CHECK(hipMemcpy(dy, y.data(), n * sizeof(float), hipMemcpyHostToDevice));
  saxpy<<<(n + 255) / 256, 256>>>(n, a, dx, dy);
  HIP_CHECK(hipGetLastError());
  HIP_CHECK(hipMemcpy(result.data(), dy, n * sizeof(float), hipMemcpyDeviceToHost));
  bool kernelOk = matches(result, expected);
  std::printf("HIP kernel: %s\n", kernelOk ? "matches the CPU" : "WRONG");

  // rocBLAS.
  HIP_CHECK(hipMemcpy(dy, y.data(), n * sizeof(float), hipMemcpyHostToDevice));
  rocblas_handle handle;
  ROCBLAS_CHECK(rocblas_create_handle(&handle));
  ROCBLAS_CHECK(rocblas_saxpy(handle, n, &a, dx, 1, dy, 1));
  HIP_CHECK(hipMemcpy(result.data(), dy, n * sizeof(float), hipMemcpyDeviceToHost));
  ROCBLAS_CHECK(rocblas_destroy_handle(handle));
  bool rocblasOk = matches(result, expected);
  std::printf("rocBLAS saxpy: %s\n", rocblasOk ? "matches the CPU" : "WRONG");

  HIP_CHECK(hipFree(dx));
  HIP_CHECK(hipFree(dy));
  return kernelOk && rocblasOk ? 0 : 1;
}
