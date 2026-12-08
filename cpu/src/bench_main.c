/*
 * bench_main.c - Chuong trinh do hieu nang nhan ma tran tren CPU (harness).
 * Nguoi phu trach: Trinh Nhat Nam (P1).
 *
 * Moi lan chay chuong trinh do MOT cau hinh (impl, N, tile, so luong) va ghi
 * MOT dong ket qua (trung vi) vao file CSV theo schema trong METRICS.md:
 *     platform,impl,N,time_ms,gflops,threads,tile,correct
 *
 * Thong nhat voi Khuong:
 *   - So luong OpenMP dat bang bien moi truong OMP_NUM_THREADS truoc khi goi
 *     chuong trinh. Moi so luong la mot lan chay rieng. Chuong trinh KHONG goi
 *     omp_set_num_threads va KHONG mo vung parallel nao (tranh loi 0xC0000374
 *     cua libgomp tren MinGW gcc 12.1).
 *   - Dong ho: QueryPerformanceCounter (Windows) / clock_gettime MONOTONIC
 *     (Linux, macOS). Khong dung clock().
 *
 * Cach do mot diem:
 *   1. Sinh A, B ngau nhien trong [-1, 1] voi seed co dinh (mac dinh 42).
 *   2. Chay nong 1 lan (khong tinh), dong thoi uoc luong thoi gian 1 lan chay.
 *   3. Neu 1 lan chay qua ngan (< --min-ms), moi mau do se goi ham nhieu lan
 *      lien tiep roi chia trung binh, de sai so dong ho khong dang ke voi N nho.
 *   4. Lay --repeats mau, bao cao trung vi (kem min/max tren man hinh).
 *   5. Kiem tra dung dan so voi ban naive:
 *        max |C_impl - C_ref| / (|C_ref| + 1) <= 1e-3  =>  correct = 1.
 *      Ma tran tham chieu duoc luu dem trong --ref-dir de lan sau khong phai
 *      tinh lai naive (N = 2048 mat khoang 1 phut).
 */
#if !defined(_WIN32)
#define _POSIX_C_SOURCE 200809L
#endif

#include <errno.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <omp.h>

#include "matmul.h"

#if defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#include <direct.h>
#include <windows.h>
#else
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#endif

#define TOLERANCE 1e-3
#define MAX_INNER 1000000L

/* ------------------------------------------------------------------------ */
/* Dong ho do thoi gian (ms)                                                 */
/* ------------------------------------------------------------------------ */
static double now_ms(void)
{
#if defined(_WIN32)
    static LARGE_INTEGER freq = {0};
    LARGE_INTEGER t;
    if (freq.QuadPart == 0) {
        QueryPerformanceFrequency(&freq);
    }
    QueryPerformanceCounter(&t);
    return (double)t.QuadPart * 1000.0 / (double)freq.QuadPart;
#else
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1000.0 + (double)ts.tv_nsec / 1.0e6;
#endif
}

/* ------------------------------------------------------------------------ */
/* Danh sach cai dat                                                         */
/* ------------------------------------------------------------------------ */
typedef enum { IMPL_NAIVE, IMPL_TILED, IMPL_OPENMP, IMPL_SIMD } impl_t;

typedef struct {
    const char *name;
    impl_t id;
    int uses_tile;    /* 1 neu ham nhan tham so tile */
    int uses_threads; /* 1 neu ham chay da luong OpenMP */
} impl_info;

/* Them mot cai dat moi: them mot dong o day va mot nhanh trong run_impl(). */
static const impl_info IMPLS[] = {
    {"naive", IMPL_NAIVE, 0, 0},
    {"tiled", IMPL_TILED, 1, 0},
    {"openmp", IMPL_OPENMP, 1, 1},
    {"simd", IMPL_SIMD, 1, 1},
};
#define NUM_IMPLS (sizeof IMPLS / sizeof IMPLS[0])

static void run_impl(impl_t id, const float *A, const float *B, float *C, size_t N, size_t tile)
{
    switch (id) {
    case IMPL_NAIVE: matmul_naive(A, B, C, N); break;
    case IMPL_TILED: matmul_tiled(A, B, C, N, tile); break;
    case IMPL_OPENMP: matmul_openmp(A, B, C, N, tile); break;
    case IMPL_SIMD: matmul_simd(A, B, C, N, tile); break;
    }
}

