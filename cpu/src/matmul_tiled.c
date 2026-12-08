/*
 * matmul_tiled.c - Nhan ma tran float32: Cache Tiling (Cache Blocking), 1 luong.
 * Nguoi phu trach: Trinh Nhat Nam (P1).
 *
 * Nac thu 2 cua ablation. Chia C thanh cac khoi tile x tile; voi moi khoi
 * (ii, jj) duyet cac khoi kk va nhan khoi A(ii,kk) voi khoi B(kk,jj) trong khi
 * ca ba khoi con nam trong cache.
 *
 * Theo thong nhat voi Khuong (de ablation cong bang):
 *   - Kernel trong khoi multiply_tile() GIONG HET ban trong matmul_openmp.c:
 *     thu tu i-j-k, cong don vao bien tam sum roi ghi vao C.
 *   - Xoa C bang memset truoc khi tinh.
 *   - tile = 0 hoac tile > N thi coi nhu tile = N.
 * Nho vay buoc tiled -> openmp chi con khac nhau o phan chia luong.
 */
#include <string.h>

#include "matmul.h"

static inline size_t min_size(size_t a, size_t b)
{
    return a < b ? a : b;
}

/* Tinh mot khoi (ii, jj) cua C (chep nguyen tu matmul_openmp.c). */
static inline void multiply_tile(const float *A, const float *B, float *C,
                                 size_t N, size_t tile, size_t ii, size_t jj)
{
    size_t i_end = min_size(ii + tile, N);
    size_t j_end = min_size(jj + tile, N);

    for (size_t kk = 0; kk < N; kk += tile) {
        size_t k_end = min_size(kk + tile, N);

        for (size_t i = ii; i < i_end; i++) {
            for (size_t j = jj; j < j_end; j++) {
                float sum = C[i * N + j];
                for (size_t k = kk; k < k_end; k++) {
                    sum += A[i * N + k] * B[k * N + j];
                }
                C[i * N + j] = sum;
            }
        }
    }
}

void matmul_tiled(const float *A, const float *B, float *C, size_t N, size_t tile)
{
    if (tile == 0 || tile > N) {
        tile = N;
    }

    memset(C, 0, N * N * sizeof *C);

    for (size_t ii = 0; ii < N; ii += tile) {
        for (size_t jj = 0; jj < N; jj += tile) {
            multiply_tile(A, B, C, N, tile, ii, jj);
        }
    }
}
