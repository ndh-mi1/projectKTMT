/*
 * matmul_naive.c - Nhan ma tran float32, ban goc (baseline).
 * Nguoi phu trach: Trinh Nhat Nam (P1).
 *
 * Nac thu 1 cua ablation: 3 vong lap i-j-k theo dung cong thuc
 *     C[i][j] = sum_k A[i][k] * B[k][j].
 * Vong trong cung (k) doc A theo hang (lien tiep, stride 1) nhung doc B theo
 * cot (cach nhau N phan tu), nen khi N lon moi lan lap k can mot dong cache
 * moi cua B. Day chinh la diem nghen bo nho ma ban tiled se khac phuc.
 *
 * Ham nay cung la tham chieu dung dan cho moi cai dat khac.
 */
#include "matmul.h"

void matmul_naive(const float *A, const float *B, float *C, size_t N)
{
    for (size_t i = 0; i < N; i++) {
        for (size_t j = 0; j < N; j++) {
            float sum = 0.0f;
            for (size_t k = 0; k < N; k++) {
                sum += A[i * N + k] * B[k * N + j];
            }
            C[i * N + j] = sum;
        }
    }
}
