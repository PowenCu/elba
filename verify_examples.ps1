# Verify every example against the AST interpreter and compiled backends.

param(
    [Switch]$SkipNative,
    [String]$Filter = "*.elba"
)

$ErrorActionPreference = "Stop"
$exeSuffix = if ($env:OS -eq "Windows_NT") { ".exe" } else { "" }
$elbaExe = Join-Path $PSScriptRoot "zig-out/bin/elba$exeSuffix"
$examplesDir = Join-Path $PSScriptRoot "examples"

if (!(Test-Path -LiteralPath $elbaExe)) {
    Write-Host "Elba executable not found. Run 'zig build' first." -ForegroundColor Red
    exit 1
}

$workDir = Join-Path ([IO.Path]::GetTempPath()) ("elba-example-verification-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $workDir | Out-Null

function Invoke-Captured {
    param([String]$Command, [String[]]$Arguments, [String]$StdinText = "")

    # Elba currently writes program output through stderr. Windows PowerShell
    # wraps native stderr records and would stop here under the script-wide
    # ErrorActionPreference, so capture native output in Continue mode.
    # Always pipe stdin (empty by default) so read_line() sees EOF instead
    # of inheriting an interactive terminal.
    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $output = @($StdinText | & $Command @Arguments 2>&1 | ForEach-Object {
            if ($_ -is [Management.Automation.ErrorRecord]) {
                $_.Exception.Message
            } else {
                $_.ToString()
            }
        })
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $previousErrorAction
    }
    [pscustomobject]@{
        ExitCode = $exitCode
        Output = $output
    }
}

# Optional per-example inputs next to a .elba file:
#   <name>.stdin    - text piped to the program's stdin
#   <name>.args     - whitespace-separated program arguments
#   <name>.exitcode - expected exit code (default 0)
function Get-ProgramInput {
    param([String]$BasePath)

    $stdinText = ""
    $stdinFile = "$BasePath.stdin"
    if (Test-Path -LiteralPath $stdinFile) {
        $stdinText = Get-Content -LiteralPath $stdinFile -Raw
    }

    $progArgs = @()
    $argsFile = "$BasePath.args"
    if (Test-Path -LiteralPath $argsFile) {
        $progArgs = @((Get-Content -LiteralPath $argsFile -Raw) -split '\s+' | Where-Object { $_ -ne "" })
    }

    $expectedExit = 0
    $exitFile = "$BasePath.exitcode"
    if (Test-Path -LiteralPath $exitFile) {
        $expectedExit = [int](Get-Content -LiteralPath $exitFile -Raw).Trim()
    }

    return @{
        StdinText = $stdinText
        Args = $progArgs
        ExitCode = $expectedExit
    }
}

function Test-SameOutput {
    param([String[]]$Expected, [String[]]$Actual)
    return (($Expected -join "`n") -ceq ($Actual -join "`n"))
}

$startup = Invoke-Captured $elbaExe @("--version")
if ($startup.ExitCode -ne 0) {
    Write-Host "Elba executable failed to start (exit code $($startup.ExitCode)). Rebuild with 'zig build' and check LLVM runtime libraries." -ForegroundColor Red
    $startup.Output | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkGray }
    exit 1
}

$failed = 0

try {
    $examples = Get-ChildItem -LiteralPath $examplesDir -Filter $Filter -Recurse | Sort-Object Name
    if ($examples.Count -eq 0) {
        Write-Host "No example files found matching pattern $Filter in $examplesDir" -ForegroundColor Red
        exit 1
    }
    foreach ($example in $examples) {
        Write-Host -NoNewline ("{0,-28}" -f $example.Name)

        $input = Get-ProgramInput (Join-Path $example.DirectoryName $example.BaseName)
        $astArgs = @("--no-bindings", $example.FullName) + $input.Args
        $irArgs = @("--compile", "--run-ir", "--no-bindings", $example.FullName) + $input.Args

        $ast = Invoke-Captured $elbaExe $astArgs -StdinText $input.StdinText
        if ($ast.ExitCode -ne $input.ExitCode) {
            Write-Host " AST failed" -ForegroundColor Red
            $failed++
            continue
        }

        $ir = Invoke-Captured $elbaExe $irArgs -StdinText $input.StdinText
        if ($ir.ExitCode -ne $input.ExitCode -or !(Test-SameOutput -Expected $ast.Output -Actual $ir.Output)) {
            Write-Host " IR differs" -ForegroundColor Red
            $failed++
            continue
        }

        if ($SkipNative) {
            Write-Host " AST/IR OK" -ForegroundColor Green
            continue
        }

        $cBase = Join-Path $workDir ($example.BaseName + "-c")
        $cCompile = Invoke-Captured $elbaExe @("--compile", "--compile-c", "--no-bindings", "-o", $cBase, $example.FullName)
        $cExe = $cBase + $exeSuffix
        if ($cCompile.ExitCode -ne 0 -or !(Test-Path -LiteralPath $cExe)) {
            Write-Host " C compile failed" -ForegroundColor Red
            $failed++
            continue
        }
        $cRun = Invoke-Captured $cExe $input.Args -StdinText $input.StdinText
        if ($cRun.ExitCode -ne $input.ExitCode -or !(Test-SameOutput -Expected $ast.Output -Actual $cRun.Output)) {
            Write-Host " C differs" -ForegroundColor Red
            $failed++
            continue
        }

        $llvmBase = Join-Path $workDir ($example.BaseName + "-llvm")
        $llvmCompile = Invoke-Captured $elbaExe @("--compile", "--compile-llvm", "--no-bindings", "-o", $llvmBase, $example.FullName)
        $llvmExe = $llvmBase + $exeSuffix
        if ($llvmCompile.ExitCode -ne 0 -or !(Test-Path -LiteralPath $llvmExe)) {
            Write-Host " LLVM compile failed" -ForegroundColor Red
            $failed++
            continue
        }
        $llvmRun = Invoke-Captured $llvmExe $input.Args -StdinText $input.StdinText
        if ($llvmRun.ExitCode -ne $input.ExitCode -or !(Test-SameOutput -Expected $ast.Output -Actual $llvmRun.Output)) {
            Write-Host " LLVM differs" -ForegroundColor Red
            $failed++
            continue
        }

        Write-Host " AST/IR/C/LLVM OK" -ForegroundColor Green
    }
} finally {
    $resolvedWorkDir = [IO.Path]::GetFullPath($workDir)
    $resolvedTempDir = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if ($resolvedWorkDir.StartsWith($resolvedTempDir, [StringComparison]::OrdinalIgnoreCase)) {
        Remove-Item -LiteralPath $resolvedWorkDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failed -gt 0) {
    Write-Host "$failed example(s) failed verification." -ForegroundColor Red
    exit 1
}

Write-Host "All examples produced identical output." -ForegroundColor Green
