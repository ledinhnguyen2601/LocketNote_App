<#
.SYNOPSIS
    Frozen files and per-round allowlist guard for Locket Note (Rule 0.13 & Fence Round).
.DESCRIPTION
    Checks changed files against:
    1. Protected tooling files (blocked unless $env:GUARD_TOOLING -eq '1').
    2. Per-round allowlist in tools/round_allowlist.txt (when present), with
       REPORT.md, CHANGELOG.md, pubspec.yaml, pubspec.lock, and docs/** always allowed.
    3. STRICT and EXTEND-ONLY lists in tools/frozen_paths.txt.
.PARAMETER Staged
    Checks only git staged files.
.PARAMETER Tree
    Checks git status --porcelain (modified, staged, and untracked non-ignored files).
.PARAMETER Files
    Checks an explicit list of file paths instead of querying git.
.PARAMETER Base
    Base git ref used for diff and new-file detection (defaults to master on feature branches, or BASELINE).
.PARAMETER AllowlistPath
    Optional path to an allowlist file (defaults to tools/round_allowlist.txt).
#>
param(
    [switch]$Staged,
    [switch]$Tree,
    [string[]]$Files = @(),
    [string]$Base = "",
    [string]$AllowlistPath = ""
)

$ErrorActionPreference = "Stop"

# 1. Resolve root and config files
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$projectRoot = Split-Path -Parent $scriptDir
Set-Location $projectRoot

$frozenPathsFile = Join-Path $scriptDir "frozen_paths.txt"
if (!(Test-Path $frozenPathsFile)) {
    Write-Error "Frozen paths definition file not found: $frozenPathsFile"
    exit 1
}

if ([string]::IsNullOrWhiteSpace($AllowlistPath)) {
    $AllowlistPath = Join-Path $scriptDir "round_allowlist.txt"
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

# 3. Parse optional round allowlist
$hasAllowlist = Test-Path $AllowlistPath
$allowlistPatterns = [System.Collections.Generic.List[string]]::new()
if ($hasAllowlist) {
    foreach ($line in Get-Content $AllowlistPath) {
        $trimmed = $line.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith("#")) {
            continue
        }
        $allowlistPatterns.Add($trimmed.Replace("\", "/"))
    }
}

# 4. Determine base ref and files to check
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

$changedFiles = @()
$scopeDesc = ""

if ($Files -and $Files.Count -gt 0) {
    $scopeDesc = "provided file list"
    $changedFiles = $Files | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim().Replace("\", "/") }
} elseif ($Tree) {
    $scopeDesc = "working tree"
    $porcelain = git -c core.quotePath=false status --porcelain -uall
    if ($porcelain) {
        $parsed = [System.Collections.Generic.List[string]]::new()
        foreach ($line in ($porcelain -split "`r?`n")) {
            if ([string]::IsNullOrWhiteSpace($line) -or $line.Length -lt 4) {
                continue
            }
            $pathPart = $line.Substring(3).Trim()
            if ($pathPart -match '^.+ -> (.+)$') {
                $pathPart = $Matches[1].Trim()
            }
            $pathPart = $pathPart.Trim('"').Replace("\", "/")
            if (![string]::IsNullOrWhiteSpace($pathPart)) {
                $parsed.Add($pathPart)
            }
        }
        $changedFiles = $parsed.ToArray()
    }
} elseif ($Staged) {
    $scopeDesc = "staged"
    $rawFiles = git diff --cached --name-only
    if ($rawFiles) {
        $changedFiles = $rawFiles -split "`r?`n" | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim().Replace("\", "/") }
    }
} else {
    $scopeDesc = "since $Base"
    $rawFiles = git diff $Base --name-only
    if ($rawFiles) {
        $changedFiles = $rawFiles -split "`r?`n" | Where-Object { ![string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim().Replace("\", "/") }
    }
}

if (!$changedFiles -or $changedFiles.Count -eq 0) {
    Write-Host "Frozen Guard: No files changed ($scopeDesc). Passed." -ForegroundColor Green
    exit 0
}

# 5. Pattern matching helpers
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

function Test-GlobMatch([string]$path, [string]$pattern) {
    $normPath = $path.Replace("\", "/").TrimStart("./")
    $normPattern = $pattern.Replace("\", "/").TrimStart("./")

    $sb = [System.Text.StringBuilder]::new("^")
    $i = 0
    $len = $normPattern.Length
    while ($i -lt $len) {
        if ($i + 1 -lt $len -and $normPattern[$i] -eq '*' -and $normPattern[$i + 1] -eq '*') {
            if ($i + 2 -lt $len -and $normPattern[$i + 2] -eq '/') {
                [void]$sb.Append("(?:.*/)?")
                $i += 3
            } else {
                [void]$sb.Append(".*")
                $i += 2
            }
        } elseif ($normPattern[$i] -eq '*') {
            [void]$sb.Append("[^/]*")
            $i += 1
        } elseif ($normPattern[$i] -eq '?') {
            [void]$sb.Append("[^/]")
            $i += 1
        } else {
            [void]$sb.Append([regex]::Escape($normPattern[$i].ToString()))
            $i += 1
        }
    }
    [void]$sb.Append("$")
    return [regex]::IsMatch($normPath, $sb.ToString())
}