/* ------------------------------------------------------------------------ */
/* Tham so dong lenh                                                         */
/* ------------------------------------------------------------------------ */
typedef struct {
    const impl_info *impl;
    size_t N;
    size_t tile;
    int repeats;
    double min_ms;
    unsigned seed;
    int check;
    const char *out;
    const char *ref_dir;
} options;

static void usage(const char *prog)
{
    fprintf(stderr,
            "Cach dung: %s --impl <naive|tiled|openmp|simd> --N <kich thuoc> [tuy chon]\n"
            "  --tile <T>        kich thuoc khoi (mac dinh 32; 0 = N)\n"
            "  --repeats <R>     so mau do, lay trung vi (mac dinh 5, toi thieu 1)\n"
            "  --out <file.csv>  ghi noi 1 dong ket qua vao CSV (bo trong = chi in ra man hinh)\n"
            "  --min-ms <ms>     thoi gian toi thieu moi mau; N nho se goi lap nhieu lan (mac dinh 20)\n"
            "  --seed <s>        seed sinh du lieu (mac dinh 42)\n"
            "  --check <0|1>     kiem tra dung dan so voi naive (mac dinh 1)\n"
            "  --ref-dir <dir>   thu muc luu dem ma tran tham chieu (mac dinh bin/ref)\n"
            "  --info            in thong tin may (AVX2/FMA, so luong, phien ban gcc) roi thoat\n"
            "So luong OpenMP: dat bien moi truong OMP_NUM_THREADS truoc khi chay.\n",
            prog);
}

static int parse_size(const char *s, size_t *out)
{
    char *end = NULL;
    errno = 0;
    unsigned long long v = strtoull(s, &end, 10);
    if (errno != 0 || end == s || *end != '\0' || s[0] == '-') {
        return 0;
    }
    *out = (size_t)v;
    return 1;
}

static int parse_args(int argc, char **argv, options *o)
{
    o->impl = NULL;
    o->N = 0;
    o->tile = 32;
    o->repeats = 5;
    o->min_ms = 20.0;
    o->seed = 42;
    o->check = 1;
    o->out = NULL;
    o->ref_dir = "bin/ref";

    for (int i = 1; i < argc; i++) {
        const char *a = argv[i];
        if (strcmp(a, "-h") == 0 || strcmp(a, "--help") == 0) {
            return 0;
        }
        if (i + 1 >= argc) {
            fprintf(stderr, "Loi: thieu gia tri cho %s\n", a);
            return 0;
        }
        const char *v = argv[++i];
        size_t n;
        if (strcmp(a, "--impl") == 0) {
            for (size_t k = 0; k < NUM_IMPLS; k++) {
                if (strcmp(v, IMPLS[k].name) == 0) {
                    o->impl = &IMPLS[k];
                }
            }
            if (o->impl == NULL) {
                fprintf(stderr, "Loi: impl '%s' khong hop le\n", v);
                return 0;
            }
        } else if (strcmp(a, "--N") == 0) {
            if (!parse_size(v, &o->N) || o->N == 0) {
                fprintf(stderr, "Loi: N phai la so nguyen duong\n");
                return 0;
            }
        } else if (strcmp(a, "--tile") == 0) {
            if (!parse_size(v, &o->tile)) {
                fprintf(stderr, "Loi: tile phai la so nguyen >= 0\n");
                return 0;
            }
        } else if (strcmp(a, "--repeats") == 0) {
            if (!parse_size(v, &n) || n == 0 || n > 1000) {
                fprintf(stderr, "Loi: repeats phai trong [1, 1000]\n");
                return 0;
            }
            o->repeats = (int)n;
        } else if (strcmp(a, "--min-ms") == 0) {
            o->min_ms = atof(v);
            if (o->min_ms < 0) {
                o->min_ms = 0;
            }
        } else if (strcmp(a, "--seed") == 0) {
            if (!parse_size(v, &n)) {
                fprintf(stderr, "Loi: seed khong hop le\n");
                return 0;
            }
            o->seed = (unsigned)n;
        } else if (strcmp(a, "--check") == 0) {
            o->check = atoi(v) != 0;
        } else if (strcmp(a, "--out") == 0) {
            o->out = v;
        } else if (strcmp(a, "--ref-dir") == 0) {
            o->ref_dir = v;
        } else {
            fprintf(stderr, "Loi: tham so la '%s'\n", a);
            return 0;
        }
    }
    if (o->impl == NULL || o->N == 0) {
        fprintf(stderr, "Loi: bat buoc co --impl va --N\n");
        return 0;
    }
    return 1;
}

