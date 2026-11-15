<#
.SYNOPSIS
    Frozen files guard for Locket Note (Rule 0.13).
.DESCRIPTION
    Checks changed files against STRICT and EXTEND-ONLY lists in tools/frozen_paths.txt.
    - STRICT files can NEVER be edited in any phase.
    - EXTEND-ONLY files can only be edited if covered by $env:FROZEN_UNLOCK.
    - New files are always allowed (unless under STRICT patterns).
.PARAMETER Staged
    Checks only git staged files instead of diff against BASELINE.
#>
param(
    [switch]$Staged,
    [string]$Base = ""
)

$ErrorActionPreference = "Stop"

# 1. Resolve root and frozen_paths.txt
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = Split-Path -Parent $scriptDir
Set-Location $projectRoot

$frozenPathsFile = Join-Path $scriptDir "frozen_paths.txt"
if (!(Test-Path $frozenPathsFile)) {
    Write-Error "Frozen paths definition file not found: $frozenPathsFile"
    exit 1
}

# 2. Parse frozen_paths.txt
$strictPatterns = [System.Collections.Generic.List[string]]::new()
$extendPatterns = [System.Collections.Generic.List[string]]::new()
$currentSection = ""

foreach ($line in Get-Content $frozenPathsFile) {
    $trimmed = $line.Trim()
    if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith("#")) {
        continue
    }
    if ($trimmed -eq "[STRICT]") {
        $currentSection = "STRICT"
        continue
    }
    if ($trimmed -eq "[EXTEND-ONLY]") {
        $currentSection = "EXTEND-ONLY"
        continue
    }
    if ($currentSection -eq "STRICT") {
        $strictPatterns.Add($trimmed.Replace("\", "/"))
    }
    elseif ($currentSection -eq "EXTEND-ONLY") {
        $extendPatterns.Add($trimmed.Replace("\", "/"))
    }
}

# 3. Determine base ref and files to check
if ([string]::IsNullOrWhiteSpace($Base)) {
    if (![string]::IsNullOrWhiteSpace($env:GUARD_BASE)) {
        $Base = $env:GUARD_BASE
    } else {
        $currentBranch = (git rev-parse --abbrev-ref HEAD 2>$null).Trim()
        if ($currentBranch -and $currentBranch -ne "master" -and $currentBranch -ne "HEAD") {
            $Base = "master"
        } else {
            $Base = "BASELINE"
        }
    }
}

if ($Staged) {
    $rawFiles = git diff --cached $Base --name-only
} else {
    $rawFiles = git diff $Base --name-only
}

if (!$rawFiles) {
    $scopeDesc = if ($Staged) { "staged" } else { "since $Base" }
    Write-Host "Frozen Guard: No files changed ($scopeDesc). Passed."
    exit 0
}

$changedFiles = $rawFiles -split "`r?`n" | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim().Replace("\", "/") }

# 4. Helper: match pattern
function Test-PathMatchesPattern([string]$path, [string]$pattern) {
    $normPath = $path.Replace("\", "/")
    $normPattern = $pattern.Replace("\", "/")

    if ($normPattern.EndsWith("/**")) {
        $prefix = $normPattern.Substring(0, $normPattern.Length - 3)
        return ($normPath -eq $prefix -or $normPath.StartsWith($prefix + "/"))
    }
    if ($normPattern.Contains("*")) {
        return ($normPath -like $normPattern)
    }
    return ($normPath -eq $normPattern -or $normPath.EndsWith("/" + $normPattern))
}

# 5. Parse FROZEN_UNLOCK environment variable
$unlockedPatterns = @()
if (![string]::IsNullOrWhiteSpace($env:FROZEN_UNLOCK)) {
    $unlockedPatterns = $env:FROZEN_UNLOCK.Split(",") | ForEach-Object { $_.Trim().Replace("\", "/") } | Where-Object { ![string]::IsNullOrWhiteSpace($_) }
}

# 6. Evaluate changed files
$strictViolations = [System.Collections.Generic.List[string]]::new()
$extendViolations = [System.Collections.Generic.List[string]]::new()
$extendTouched = [System.Collections.Generic.List[PSCustomObject]]::new()

foreach ($file in $changedFiles) {
    # Check if this file is newly created (did not exist at base)
    $existsAtBase = $false
    try {
        $lsCheck = git ls-tree -r $Base --name-only $file 2>$null
        if (![string]::IsNullOrWhiteSpace($lsCheck)) {
            $existsAtBase = $true
        }
    } catch {
        $existsAtBase = $false
    }

    # Test STRICT patterns
    $isStrict = $false
    foreach ($sp in $strictPatterns) {
        if (Test-PathMatchesPattern $file $sp) {
            # Note: For test files, rule 0.13b states tests may only be extended by adding NEW test files.
            # If the test file did not exist at base, it is a new test file, allowed!
            if ($file.StartsWith("test/") -and !$existsAtBase) {
                continue
            }
            $isStrict = $true
            $strictViolations.Add("$file (matches STRICT: $sp)")
            break
        }
    }
    if ($isStrict) {
        continue
    }

    # Test EXTEND-ONLY patterns (only applies if the file existed at base or matches an extend-only pattern)
    # Rule 0.13b: New files are always allowed.
    if (!$existsAtBase) {
        # Brand new file: always allowed
        continue
    }

    $isExtendOnly = $false
    $matchingExtendPattern = ""
    foreach ($ep in $extendPatterns) {
        if (Test-PathMatchesPattern $file $ep) {
            $isExtendOnly = $true
            $matchingExtendPattern = $ep
            break
        }
    }

    if ($isExtendOnly) {
        # Check if unlocked by FROZEN_UNLOCK
        $isUnlocked = $false
        $unlockedBy = "NONE"
        foreach ($up in $unlockedPatterns) {
            if (Test-PathMatchesPattern $file $up) {
                $isUnlocked = $true
                $unlockedBy = $up
                break
            }
        }

        $status = if ($isUnlocked) { "ALLOWED" } else { "BLOCKED" }
        $extendTouched.Add([PSCustomObject]@{
            File = $file
            Pattern = $matchingExtendPattern
            Status = $status
            UnlockedBy = $unlockedBy
        })

        if (!$isUnlocked) {
            $extendViolations.Add("$file (matches EXTEND-ONLY: $matchingExtendPattern, not in FROZEN_UNLOCK)")
        }
    }
}

# 7. Print summary of EXTEND-ONLY files touched
if ($extendTouched.Count -gt 0) {
    Write-Host "`n=== EXTEND-ONLY Files Touched ===" -ForegroundColor Cyan
    $extendTouched | Format-Table -AutoSize | Out-String | Write-Host
}

# 8. Report results
$hasError = $false

if ($strictViolations.Count -gt 0) {
    $hasError = $true
    Write-Host "`n[ERROR] STRICT FROZEN VIOLATION! The following files must NEVER be edited in any phase:" -ForegroundColor Red
    foreach ($sv in $strictViolations) {
        Write-Host "  - $sv" -ForegroundColor Red
    }
}

if ($extendViolations.Count -gt 0) {
    $hasError = $true
    Write-Host "`n[ERROR] EXTEND-ONLY FROZEN VIOLATION! The following files are locked:" -ForegroundColor Red
    foreach ($ev in $extendViolations) {
        Write-Host "  - $ev" -ForegroundColor Red
    }
    Write-Host "To allow editing, add the file path to the `$env:FROZEN_UNLOCK environment variable if permitted by the current task.`n" -ForegroundColor Yellow
}

if ($hasError) {
    Write-Host "Frozen Guard: FAILED.`n" -ForegroundColor Red
    exit 1
} else {
    Write-Host "Frozen Guard: PASSED cleanly.`n" -ForegroundColor Green
    exit 0
}
