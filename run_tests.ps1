# Test runner for Elba programming language
# Runs all test files and reports results

param(
    [Switch]$Verbose,
    [Switch]$StopOnError,
    [String]$Filter = "*.elba"
)

$testDir = Join-Path $PSScriptRoot "tests"
$exeSuffix = if ($env:OS -eq "Windows_NT") { ".exe" } else { "" }
$elbaExe = Join-Path $PSScriptRoot "zig-out/bin/elba$exeSuffix"
$passed = 0
$expectedRejected = 0
$failed = 0
$skipped = 0
$testErrors = @()


# Check if elba executable exists
if (!(Test-Path $elbaExe)) {
    Write-Host "Error: Elba executable not found at $elbaExe" -ForegroundColor Red
    Write-Host "Please run 'zig build' first"
    exit 1
}

function Invoke-Captured {
    param([String]$Command, [String[]]$Arguments, [String]$StdinText = "")

    $previousErrorAction = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        # Always pipe stdin (empty by default) so read_line() sees EOF
        # instead of inheriting an interactive terminal.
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

# Optional per-test inputs next to a .elba file:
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

$startup = Invoke-Captured $elbaExe @("--version")
if ($startup.ExitCode -ne 0) {
    Write-Host "Error: Elba executable failed to start (exit code $($startup.ExitCode))." -ForegroundColor Red
    Write-Host "Rebuild with 'zig build' and ensure the LLVM runtime libraries are available." -ForegroundColor Yellow
    $startup.Output | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkGray }
    exit 1
}

# Get all test files
$testFiles = Get-ChildItem $testDir -Filter $Filter -Recurse | Where-Object { $_.Name -match '^test_.*\.elba$' -or $_.Name -match '^comprehensive_test\.elba$' }
$expectedFailureFiles = Get-ChildItem $testDir -Filter $Filter -Recurse | Where-Object { $_.Name -match '^expect_fail_.*\.elba$' }

if ($testFiles.Count -eq 0 -and $expectedFailureFiles.Count -eq 0) {
    Write-Host "No test files found matching pattern $Filter in $testDir" -ForegroundColor Yellow
    exit 1
}

Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Elba Test Suite" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Found $($testFiles.Count) positive and $($expectedFailureFiles.Count) expected-failure test file(s)" -ForegroundColor Green
Write-Host ""

foreach ($testFile in $testFiles) {
    $testName = $testFile.Name
    $relativePath = $testFile.FullName | Resolve-Path -Relative
    
    Write-Host -NoNewline "Running $testName ... "
    
    try {
        $input = Get-ProgramInput (Join-Path $testFile.DirectoryName $testFile.BaseName)
        $astArgs = @("--no-bindings", $testFile.FullName) + $input.Args
        $irArgs = @("--compile", "--run-ir", "--no-bindings", $testFile.FullName) + $input.Args
        $ast = Invoke-Captured $elbaExe $astArgs -StdinText $input.StdinText
        $ir = if ($ast.ExitCode -eq $input.ExitCode) {
            Invoke-Captured $elbaExe $irArgs -StdinText $input.StdinText
        } else {
            $null
        }

        if ($ast.ExitCode -eq $input.ExitCode -and $ir.ExitCode -eq $input.ExitCode -and (($ast.Output -join "`n") -ceq ($ir.Output -join "`n"))) {
            Write-Host "PASSED" -ForegroundColor Green
            $passed++
            
            if ($Verbose) {
                Write-Host "  Output: $($ast.Output)" -ForegroundColor DarkGray
            }
        } else {
            Write-Host "FAILED (AST/IR mismatch or nonzero exit)" -ForegroundColor Red
            $failed++
            $testErrors += @{
                Test = $testName
                Path = $relativePath
                Output = "AST: $($ast.Output) IR: $($ir.Output)"
                ExitCode = if ($ast.ExitCode -ne 0) { $ast.ExitCode } else { $ir.ExitCode }
            }
            
            if ($StopOnError) {
                Write-Host ""
                Write-Host "Stopping on first error (use -StopOnError:$false to continue)" -ForegroundColor Yellow
                break
            }
        }
    } catch {
        Write-Host "ERROR" -ForegroundColor Red
        $failed++
        $testErrors += @{
            Test = $testName
            Path = $relativePath
            Output = $_.Exception.Message
            ExitCode = -1
        }
        
        if ($StopOnError) {
            Write-Host ""
            Write-Host "Stopping on first error" -ForegroundColor Yellow
            break
        }
    }
}

foreach ($testFile in $expectedFailureFiles) {
    $testName = $testFile.Name
    $relativePath = $testFile.FullName | Resolve-Path -Relative

    Write-Host -NoNewline "Rejecting $testName ... "

    try {
        $output = & $elbaExe $testFile.FullName 2>&1
        $exitCode = $LASTEXITCODE

        if ($exitCode -ne 0) {
            Write-Host "PASSED" -ForegroundColor Green
            $expectedRejected++

            if ($Verbose) {
                Write-Host "  Diagnostic: $output" -ForegroundColor DarkGray
            }
        } else {
            Write-Host "FAILED (program was accepted)" -ForegroundColor Red
            $failed++
            $testErrors += @{
                Test = $testName
                Path = $relativePath
                Output = $output
                ExitCode = $exitCode
            }

            if ($StopOnError) {
                Write-Host ""
                Write-Host "Stopping on first error" -ForegroundColor Yellow
                break
            }
        }
    } catch {
        Write-Host "ERROR" -ForegroundColor Red
        $failed++
        $testErrors += @{
            Test = $testName
            Path = $relativePath
            Output = $_.Exception.Message
            ExitCode = -1
        }

        if ($StopOnError) {
            Write-Host ""
            Write-Host "Stopping on first error" -ForegroundColor Yellow
            break
        }
    }
}

Write-Host ""
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Test Results:" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Passed: $passed" -ForegroundColor Green
Write-Host "Expected failures rejected: $expectedRejected" -ForegroundColor Green
Write-Host "Failed: $failed" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
Write-Host "Skipped: $skipped" -ForegroundColor Yellow

if ($testErrors.Count -gt 0) {
    Write-Host ""
    Write-Host "Failures:" -ForegroundColor Red
    foreach ($err in $testErrors) {
        Write-Host "  - $($err.Test)" -ForegroundColor Red
        if ($Verbose) {
            Write-Host "    Path: $($err.Path)"
            Write-Host "    Output: $($err.Output)"
        }
    }
}

# Exit with appropriate code
if ($failed -eq 0) {
    Write-Host ""
    Write-Host "All tests passed!" -ForegroundColor Green
    exit 0
} else {
    Write-Host ""
    Write-Host "$failed test(s) failed" -ForegroundColor Red
    exit 1
}
