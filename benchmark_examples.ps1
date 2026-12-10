#!/usr/bin/env powershell
# Benchmark runner for Elba - measures execution time of examples

param(
    [String]$Filter = "*.elba",
    [Switch]$Verbose
)

$examplesDir = Join-Path $PSScriptRoot "examples"
$exeSuffix = if ($env:OS -eq "Windows_NT") { ".exe" } else { "" }
$elbaExe = Join-Path $PSScriptRoot "zig-out/bin/elba$exeSuffix"

# Check if elba executable exists
if (!(Test-Path $elbaExe)) {
    Write-Host "Error: Elba executable not found at $elbaExe" -ForegroundColor Red
    exit 1
}

# Verify the executable actually starts (matches the other test scripts)
& $elbaExe --version 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Elba executable failed to start (exit code $LASTEXITCODE)." -ForegroundColor Red
    Write-Host "Rebuild with 'zig build' and ensure the LLVM runtime libraries are available." -ForegroundColor Yellow
    exit 1
}

# Get all example files
$exampleFiles = Get-ChildItem $examplesDir -Filter $Filter -Recurse | Where-Object { $_.Name -ne ".*" }

if ($exampleFiles.Count -eq 0) {
    Write-Host "No example files found matching pattern $Filter in $examplesDir" -ForegroundColor Yellow
    exit 1
}

Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Elba Default-Interpreter Benchmark" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Testing $($exampleFiles.Count) example file(s)" -ForegroundColor Green
Write-Host ""

$totalTime = 0
$results = @()
$failed = 0

foreach ($file in $exampleFiles) {
    $name = $file.Name
    Write-Host -NoNewline "Benchmarking $name ... "
    
    try {
        # Measure execution time (3 runs, take average)
        $times = @()
        for ($i = 0; $i -lt 3; $i++) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            & $elbaExe $file.FullName 2>&1 | Out-Null
            $sw.Stop()
            if ($LASTEXITCODE -ne 0) {
                throw "Program exited with code $LASTEXITCODE"
            }
            $times += $sw.ElapsedMilliseconds
        }
        
        $avgTime = ($times | Measure-Object -Average).Average
        $totalTime += $avgTime
        
        Write-Host "$([Math]::Round($avgTime, 2))ms" -ForegroundColor Green
        $results += @{
            Name = $name
            Time = $avgTime
        }
    } catch {
        Write-Host "ERROR" -ForegroundColor Red
        $failed++
        if ($Verbose) {
            Write-Host "  $($_.Exception.Message)" -ForegroundColor DarkRed
        }
    }
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Benchmark Results (avg of 3 runs):" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan

# Sort by time (slowest first)
$results | Sort-Object Time -Descending | ForEach-Object {
    Write-Host "$($_.Name): $([Math]::Round($_.Time, 2))ms" -ForegroundColor Green
}

Write-Host ""
Write-Host "Total time: $([Math]::Round($totalTime, 2))ms" -ForegroundColor Cyan
if ($results.Count -gt 0) {
    Write-Host "Average time: $([Math]::Round($totalTime / $results.Count, 2))ms" -ForegroundColor Cyan
}
if ($failed -gt 0) {
    Write-Host "$failed example(s) failed during benchmarking." -ForegroundColor Red
    exit 1
}
