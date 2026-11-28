<#
.SYNOPSIS
    Self-test suite for tools/guard.ps1 using -Files (never modifies real project files).
.DESCRIPTION
    Tests all 5 Fence Round cases:
    (1) A file outside the allowlist is blocked.
    (2) A file inside the allowlist is allowed.
    (3) A protected file without GUARD_TOOLING is blocked.
    (4) REPORT.md is always allowed.
    (5) With no allowlist file only the old behaviour applies.
#>

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$guardScript = Join-Path $scriptDir "guard.ps1"

$tempDir = "D:\dev\temp"
if (!(Test-Path $tempDir)) {
    New-Item -ItemType Directory -Path $tempDir -Force | Out-Null
}

$tempAllowlist = Join-Path $tempDir ("guard_selftest_allowlist_" + [guid]::NewGuid().ToString("N") + ".txt")
$missingAllowlist = Join-Path $tempDir ("guard_selftest_missing_" + [guid]::NewGuid().ToString("N") + ".txt")

# Save original env vars
$origGuardTooling = $env:GUARD_TOOLING
$origFrozenUnlock = $env:FROZEN_UNLOCK

$passed = 0
$failed = 0

function Invoke-GuardCase {
    param(
        [string]$Name,
        [string[]]$Files,
        [string]$AllowlistPath,
        [string]$GuardTooling = "",
        [string]$FrozenUnlock = "",
        [int]$ExpectedExitCode
    )

    $env:GUARD_TOOLING = $GuardTooling
    $env:FROZEN_UNLOCK = $FrozenUnlock

    Write-Host "=== CASE: $Name ===" -ForegroundColor Cyan
    & powershell -NoProfile -ExecutionPolicy Bypass -File $guardScript -Files $Files -AllowlistPath $AllowlistPath
    $actual = $LASTEXITCODE

    if ($actual -eq $ExpectedExitCode) {
        Write-Host "[PASS] $Name (exit code: $actual)" -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host "[FAIL] $Name (expected exit code $ExpectedExitCode, got $actual)" -ForegroundColor Red
        $script:failed++
    }
    Write-Host ""
}

try {
    @"
# Temporary self-test allowlist
lib/widgets/**
lib/screens/today_screen.dart
"@ | Set-Content -Path $tempAllowlist -Encoding UTF8

    # Case (1): A file outside the allowlist is blocked
    Invoke-GuardCase `
        -Name "(1) File outside allowlist is blocked" `
        -Files @("lib/services/unlisted_file.dart") `
        -AllowlistPath $tempAllowlist `
        -ExpectedExitCode 1

    # Case (2): A file inside the allowlist is allowed
    Invoke-GuardCase `
        -Name "(2) File inside allowlist is allowed" `
        -Files @("lib/widgets/new_custom_widget.dart") `
        -AllowlistPath $tempAllowlist `
        -ExpectedExitCode 0

    # Case (3): A protected file without GUARD_TOOLING is blocked
    Invoke-GuardCase `
        -Name "(3) Protected file without GUARD_TOOLING is blocked" `
        -Files @("tools/guard.ps1") `
        -AllowlistPath $tempAllowlist `
        -GuardTooling "" `
        -ExpectedExitCode 1

    # Case (4): REPORT.md is always allowed
    Invoke-GuardCase `
        -Name "(4) REPORT.md is always allowed" `
        -Files @("REPORT.md") `
        -AllowlistPath $tempAllowlist `
        -ExpectedExitCode 0

    # Case (5): With no allowlist file only the old behaviour applies
    Invoke-GuardCase `
        -Name "(5a) No allowlist: unfrozen/new file is allowed by old behaviour" `
        -Files @("lib/services/new_helper.dart") `
        -AllowlistPath $missingAllowlist `
        -ExpectedExitCode 0

    Invoke-GuardCase `
        -Name "(5b) No allowlist: STRICT file is still blocked by old behaviour" `
        -Files @("lib/services/auth_service.dart") `
        -AllowlistPath $missingAllowlist `
        -ExpectedExitCode 1

    Write-Host "Self-test summary: $passed passed, $failed failed." -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
    if ($failed -gt 0) {
        exit 1
    }
    exit 0
}
finally {
    if (Test-Path $tempAllowlist) {
        Remove-Item $tempAllowlist -Force -ErrorAction SilentlyContinue
    }
    $env:GUARD_TOOLING = $origGuardTooling
    $env:FROZEN_UNLOCK = $origFrozenUnlock
}

