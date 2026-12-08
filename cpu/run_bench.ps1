<#
 run_bench.ps1 - Bien dich va chay do module CPU tren Windows KHONG can make.
 Nguoi phu trach: Trinh Nhat Nam (P1). Xem HUONG-DAN-CHAY.md.

 Vi du (mo PowerShell trong thu muc cpu):
   .\run_bench.ps1 -Task test
   .\run_bench.ps1 -Task bench                 # Nam: naive + tiled -> ..\results\cpu_bench.csv
   .\run_bench.ps1 -Task bench-opt -Threads 12 # Khuong: openmp + simd -> ..\results\cpu_opt_bench.csv
   .\run_bench.ps1 -Task tile-sweep
 Neu bi chan chay script: Set-ExecutionPolicy -Scope Process Bypass
#>
param(
    [ValidateSet('build', 'info', 'test', 'bench', 'bench-opt', 'bench-novec', 'bench-all', 'tile-sweep', 'thread-sweep')]
    [string]$Task = 'bench',
    [int[]]$Ns = @(64, 128, 256, 512, 1024, 2048),
    [int]$Tile = 32,
    [int[]]$Tiles = @(16, 32, 64, 128),
    [int]$Repeats = 5,
    [int]$Threads = [Environment]::ProcessorCount,
    [int[]]$ThreadList = @()
)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$Results = Join-Path $PSScriptRoot '..\results'
$Bin = Join-Path $PSScriptRoot 'bin\bench_cpu.exe'
$BinNovec = Join-Path $PSScriptRoot 'bin\bench_cpu_novec.exe'
if ($ThreadList.Count -eq 0) { $ThreadList = @(1, 2, 4, 8, $Threads) | Sort-Object -Unique }

function Build-Bench([string]$Out, [string[]]$Extra) {
    New-Item -ItemType Directory -Force -Path 'bin' | Out-Null
    $src = Get-ChildItem -Path 'src' -Filter '*.c' | ForEach-Object { $_.FullName }
    $gccArgs = @('-O3', '-std=c11', '-Wall', '-Wextra', '-Iinclude', '-fopenmp') + $Extra + @('-o', $Out) + $src + @('-lm')
    Write-Host "gcc $($gccArgs -join ' ')"
    & gcc @gccArgs
    if ($LASTEXITCODE -ne 0) { throw 'Bien dich that bai' }
}

function Invoke-Bench([string]$Exe, [int]$NumThreads, [string[]]$BenchArgs) {
    # Moi so luong la mot lan chay chuong trinh rieng (thong nhat voi Khuong).
    $env:OMP_NUM_THREADS = "$NumThreads"
    & $Exe @BenchArgs
    if ($LASTEXITCODE -ne 0) { throw "Lenh that bai (ma $LASTEXITCODE): $Exe $($BenchArgs -join ' ')" }
}

function Get-OutPath([string]$Name) { return (Join-Path $Results $Name) }

Build-Bench $Bin @()

switch ($Task) {
    'build' { }
    'info' { Invoke-Bench $Bin $Threads @('--info') }
    'test' {
        foreach ($n in @(64, 100, 129, 256)) {
            foreach ($impl in @('naive', 'tiled')) {
                Invoke-Bench $Bin 1 @('--impl', $impl, '--N', "$n", '--tile', "$Tile", '--repeats', '3', '--min-ms', '5')
            }
            foreach ($impl in @('openmp', 'simd')) {
                Invoke-Bench $Bin $Threads @('--impl', $impl, '--N', "$n", '--tile', "$Tile", '--repeats', '3', '--min-ms', '5')
            }
        }
        Write-Host '==> test OK: moi dong deu phai co correct=1'
    }
    { $_ -in @('bench', 'bench-all') } {
        $out = Get-OutPath 'cpu_bench.csv'
        foreach ($n in $Ns) {
            Invoke-Bench $Bin 1 @('--impl', 'naive', '--N', "$n", '--repeats', "$Repeats", '--out', $out)
            Invoke-Bench $Bin 1 @('--impl', 'tiled', '--N', "$n", '--tile', "$Tile", '--repeats', "$Repeats", '--out', $out)
        }
    }
    { $_ -in @('bench-opt', 'bench-all') } {
        $out = Get-OutPath 'cpu_opt_bench.csv'
        foreach ($n in $Ns) {
            foreach ($impl in @('openmp', 'simd')) {
                Invoke-Bench $Bin $Threads @('--impl', $impl, '--N', "$n", '--tile', "$Tile", '--repeats', "$Repeats", '--out', $out)
            }
        }
    }
    { $_ -in @('bench-novec', 'bench-all') } {
        Build-Bench $BinNovec @('-fno-tree-vectorize', '-DBENCH_NOVEC')
        $out = Get-OutPath 'cpu_novec_bench.csv'
        foreach ($n in $Ns) {
            Invoke-Bench $BinNovec 1 @('--impl', 'naive', '--N', "$n", '--repeats', "$Repeats", '--out', $out)
            Invoke-Bench $BinNovec 1 @('--impl', 'tiled', '--N', "$n", '--tile', "$Tile", '--repeats', "$Repeats", '--out', $out)
            Invoke-Bench $BinNovec $Threads @('--impl', 'openmp', '--N', "$n", '--tile', "$Tile", '--repeats', "$Repeats", '--out', $out)
        }
    }
    'tile-sweep' {
        $out = Get-OutPath 'cpu_tile_sweep.csv'
        foreach ($n in $Ns) {
            foreach ($t in $Tiles) {
                Invoke-Bench $Bin 1 @('--impl', 'tiled', '--N', "$n", '--tile', "$t", '--repeats', "$Repeats", '--out', $out)
            }
        }
    }
    'thread-sweep' {
        $out = Get-OutPath 'cpu_thread_sweep.csv'
        foreach ($n in $Ns) {
            foreach ($t in $ThreadList) {
                foreach ($impl in @('openmp', 'simd')) {
                    Invoke-Bench $Bin $t @('--impl', $impl, '--N', "$n", '--tile', "$Tile", '--repeats', "$Repeats", '--out', $out)
                }
            }
        }
    }
}