/* ------------------------------------------------------------------------ */
/* Du lieu va kiem tra dung dan                                              */
/* ------------------------------------------------------------------------ */
static float *alloc_matrix(size_t N)
{
    float *p = (float *)malloc(N * N * sizeof(float));
    if (p == NULL) {
        fprintf(stderr, "Loi: khong cap phat duoc %.1f MB\n", N * N * sizeof(float) / 1048576.0);
        exit(EXIT_FAILURE);
    }
    return p;
}

/* A sinh truoc, B sinh sau, gia tri thuc trong [-1, 1]. */
static void fill_inputs(float *A, float *B, size_t N, unsigned seed)
{
    srand(seed);
    for (size_t i = 0; i < N * N; i++) {
        A[i] = 2.0f * (float)rand() / (float)RAND_MAX - 1.0f;
    }
    for (size_t i = 0; i < N * N; i++) {
        B[i] = 2.0f * (float)rand() / (float)RAND_MAX - 1.0f;
    }
}

static double max_rel_err(const float *C, const float *R, size_t count)
{
    double worst = 0.0;
    for (size_t i = 0; i < count; i++) {
        double e = fabs((double)C[i] - (double)R[i]) / (fabs((double)R[i]) + 1.0);
        if (e > worst || e != e) { /* e != e: bat NaN */
            worst = e;
        }
    }
    return worst;
}

/* Ban naive la tham chieu cua cac ban khac; ban than naive duoc kiem tra
 * chon mau 1024 phan tu so voi tich vo huong tinh bang double. */
static double naive_spot_check(const float *A, const float *B, const float *C, size_t N)
{
    double worst = 0.0;
    uint64_t s = 0x9E3779B97F4A7C15ULL;
    size_t samples = N * N < 1024 ? N * N : 1024;
    for (size_t t = 0; t < samples; t++) {
        s = s * 6364136223846793005ULL + 1442695040888963407ULL;
        size_t idx = (N * N <= 1024) ? t : (size_t)((s >> 17) % (N * N));
        size_t i = idx / N, j = idx % N;
        double ref = 0.0;
        for (size_t k = 0; k < N; k++) {
            ref += (double)A[i * N + k] * (double)B[k * N + j];
        }
        double e = fabs((double)C[idx] - ref) / (fabs(ref) + 1.0);
        if (e > worst || e != e) {
            worst = e;
        }
    }
    return worst;
}

/* ------------------------------------------------------------------------ */
/* Luu dem ma tran tham chieu                                               */
/* ------------------------------------------------------------------------ */
typedef struct {
    char magic[8];
    uint64_t N;
    uint32_t seed;
    int32_t rand_max;
} ref_header;

static void make_dirs(const char *path)
{
    char buf[1024];
    size_t len = strlen(path);
    if (len == 0 || len >= sizeof buf) {
        return;
    }
    memcpy(buf, path, len + 1);
    for (size_t i = 1; i <= len; i++) {
        if (buf[i] == '/' || buf[i] == '\\' || buf[i] == '\0') {
            char c = buf[i];
            buf[i] = '\0';
#if defined(_WIN32)
            _mkdir(buf);
#else
            mkdir(buf, 0755);
#endif
            buf[i] = c;
        }
    }
}

static void ref_path(char *buf, size_t size, const char *dir, size_t N, unsigned seed)
{
    snprintf(buf, size, "%s/ref_N%llu_seed%u.bin", dir, (unsigned long long)N, seed);
}

