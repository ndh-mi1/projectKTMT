/*
 * matmul.h - Interface chung cua module CPU (Nhom 15, MI4344).
 * Nguoi phu trach: Trinh Nhat Nam (P1).
 *
 * Quy uoc chung cho moi ham (ca nhom da thong nhat):
 *   - Ma tran vuong N x N, kieu float32, luu theo hang (row-major):
 *     phan tu (i, j) nam o vi tri [i * N + j].
 *   - Ham tu ghi de toan bo C; nguoi goi khong can xoa C truoc.
 *   - Voi cac ham co tham so tile: tile = 0 hoac tile > N duoc hieu la tile = N.
 *   - A, B, C khong duoc chong len nhau (C khac A va B).
 */
#ifndef MATMUL_H
#define MATMUL_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Nam: ban goc 3 vong lap i-j-k, dung lam moc doi chung va tham chieu dung dan. */
void matmul_naive(const float *A, const float *B, float *C, size_t N);

/* Nam: Cache Tiling 6 vong lap ii-jj-kk-i-j-k (kernel trong khoi giong ban OpenMP). */
void matmul_tiled(const float *A, const float *B, float *C, size_t N, size_t tile);

/* Khuong: Cache Tiling + da luong OpenMP. */
void matmul_openmp(const float *A, const float *B, float *C, size_t N, size_t tile);

/* Khuong: Cache Tiling + OpenMP + thu tu i-k-j + AVX2/FMA. */
void matmul_simd(const float *A, const float *B, float *C, size_t N, size_t tile);

#ifdef __cplusplus
}
#endif

#endif /* MATMUL_H */
