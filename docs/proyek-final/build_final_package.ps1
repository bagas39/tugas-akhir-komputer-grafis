<#
.SYNOPSIS
Reproduces the clean "Proyek Final" distribution folder from a Git ref:
  - README.txt
  - The-Lost-Island-Source-Code-and-Assets.zip
  - Executable/the-lost-island.exe
  - Executable/THIRD_PARTY_NOTICES.txt

.EXAMPLE
powershell -ExecutionPolicy Bypass -File docs/proyek-final/build_final_package.ps1 -GodotExe "godot"
#>
param(
    [string]$GodotExe = "godot",
    [string]$OutputDir = "exports\Aku Suka Embegeh - Proyek Final",
    [string]$GitRef = "HEAD"
)

$ErrorActionPreference = "Stop"

$repoRoot = (& git rev-parse --show-toplevel).Trim()
if ($LASTEXITCODE -ne 0 -or -not $repoRoot) {
    throw "Failed to resolve Git repository root."
}
$repoRoot = [System.IO.Path]::GetFullPath($repoRoot)

$resolvedOut = if ([System.IO.Path]::IsPathRooted($OutputDir)) {
    $OutputDir
} else {
    Join-Path $repoRoot $OutputDir
}
$exeDir = Join-Path $resolvedOut "Executable"
$tempRoot = Join-Path $repoRoot "tmp\proyek-final-build"
$zipPath = Join-Path $resolvedOut "The-Lost-Island-Source-Code-and-Assets.zip"
$exePath = Join-Path $exeDir "the-lost-island.exe"

New-Item -ItemType Directory -Force -Path $resolvedOut | Out-Null
New-Item -ItemType Directory -Force -Path $exeDir | Out-Null

Write-Host "[1/5] Creating clean source archive from $GitRef..."
Push-Location $repoRoot
try {
    & git archive --format=zip --prefix=The-Lost-Island-Project/ $GitRef -o $zipPath
    if ($LASTEXITCODE -ne 0) {
        throw "git archive failed with exit code $LASTEXITCODE."
    }
} finally {
    Pop-Location
}

if (Test-Path -LiteralPath $tempRoot) {
    Remove-Item -LiteralPath $tempRoot -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null

try {
    Write-Host "[2/5] Extracting archive to temporary clean build directory..."
    Expand-Archive -LiteralPath $zipPath -DestinationPath $tempRoot -Force
    $cleanProj = Join-Path $tempRoot "The-Lost-Island-Project"
    if (-not (Test-Path -LiteralPath (Join-Path $cleanProj "project.godot"))) {
        throw "Extracted project.godot not found in $cleanProj."
    }

    Write-Host "[3/5] Running clean Godot import..."
    & $GodotExe --headless --editor --path $cleanProj --import
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "First import exited with code $LASTEXITCODE; retrying once for intermittent font reimport."
        & $GodotExe --headless --editor --path $cleanProj --import
        if ($LASTEXITCODE -ne 0) {
            throw "Godot import failed after retry with exit code $LASTEXITCODE."
        }
    }

    Write-Host "[4/5] Exporting Windows Desktop release executable..."
    & $GodotExe --headless --path $cleanProj --export-release "Windows Desktop" $exePath
    if ($LASTEXITCODE -ne 0) {
        throw "Godot export failed with exit code $LASTEXITCODE."
    }

    Write-Host "[5/5] Copying README.txt and THIRD_PARTY_NOTICES.txt..."
    $readmeSrc = Join-Path $repoRoot "README.txt"
    $noticesPlainSrc = Join-Path $repoRoot "docs\proyek-final\THIRD_PARTY_NOTICES.txt"
    $noticesMdSrc = Join-Path $repoRoot "THIRD_PARTY_NOTICES.md"
    $noticesSrc = if (Test-Path -LiteralPath $noticesPlainSrc) { $noticesPlainSrc } else { $noticesMdSrc }
    if (Test-Path -LiteralPath $readmeSrc) {
        Copy-Item -LiteralPath $readmeSrc -Destination (Join-Path $resolvedOut "README.txt") -Force
    }
    Copy-Item -LiteralPath $noticesSrc -Destination (Join-Path $exeDir "THIRD_PARTY_NOTICES.txt") -Force

    Write-Host ""
    Write-Host "Build completed:"
    Get-FileHash -Algorithm SHA256 -LiteralPath $zipPath, $exePath | Format-Table -AutoSize
    Get-ChildItem -LiteralPath $resolvedOut -Recurse -File | ForEach-Object {
        "{0,12:N0} bytes | {1}" -f $_.Length, $_.FullName
    }
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -LiteralPath $tempRoot -Recurse -Force
    }
}