static int load_ref(const char *dir, size_t N, unsigned seed, float *R)
{
    char path[1100];
    ref_path(path, sizeof path, dir, N, seed);
    FILE *f = fopen(path, "rb");
    if (f == NULL) {
        return 0;
    }
    ref_header h;
    int ok = fread(&h, sizeof h, 1, f) == 1 && memcmp(h.magic, "MMREF01", 8) == 0 &&
             h.N == (uint64_t)N && h.seed == seed && h.rand_max == RAND_MAX &&
             fread(R, sizeof(float), N * N, f) == N * N;
    fclose(f);
    return ok;
}

static void save_ref(const char *dir, size_t N, unsigned seed, const float *R)
{
    char path[1100];
    make_dirs(dir);
    ref_path(path, sizeof path, dir, N, seed);
    FILE *f = fopen(path, "wb");
    if (f == NULL) {
        fprintf(stderr, "Canh bao: khong ghi duoc %s (bo qua luu dem)\n", path);
        return;
    }
    ref_header h;
    memset(&h, 0, sizeof h);
    memcpy(h.magic, "MMREF01", 8);
    h.N = (uint64_t)N;
    h.seed = seed;
    h.rand_max = RAND_MAX;
    fwrite(&h, sizeof h, 1, f);
    fwrite(R, sizeof(float), N * N, f);
    fclose(f);
}

/* ------------------------------------------------------------------------ */
/* Ghi CSV                                                                   */
/* ------------------------------------------------------------------------ */
static int append_csv(const char *path, const char *impl, size_t N, double time_ms,
                      double gflops, int threads, size_t tile, int correct)
{
    /* Kiem tra file da co noi dung chua va ky tu cuoi co phai xuong dong. */
    int need_header = 1, need_newline = 0;
    FILE *r = fopen(path, "rb");
    if (r != NULL) {
        if (fseek(r, 0, SEEK_END) == 0 && ftell(r) > 0) {
            need_header = 0;
            fseek(r, -1, SEEK_END);
            need_newline = fgetc(r) != '\n';
        }
        fclose(r);
    }

    FILE *f = fopen(path, "ab"); /* nhi phan: luon ghi '\n', khong chen '\r' */
    if (f == NULL) {
        fprintf(stderr, "Loi: khong mo duoc %s de ghi\n", path);
        return 0;
    }
    if (need_newline) {
        fputc('\n', f);
    }
    if (need_header) {
        fputs("platform,impl,N,time_ms,gflops,threads,tile,correct\n", f);
    }
    fprintf(f, "cpu,%s,%llu,%.4f,%.4f,%d,%llu,%d\n", impl, (unsigned long long)N, time_ms,
            gflops, threads, (unsigned long long)tile, correct);
    fclose(f);
    return 1;
}