# 6. Parse FROZEN_UNLOCK environment variable
$unlockedPatterns = @()
if (![string]::IsNullOrWhiteSpace($env:FROZEN_UNLOCK)) {
    $unlockedPatterns = $env:FROZEN_UNLOCK.Split(",") | ForEach-Object { $_.Trim().Replace("\", "/") } | Where-Object { ![string]::IsNullOrWhiteSpace($_) }
}

# 7. Protected tooling files and always-allowed patterns
$protectedToolingFiles = @(
    "tools/guard.ps1",
    "tools/guard_selftest.ps1",
    "tools/round_allowlist.txt",
    "tools/frozen_paths.txt"
)

$alwaysAllowedPatterns = @(
    "REPORT.md",
    "CHANGELOG.md",
    "pubspec.yaml",
    "pubspec.lock",
    "docs/**"
)

# 8. Evaluate changed files
$protectedViolations = [System.Collections.Generic.List[string]]::new()
$allowlistViolations = [System.Collections.Generic.List[string]]::new()
$strictViolations = [System.Collections.Generic.List[string]]::new()
$extendViolations = [System.Collections.Generic.List[string]]::new()
$extendTouched = [System.Collections.Generic.List[PSCustomObject]]::new()

foreach ($file in $changedFiles) {
    $normFile = $file.TrimStart("./")

    # 8a. Protected tooling files check
    if ($protectedToolingFiles -contains $normFile) {
        if ($env:GUARD_TOOLING -ne "1") {
            $protectedViolations.Add("$normFile (protected tooling file; set `$env:GUARD_TOOLING='1' only in tooling rounds)")
        }
    }

    # 8b. Round allowlist check (if allowlist file exists)
    if ($hasAllowlist) {
        $isAlwaysAllowed = ($env:GUARD_TOOLING -eq "1" -and $normFile.StartsWith("tools/"))
        if (!$isAlwaysAllowed) {
            foreach ($ap in $alwaysAllowedPatterns) {
                if (Test-GlobMatch $normFile $ap) {
                    $isAlwaysAllowed = $true
                    break
                }
            }
        }

        if (!$isAlwaysAllowed) {
            $isInAllowlist = $false
            foreach ($rp in $allowlistPatterns) {
                if (Test-GlobMatch $normFile $rp) {
                    $isInAllowlist = $true
                    break
                }
            }
            if (!$isInAllowlist) {
                $allowlistViolations.Add("$normFile (not listed in round allowlist)")
            }
        }
    }

    # 8c. Check if this file existed at base
    $existsAtBase = $false
    try {
        $lsCheck = git ls-tree -r $Base --name-only $normFile 2>$null
        if (![string]::IsNullOrWhiteSpace($lsCheck)) {
            $existsAtBase = $true
        }
    } catch {
        $existsAtBase = $false
    }

    # 8d. Test STRICT patterns
    $isStrict = $false
    foreach ($sp in $strictPatterns) {
        if (Test-PathMatchesPattern $normFile $sp) {
            if ($normFile.StartsWith("test/") -and !$existsAtBase) {
                continue
            }
            $isStrict = $true
            $strictViolations.Add("$normFile (matches STRICT: $sp)")
            break
        }
    }
    if ($isStrict) {
        continue
    }

    # 8e. Test EXTEND-ONLY patterns (only applies if the file existed at base)
    if (!$existsAtBase) {
        continue
    }

    $isExtendOnly = $false
    $matchingExtendPattern = ""
    foreach ($ep in $extendPatterns) {
        if (Test-PathMatchesPattern $normFile $ep) {
            $isExtendOnly = $true
            $matchingExtendPattern = $ep
            break
        }
    }

    if ($isExtendOnly) {
        $isUnlocked = $false
        $unlockedBy = "NONE"
        foreach ($up in $unlockedPatterns) {
            if (Test-PathMatchesPattern $normFile $up) {
                $isUnlocked = $true
                $unlockedBy = $up
                break
            }
        }

        $status = if ($isUnlocked) { "ALLOWED" } else { "BLOCKED" }
        $extendTouched.Add([PSCustomObject]@{
            File = $normFile
            Pattern = $matchingExtendPattern
            Status = $status
            UnlockedBy = $unlockedBy
        })

        if (!$isUnlocked) {
            $extendViolations.Add("$normFile (matches EXTEND-ONLY: $matchingExtendPattern, not in FROZEN_UNLOCK)")
        }
    }
}

# 9. Print summary of EXTEND-ONLY files touched
if ($extendTouched.Count -gt 0) {
    Write-Host "`n=== EXTEND-ONLY Files Touched ===" -ForegroundColor Cyan
    $extendTouched | Format-Table -AutoSize | Out-String | Write-Host
}

# 10. Report results
$hasError = $false

if ($protectedViolations.Count -gt 0) {
    $hasError = $true
    Write-Host "`n[ERROR] PROTECTED TOOLING VIOLATION! The following tooling files are locked:" -ForegroundColor Red
    foreach ($pv in $protectedViolations) {
        Write-Host "  - $pv" -ForegroundColor Red
    }
}

if ($allowlistViolations.Count -gt 0) {
    $hasError = $true
    Write-Host "`n[ERROR] ALLOWLIST VIOLATION! The following files are outside the round allowlist:" -ForegroundColor Red
    foreach ($av in $allowlistViolations) {
        Write-Host "  - $av" -ForegroundColor Red
    }
}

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
    Write-Host "To allow editing, add the file path to `$env:FROZEN_UNLOCK if permitted by the current task.`n" -ForegroundColor Yellow
}

if ($hasError) {
    Write-Host "Frozen Guard: FAILED.`n" -ForegroundColor Red
    exit 1
} else {
    Write-Host "Frozen Guard: PASSED cleanly.`n" -ForegroundColor Green
    exit 0
}
