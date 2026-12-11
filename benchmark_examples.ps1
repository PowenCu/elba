#!/usr/bin/env powershell
# Benchmark runner for Elba - measures execution time of examples

param(
    [String]$Filter = "*.elba",
    [Switch]$Verbose,
    [Switch]$Backends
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
if ($Backends) {
    Write-Host "Elba Backend-Comparison Benchmark" -ForegroundColor Cyan
} else {
    Write-Host "Elba Default-Interpreter Benchmark" -ForegroundColor Cyan
}
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Testing $($exampleFiles.Count) example file(s)" -ForegroundColor Green
Write-Host ""

function Invoke-Timed {
    param([String]$Command, [String[]]$Arguments)

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $output = @(& $Command @Arguments 2>&1 | ForEach-Object {
            if ($_ -is [Management.Automation.ErrorRecord]) {
                $_.Exception.Message
            } else {
                $_.ToString()
            }
        })
        $sw.Stop()
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
    [pscustomobject]@{
        ExitCode = $exitCode
        Output = $output
        Milliseconds = $sw.ElapsedMilliseconds
    }
}

function Measure-Backend {
    param([String]$Command, [String[]]$Arguments, [String[]]$ExpectedOutput)

    $times = @()
    $output = $null
    for ($i = 0; $i -lt 3; $i++) {
        $run = Invoke-Timed $Command $Arguments
        if ($run.ExitCode -ne 0) {
            throw "Program exited with code $($run.ExitCode)"
        }
        if ($null -ne $ExpectedOutput -and (($ExpectedOutput -join "`n") -cne ($run.Output -join "`n"))) {
            throw "Output differs from AST backend"
        }
        $output = $run.Output
        $times += $run.Milliseconds
    }
    [pscustomobject]@{
        Average = ($times | Measure-Object -Average).Average
        Output = $output
    }
}

$totalTime = 0
$results = @()
$failed = 0
$workDir = $null
if ($Backends) {
    $workDir = Join-Path ([IO.Path]::GetTempPath()) ("elba-benchmark-" + [Guid]::NewGuid().ToString("N"))
    New-Item -ItemType Directory -Path $workDir | Out-Null
}

try {
    foreach ($file in $exampleFiles) {
        $name = $file.Name
        Write-Host -NoNewline "Benchmarking $name ... "

        try {
            if ($Backends) {
                $ast = Measure-Backend $elbaExe @("--no-bindings", $file.FullName) $null
                $ir = Measure-Backend $elbaExe @("--compile", "--run-ir", "--no-bindings", $file.FullName) $ast.Output

                $cBase = Join-Path $workDir ($file.BaseName + "-c")
                $cCompile = Invoke-Timed $elbaExe @("--compile", "--compile-c", "--no-bindings", "-o", $cBase, $file.FullName)
                $cExe = $cBase + $exeSuffix
                if ($cCompile.ExitCode -ne 0 -or !(Test-Path -LiteralPath $cExe)) {
                    throw "C compile failed"
                }
                $cRun = Measure-Backend $cExe @() $ast.Output

                $llvmBase = Join-Path $workDir ($file.BaseName + "-llvm")
                $llvmCompile = Invoke-Timed $elbaExe @("--compile", "--compile-llvm", "--no-bindings", "-o", $llvmBase, $file.FullName)
                $llvmExe = $llvmBase + $exeSuffix
                if ($llvmCompile.ExitCode -ne 0 -or !(Test-Path -LiteralPath $llvmExe)) {
                    throw "LLVM compile failed"
                }
                $llvmRun = Measure-Backend $llvmExe @() $ast.Output

                $rowTime = $ast.Average + $ir.Average + $cRun.Average + $llvmRun.Average
                $totalTime += $rowTime
                Write-Host "AST $([Math]::Round($ast.Average, 2))ms | IR $([Math]::Round($ir.Average, 2))ms | C $([Math]::Round($cRun.Average, 2))ms | LLVM $([Math]::Round($llvmRun.Average, 2))ms" -ForegroundColor Green
                $results += @{
                    Name = $name
                    Ast = $ast.Average
                    Ir = $ir.Average
                    C = $cRun.Average
                    Llvm = $llvmRun.Average
                }
            } else {
                $run = Measure-Backend $elbaExe @($file.FullName) $null
                $totalTime += $run.Average
                Write-Host "$([Math]::Round($run.Average, 2))ms" -ForegroundColor Green
                $results += @{
                    Name = $name
                    Time = $run.Average
                }
            }
        } catch {
            Write-Host "ERROR" -ForegroundColor Red
            $failed++
            if ($Verbose) {
                Write-Host "  $($_.Exception.Message)" -ForegroundColor DarkRed
            }
        }
    }
} finally {
    if ($workDir) {
        $resolvedWorkDir = [IO.Path]::GetFullPath($workDir)
        $resolvedTempDir = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
        if ($resolvedWorkDir.StartsWith($resolvedTempDir, [StringComparison]::OrdinalIgnoreCase)) {
            Remove-Item -LiteralPath $resolvedWorkDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Benchmark Results (avg of 3 runs):" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan

if ($Backends) {
    $results | Sort-Object Ast -Descending | ForEach-Object {
        Write-Host "$($_.Name): AST $([Math]::Round($_.Ast, 2))ms | IR $([Math]::Round($_.Ir, 2))ms | C $([Math]::Round($_.C, 2))ms | LLVM $([Math]::Round($_.Llvm, 2))ms" -ForegroundColor Green
    }
} else {
    # Sort by time (slowest first)
    $results | Sort-Object Time -Descending | ForEach-Object {
        Write-Host "$($_.Name): $([Math]::Round($_.Time, 2))ms" -ForegroundColor Green
    }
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
