// Same per-thread schoolbook multiply as wgsl-carry-bench's `multiply` op, in two forms:
//   u64:  p = (u64)a*b + t + c; t = lo(p); c = hi(p)      (what WGSL `u64` code expresses)
//   ptx:  CGBN-style carry chains: mad.lo.cc / madc.lo.cc for the low halves of a row,
//         then mad.hi.cc / madc.hi.cc for the high halves, each chain ending in addc.
// Each repetition feeds both halves of the product back into `a` (a[i] ^= t[i] ^ t[i+N]), so every
// limb product is needed in every repetition and nothing can be hoisted or skipped.
// Every kernel's output is checked against a host reference before it is timed.
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <cuda_runtime.h>

#define CK(x) do { cudaError_t e = (x); if (e != cudaSuccess) { printf("CUDA error %s at %s:%d\n", cudaGetErrorString(e), __FILE__, __LINE__); exit(1); } } while (0)

template <int N>
__device__ __forceinline__ void mul_u64(const uint32_t (&a)[N], const uint32_t (&b)[N], uint32_t (&t)[2 * N]) {
#pragma unroll
    for (int k = 0; k < 2 * N; k++) t[k] = 0;
#pragma unroll
    for (int i = 0; i < N; i++) {
        uint32_t c = 0;
#pragma unroll
        for (int j = 0; j < N; j++) {
            uint64_t p = (uint64_t)a[i] * b[j] + t[i + j] + c;
            t[i + j] = (uint32_t)p;
            c = (uint32_t)(p >> 32);
        }
        t[i + N] = c;
    }
}

template <int N>
__device__ __forceinline__ void mul_ptx(const uint32_t (&a)[N], const uint32_t (&b)[N], uint32_t (&t)[2 * N]) {
#pragma unroll
    for (int k = 0; k < 2 * N; k++) t[k] = 0;
#pragma unroll
    for (int i = 0; i < N; i++) {
        // t[i .. i+N-1] += lo(a_i * b_j), carry into t[i+N] (which holds at most the previous row's carry)
        asm volatile("mad.lo.cc.u32 %0, %1, %2, %0;" : "+r"(t[i]) : "r"(a[i]), "r"(b[0]));
#pragma unroll
        for (int j = 1; j < N; j++)
            asm volatile("madc.lo.cc.u32 %0, %1, %2, %0;" : "+r"(t[i + j]) : "r"(a[i]), "r"(b[j]));
        asm volatile("addc.u32 %0, %0, 0;" : "+r"(t[i + N]));
        // t[i+1 .. i+N] += hi(a_i * b_j), carry into t[i+N+1] (still zero)
        asm volatile("mad.hi.cc.u32 %0, %1, %2, %0;" : "+r"(t[i + 1]) : "r"(a[i]), "r"(b[0]));
#pragma unroll
        for (int j = 1; j < N; j++)
            asm volatile("madc.hi.cc.u32 %0, %1, %2, %0;" : "+r"(t[i + j + 1]) : "r"(a[i]), "r"(b[j]));
        if (i + N + 1 < 2 * N) asm volatile("addc.u32 %0, %0, 0;" : "+r"(t[i + N + 1]));
    }
}

template <int N, bool PTX>
__global__ void kernel(const uint32_t* __restrict__ inp, uint32_t* __restrict__ out, uint32_t threads, uint32_t reps) {
    uint32_t tid = blockIdx.x * blockDim.x + threadIdx.x;
    if (tid >= threads) return;
    uint32_t a[N], b[N], t[2 * N];
#pragma unroll
    for (int i = 0; i < N; i++) { a[i] = inp[tid * 2 * N + i]; b[i] = inp[tid * 2 * N + N + i]; }
    for (uint32_t r = 0; r < reps; r++) {
        if (PTX) mul_ptx<N>(a, b, t); else mul_u64<N>(a, b, t);
#pragma unroll
        for (int i = 0; i < N; i++) a[i] ^= t[i] ^ t[i + N];
    }
#pragma unroll
    for (int k = 0; k < 2 * N; k++) out[tid * 2 * N + k] = t[k];
}

