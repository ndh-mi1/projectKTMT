<#
 collect_env.ps1 - Ghi cau hinh may ra results\env_<ten>.json (Windows).
 Chay trong thu muc cpu:  .\tools\collect_env.ps1 -Owner nam
 Can bien dich truoc (make hoac .\run_bench.ps1 -Task build) de lay thong tin AVX2/FMA.
#>
param([string]$Owner = 'nam')
$ErrorActionPreference = 'Stop'
$cpuDir = Split-Path $PSScriptRoot -Parent
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$cs = Get-CimInstance Win32_ComputerSystem
$os = Get-CimInstance Win32_OperatingSystem
$gcc = ''
try { $gcc = (& gcc --version 2>$null | Select-Object -First 1) } catch { $gcc = 'khong tim thay gcc' }
$avx2 = 'chua biet'
$bench = Join-Path $cpuDir 'bin\bench_cpu.exe'
if (Test-Path $bench) {
    $line = & $bench --info | Where-Object { $_ -match '^avx2' }
    if ($line) { $avx2 = ($line -split ':', 2)[1].Trim() }
}
$info = [ordered]@{
    owner       = $Owner
    cpu         = $cpu.Name.Trim()
    cores       = [int]$cpu.NumberOfCores
    threads     = [int]$cpu.NumberOfLogicalProcessors
    l2_cache_kb = [int]$cpu.L2CacheSize
    l3_cache_kb = [int]$cpu.L3CacheSize
    max_clock_mhz = [int]$cpu.MaxClockSpeed
    avx2        = $avx2
    ram_gb      = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
    os          = "$($os.Caption) $($os.Version)"
    compiler    = "$gcc -O3 -std=c11 -fopenmp"
    date        = (Get-Date -Format 'yyyy-MM-dd')
}
$json = $info | ConvertTo-Json
$out = Join-Path $cpuDir "..\results\env_$Owner.json"
[System.IO.File]::WriteAllText($out, $json, (New-Object System.Text.UTF8Encoding $false))
Write-Host "Da ghi $out"
Write-Host $json
