# Makefile - Module CPU (Nhom 15, MI4344). Nguoi phu trach: Trinh Nhat Nam (P1).
# Dung duoc tren Linux va Windows (MSYS2 / Git Bash co make + gcc MinGW-w64).
# Xem huong dan day du trong HUONG-DAN-CHAY.md.

CC      ?= gcc
ifeq ($(origin CC),default)
CC      := gcc
endif
CFLAGS  ?= -O3 -std=c11 -Wall -Wextra
CFLAGS  += -Iinclude -fopenmp
LDLIBS  := -lm

SRC     := $(wildcard src/*.c)
BIN     := bin/bench_cpu
BIN_NV  := bin/bench_cpu_novec
RESULTS := ../results

# ---- Tham so do (ghi de tren dong lenh: make bench TILE=64 REPEATS=7) ----
NS          ?= 64 128 256 512 1024 2048
TILE        ?= 32
TILES       ?= 16 32 64 128
REPEATS     ?= 5
THREADS     ?= $(shell nproc 2>/dev/null || echo 4)
THREAD_LIST ?= 1 2 4 8 $(THREADS)
RUN         := ./$(BIN)

.PHONY: all test bench bench-opt bench-novec tile-sweep thread-sweep bench-all info clean clean-ref help

all: $(BIN)

$(BIN): $(SRC) include/matmul.h
	@mkdir -p bin
	$(CC) $(CFLAGS) -o $@ $(SRC) $(LDLIBS)

# Ban phu: tat tu dong vector hoa cua gcc de tach rieng tac dong cua cache.
# (matmul_simd dung intrinsic AVX2 nen van la vector; chi naive/tiled/openmp bi anh huong.)
$(BIN_NV): $(SRC) include/matmul.h
	@mkdir -p bin
	$(CC) $(CFLAGS) -fno-tree-vectorize -DBENCH_NOVEC -o $@ $(SRC) $(LDLIBS)

help:
	@echo "make              bien dich ra $(BIN)"
	@echo "make test         kiem tra nhanh dung dan 4 impl (khong ghi vao results/)"
	@echo "make bench        Nam:    naive + tiled (TILE=$(TILE))          -> $(RESULTS)/cpu_bench.csv"
	@echo "make bench-opt    Khuong: openmp + simd (THREADS=$(THREADS)) -> $(RESULTS)/cpu_opt_bench.csv"
	@echo "make tile-sweep   quet TILES=$(TILES) cho tiled              -> $(RESULTS)/cpu_tile_sweep.csv"
	@echo "make thread-sweep quet THREAD_LIST=$(THREAD_LIST)            -> $(RESULTS)/cpu_thread_sweep.csv"
	@echo "make bench-novec  naive/tiled/openmp KHONG tu vector hoa     -> $(RESULTS)/cpu_novec_bench.csv"
	@echo "make bench-all    bench + bench-opt + bench-novec tren cung mot may"
	@echo "make info         in AVX2/FMA, so luong, phien ban gcc"
	@echo "make clean        xoa bin/ (ke ca ma tran tham chieu luu dem)"

# Kiem tra nhanh: N nho, ca N khong chia het cho tile (100, 129) de thu bien khoi.
test: $(BIN)
	@set -e; for n in 64 100 129 256; do \
	  for impl in naive tiled; do OMP_NUM_THREADS=1 $(RUN) --impl $$impl --N $$n --tile $(TILE) --repeats 3 --min-ms 5; done; \
	  for impl in openmp simd; do OMP_NUM_THREADS=$(THREADS) $(RUN) --impl $$impl --N $$n --tile $(TILE) --repeats 3 --min-ms 5; done; \
	done
	@echo "==> test OK: moi dong deu phai co correct=1"

# Nam: CPU nen. Chay naive truoc de luu dem ma tran tham chieu cho cac impl sau.
bench: $(BIN)
	@set -e; for n in $(NS); do \
	  OMP_NUM_THREADS=1 $(RUN) --impl naive --N $$n --repeats $(REPEATS) --out $(RESULTS)/cpu_bench.csv; \
	  OMP_NUM_THREADS=1 $(RUN) --impl tiled --N $$n --tile $(TILE) --repeats $(REPEATS) --out $(RESULTS)/cpu_bench.csv; \
	done

# Khuong: CPU toi uu. Moi so luong la mot lan chay chuong trinh rieng (OMP_NUM_THREADS).
bench-opt: $(BIN)
	@set -e; for n in $(NS); do \
	  for impl in openmp simd; do \
	    OMP_NUM_THREADS=$(THREADS) $(RUN) --impl $$impl --N $$n --tile $(TILE) --repeats $(REPEATS) --out $(RESULTS)/cpu_opt_bench.csv; \
	  done; \
	done

bench-all: bench bench-opt bench-novec

# Ablation phu: cung naive/tiled/openmp nhung tat auto-vectorize (ghi ra file RIENG).
bench-novec: $(BIN_NV)
	@set -e; for n in $(NS); do \
	  OMP_NUM_THREADS=1 ./$(BIN_NV) --impl naive --N $$n --repeats $(REPEATS) --ref-dir bin/ref --out $(RESULTS)/cpu_novec_bench.csv; \
	  OMP_NUM_THREADS=1 ./$(BIN_NV) --impl tiled --N $$n --tile $(TILE) --repeats $(REPEATS) --ref-dir bin/ref --out $(RESULTS)/cpu_novec_bench.csv; \
	  OMP_NUM_THREADS=$(THREADS) ./$(BIN_NV) --impl openmp --N $$n --tile $(TILE) --repeats $(REPEATS) --ref-dir bin/ref --out $(RESULTS)/cpu_novec_bench.csv; \
	done

info: $(BIN)
	@OMP_NUM_THREADS=$(THREADS) $(RUN) --info

# Chon TILE: ghi ra file RIENG (script ve cua Cuong gop theo impl + N, khong tach theo tile).
tile-sweep: $(BIN)
	@set -e; for n in $(NS); do for t in $(TILES); do \
	  OMP_NUM_THREADS=1 $(RUN) --impl tiled --N $$n --tile $$t --repeats $(REPEATS) --out $(RESULTS)/cpu_tile_sweep.csv; \
	done; done

# Do kha nang mo rong theo so luong: cung ghi ra file RIENG.
thread-sweep: $(BIN)
	@set -e; for n in $(NS); do for t in $(THREAD_LIST); do for impl in openmp simd; do \
	  OMP_NUM_THREADS=$$t $(RUN) --impl $$impl --N $$n --tile $(TILE) --repeats $(REPEATS) --out $(RESULTS)/cpu_thread_sweep.csv; \
	done; done; done

clean:
	rm -rf bin

clean-ref:
	rm -rf bin/ref