template <int N>
void host_mul(const uint32_t* a, const uint32_t* b, uint32_t* t) {
    for (int k = 0; k < 2 * N; k++) t[k] = 0;
    for (int i = 0; i < N; i++) {
        uint64_t c = 0;
        for (int j = 0; j < N; j++) {
            uint64_t p = (uint64_t)a[i] * b[j] + t[i + j] + c;
            t[i + j] = (uint32_t)p;
            c = p >> 32;
        }
        t[i + N] = (uint32_t)c;
    }
}

template <int N, bool PTX>
void run(uint32_t threads, double budget) {
    const char* name = PTX ? "ptx carry chain" : "u64 mul-add";
    std::vector<uint32_t> h(2 * N * threads), o(2 * N * threads), ref(2 * N);
    uint64_t s = 0x9e3779b97f4a7c15ull ^ N;
    for (auto& w : h) { s ^= s << 13; s ^= s >> 7; s ^= s << 17; w = (uint32_t)s; }
    for (int k = 0; k < 2 * N; k++) h[k] = 0xffffffffu;  // thread 0: all ones x all ones
    uint32_t *di, *dout;
    CK(cudaMalloc(&di, h.size() * 4)); CK(cudaMalloc(&dout, o.size() * 4));
    CK(cudaMemcpy(di, h.data(), h.size() * 4, cudaMemcpyHostToDevice));
    dim3 grid((threads + 63) / 64), block(64);
    kernel<N, PTX><<<grid, block>>>(di, dout, threads, 1);
    CK(cudaGetLastError()); CK(cudaDeviceSynchronize());
    CK(cudaMemcpy(o.data(), dout, o.size() * 4, cudaMemcpyDeviceToHost));
    for (uint32_t t = 0; t < 256; t++) {
        host_mul<N>(&h[t * 2 * N], &h[t * 2 * N + N], ref.data());
        for (int k = 0; k < 2 * N; k++)
            if (o[t * 2 * N + k] != ref[k]) { printf("%4d-bit %-16s FAILED the check at thread %u word %d\n", 32 * N, name, t, k); return; }
    }
    cudaEvent_t e0, e1; CK(cudaEventCreate(&e0)); CK(cudaEventCreate(&e1));
    auto timed = [&](uint32_t reps) {
        float best = 1e30f;
        for (int k = 0; k < 3; k++) {
            CK(cudaEventRecord(e0)); kernel<N, PTX><<<grid, block>>>(di, dout, threads, reps); CK(cudaEventRecord(e1));
            CK(cudaEventSynchronize(e1)); float ms; CK(cudaEventElapsedTime(&ms, e0, e1)); if (ms < best) best = ms;
        }
        return best / 1e3;
    };
    double t_short = timed(2);
    uint32_t reps = 8; double t_long = timed(reps);
    while (t_long < budget && reps < (1u << 16)) { reps *= 2; t_long = timed(reps); }
    double ops = (double)threads * (reps - 2) / (t_long - t_short);
    printf("%4d-bit %-16s %10.3f M ops/s %9.2f G mac/s\n", 32 * N, name, ops / 1e6, ops * N * N / 1e9);
    CK(cudaFree(di)); CK(cudaFree(dout));
}

int main() {
    cudaDeviceProp p; CK(cudaGetDeviceProperties(&p, 0));
    printf("%s, sm_%d%d\n", p.name, p.major, p.minor);
    const uint32_t threads = 1 << 16; const double budget = 0.25;
    run<8, false>(threads, budget);  run<8, true>(threads, budget);
    run<16, false>(threads, budget); run<16, true>(threads, budget);
    run<32, false>(threads, budget); run<32, true>(threads, budget);
    return 0;
}
