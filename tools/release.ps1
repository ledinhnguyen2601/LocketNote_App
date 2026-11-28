[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('build', 'patch', 'minor', 'major')]
    [string]$Bump = 'build',

    [string]$Notes = '',

    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

# 1. Enforce DISK RULE (0.10)
$env:PUB_CACHE = "D:\dev\pub-cache"
$env:GRADLE_USER_HOME = "D:\dev\gradle-home"
$env:ANDROID_HOME = "D:\dev\android-sdk"
$env:JAVA_HOME = "D:\dev\jdk"
$env:TEMP = "D:\dev\temp"
$env:TMP = "D:\dev\temp"
$env:PATH = "D:\dev\flutter\bin;D:\dev\jdk\bin;$env:PATH"

Write-Host "==> Checking isolated toolchain on drive D:..." -ForegroundColor Cyan
if (!(Test-Path "D:\dev\flutter\bin\flutter.bat")) {
    throw "Flutter SDK not found at D:\dev\flutter"
}
if (!(Test-Path "D:\dev\jdk\bin\java.exe")) {
    throw "JDK not found at D:\dev\jdk"
}

# Android-focused configuration (prevent Windows plugin symlink failures)
flutter config --no-enable-windows-desktop | Out-Null

# Unblock engine binaries (prevent Windows Smart App Control blocking gen_snapshot)
Get-ChildItem -Path "D:\dev\flutter\bin\cache" -Recurse -Filter "*.exe" -ErrorAction SilentlyContinue | ForEach-Object {
    Unblock-File -Path $_.FullName -ErrorAction SilentlyContinue
}

# 2. Read and parse pubspec.yaml
$pubspecPath = "pubspec.yaml"
if (!(Test-Path $pubspecPath)) {
    throw "pubspec.yaml not found in current directory"
}

$pubspecContent = Get-Content $pubspecPath -Raw
$regex = [regex]'version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)'
$match = $regex.Match($pubspecContent)
if (!$match.Success) {
    throw "Could not parse version from pubspec.yaml"
}

[int]$major = $match.Groups[1].Value
[int]$minor = $match.Groups[2].Value
[int]$patch = $match.Groups[3].Value
[int]$build = $match.Groups[4].Value

$oldVersion = "$major.$minor.$patch+$build"
Write-Host "Current version: $oldVersion" -ForegroundColor Yellow

# Calculate new version according to Versioning Rule 0.11
switch ($Bump) {
    'build' {
        $build++
    }
    'patch' {
        $patch++
        $build++
    }
    'minor' {
        $minor++
        $patch = 0
        $build++
    }
    'major' {
        $major++
        $minor = 0
        $patch = 0
        $build++
    }
}

$newVersion = "$major.$minor.$patch+$build"
$tag = "v$newVersion"
Write-Host "Target new version ($Bump bump): $newVersion" -ForegroundColor Green

# 2.5 Run Frozen File Guard (Rule 0.13 d & Fence Round)
Write-Host "==> Running Frozen File Guard (guard.ps1 -Tree)..." -ForegroundColor Cyan
& powershell -NoProfile -ExecutionPolicy Bypass -File "tools\guard.ps1" -Tree
if ($LASTEXITCODE -ne 0) {
    throw "Frozen file guard failed! Release build aborted per Rule 0.13 d."
}

if ($DryRun) {
    Write-Host "[DryRun] Would write version $newVersion to $pubspecPath" -ForegroundColor Magenta
    Write-Host "[DryRun] Would run flutter clean, flutter pub get, flutter analyze, flutter test" -ForegroundColor Magenta
    Write-Host "[DryRun] Would run flutter build apk --release --target-platform android-arm64" -ForegroundColor Magenta
    Write-Host "[DryRun] Would update CHANGELOG.md and create tag $tag" -ForegroundColor Magenta
    return
}

# 3. Update pubspec.yaml
$newPubspecContent = $regex.Replace($pubspecContent, "version: $newVersion", 1)
Set-Content $pubspecPath $newPubspecContent -NoNewline

function Rollback-Pubspec {
    Write-Host "Rolling back pubspec.yaml to $oldVersion..." -ForegroundColor Red
    Set-Content $pubspecPath $pubspecContent -NoNewline
}

try {
    # 4. Clean and test
    Write-Host "==> Running flutter clean..." -ForegroundColor Cyan
    flutter clean
    if ($LASTEXITCODE -ne 0) { throw "flutter clean failed" }

    Write-Host "==> Running flutter pub get..." -ForegroundColor Cyan
    flutter pub get
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Retrying flutter pub get for package verification..." -ForegroundColor Yellow
        flutter pub get
        if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed" }
    }

    Write-Host "==> Running flutter analyze..." -ForegroundColor Cyan
    flutter analyze
    if ($LASTEXITCODE -ne 0) { throw "flutter analyze failed with issues" }

    Write-Host "==> Running flutter test..." -ForegroundColor Cyan
    flutter test
    if ($LASTEXITCODE -ne 0) { throw "flutter test failed" }

    # 5. Build APK
    Write-Host "==> Building Release APK (target android-arm64)..." -ForegroundColor Cyan
    flutter build apk --release --target-platform android-arm64
    if ($LASTEXITCODE -ne 0) { throw "flutter build apk failed" }

    $builtApk = "build\app\outputs\flutter-apk\app-release.apk"
    if (!(Test-Path $builtApk)) {
        $builtApk = "build\app\outputs\flutter-apk\app-arm64-v8a-release.apk"
    }
    if (!(Test-Path $builtApk)) {
        throw "Built APK not found at $builtApk"
    }

    # 6. Copy APK to release folder
    if (!(Test-Path "release")) {
        New-Item -ItemType Directory -Path "release" | Out-Null
    }

    $versionedApk = "release\LocketNote-v$newVersion.apk"
    $latestApk = "release\LocketNote-latest.apk"

    Copy-Item $builtApk $versionedApk -Force
    Copy-Item $builtApk $latestApk -Force

    # 7. Compute SHA-256 and size
    $hashResult = Get-FileHash -Path $versionedApk -Algorithm SHA256
    $sha256 = $hashResult.Hash
    $fileInfo = Get-Item $versionedApk
    $fileSizeMb = [math]::Round($fileInfo.Length / 1MB, 2)
    $fileSizeBytes = $fileInfo.Length

    Write-Host "==> Build successful!" -ForegroundColor Green
    Write-Host "    APK: $versionedApk" -ForegroundColor White
    Write-Host "    Size: $fileSizeBytes bytes ($fileSizeMb MB)" -ForegroundColor White
    Write-Host "    SHA-256: $sha256" -ForegroundColor White

    # 8. Update CHANGELOG.md
    $changelogPath = "CHANGELOG.md"
    $todayDate = (Get-Date).ToString("yyyy-MM-dd")
    $noteText = if ($Notes) { $Notes } else { "Release build v$newVersion" }

    $entry = "`n## [$newVersion] - $todayDate`n- $noteText`n- APK Size: $fileSizeMb MB ($fileSizeBytes bytes)`n- APK SHA-256: $sha256"
    Add-Content $changelogPath $entry

    # 9. Git commit & tag
    $commitMsg = "Release " + $tag + ": " + $noteText
    git add pubspec.yaml CHANGELOG.md
    git commit -m $commitMsg
    git tag -a $tag -m "Release $tag"
    Write-Host "==> Tagged $tag in Git" -ForegroundColor Green

} catch {
    Write-Host ("ERROR: " + $_) -ForegroundColor Red
    Rollback-Pubspec
    exit 1
}