static int cmp_double(const void *a, const void *b)
{
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

/* ------------------------------------------------------------------------ */
/* --info: in thong tin may phuc vu file env_<ten>.json. */
static int print_info(void)
{
#if defined(__GNUC__) && (defined(__x86_64__) || defined(__i386__))
    __builtin_cpu_init();
    int avx2 = __builtin_cpu_supports("avx2") != 0;
    int fma = __builtin_cpu_supports("fma") != 0;
#else
    int avx2 = 0, fma = 0;
#endif
    printf("compiler      : gcc %s\n", __VERSION__);
    printf("omp_threads   : %d (omp_get_max_threads, theo OMP_NUM_THREADS)\n", omp_get_max_threads());
    printf("omp_procs     : %d (so luong logic)\n", omp_get_num_procs());
    printf("avx2          : %s\n", avx2 ? "co" : "KHONG");
    printf("fma           : %s\n", fma ? "co" : "KHONG");
#if defined(__OPTIMIZE__)
    printf("optimize      : bat\n");
#endif
#if defined(BENCH_NOVEC)
    printf("build         : NOVEC (-fno-tree-vectorize)\n");
#endif
    return EXIT_SUCCESS;
}

int main(int argc, char **argv)
{
    if (argc == 2 && strcmp(argv[1], "--info") == 0) {
        return print_info();
    }
    options o;
    if (!parse_args(argc, argv, &o)) {
        usage(argv[0]);
        return EXIT_FAILURE;
    }

    const size_t N = o.N;
    const size_t tile_eff = o.impl->uses_tile ? ((o.tile == 0 || o.tile > N) ? N : o.tile) : 0;
    const int threads = o.impl->uses_threads ? omp_get_max_threads() : 1;

    float *A = alloc_matrix(N);
    float *B = alloc_matrix(N);
    float *C = alloc_matrix(N);
    fill_inputs(A, B, N, o.seed);

    /* 1. Chay nong + uoc luong thoi gian mot lan chay. */
    double t0 = now_ms();
    run_impl(o.impl->id, A, B, C, N, o.tile);
    double t_warm = now_ms() - t0;

    long inner = 1;
    if (o.min_ms > 0 && t_warm < o.min_ms) {
        double est = t_warm > 1e-4 ? t_warm : 1e-4;
        inner = (long)ceil(o.min_ms / est);
        if (inner > MAX_INNER) {
            inner = MAX_INNER;
        }
    }

    /* 2. Do repeats mau, moi mau = trung binh cua inner lan goi lien tiep. */
    double *samples = (double *)malloc((size_t)o.repeats * sizeof(double));
    if (samples == NULL) {
        return EXIT_FAILURE;
    }
    for (int r = 0; r < o.repeats; r++) {
        t0 = now_ms();
        for (long q = 0; q < inner; q++) {
            run_impl(o.impl->id, A, B, C, N, o.tile);
        }
        samples[r] = (now_ms() - t0) / (double)inner;
    }
    qsort(samples, (size_t)o.repeats, sizeof(double), cmp_double);
    double median = (o.repeats % 2)
                        ? samples[o.repeats / 2]
                        : 0.5 * (samples[o.repeats / 2 - 1] + samples[o.repeats / 2]);
    double tmin = samples[0], tmax = samples[o.repeats - 1];
    double gflops = 2.0 * (double)N * (double)N * (double)N / (median * 1.0e6);

    /* 3. Kiem tra dung dan (C dang chua ket qua cua lan goi cuoi). */
    int correct = 1;
    double err = 0.0;
    const char *err_note = "khong kiem tra";
    if (o.check) {
        if (o.impl->id == IMPL_NAIVE) {
            err = naive_spot_check(A, B, C, N);
            err_note = "so voi double (chon mau)";
            save_ref(o.ref_dir, N, o.seed, C); /* tan dung ket qua naive lam tham chieu */
        } else {
            float *R = alloc_matrix(N);
            if (load_ref(o.ref_dir, N, o.seed, R)) {
                err_note = "so voi naive (da luu dem)";
            } else {
                fprintf(stderr, "Dang tinh ma tran tham chieu bang naive cho N = %llu...\n",
                        (unsigned long long)N);
                matmul_naive(A, B, R, N);
                save_ref(o.ref_dir, N, o.seed, R);
                err_note = "so voi naive";
            }
            err = max_rel_err(C, R, N * N);
            free(R);
        }
        correct = (err <= TOLERANCE) ? 1 : 0;
    }

    printf("[cpu] impl=%-6s N=%-5llu tile=%-4llu threads=%-2d | median %10.4f ms "
           "(min %.4f, max %.4f, %d mau x %ld lan) | %8.3f GFLOPS | sai so %.2e %s -> correct=%d\n",
           o.impl->name, (unsigned long long)N, (unsigned long long)tile_eff, threads, median, tmin,
           tmax, o.repeats, inner, gflops, err, err_note, correct);
    if (tmin > 0 && (tmax - tmin) / median > 0.2) {
        printf("      Luu y: min/max lech > 20%% so voi trung vi, may co the dang bi nhieu.\n");
    }

    int status = EXIT_SUCCESS;
    if (o.out != NULL) {
        if (!append_csv(o.out, o.impl->name, N, median, gflops, threads, tile_eff, correct)) {
            status = EXIT_FAILURE;
        }
    }
    if (!correct) {
        fprintf(stderr, "CANH BAO: ket qua SAI (sai so %.2e > %.0e)\n", err, TOLERANCE);
        status = 2;
    }

    free(samples);
    free(A);
    free(B);
    free(C);
    return status;
}
