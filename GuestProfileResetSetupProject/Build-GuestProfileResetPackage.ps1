param(
    [string]$OutputName = "GuestProfileResetSetup_NewMachine"
)

$ErrorActionPreference = "Stop"
$ProjectRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$SourceDir = Join-Path $ProjectRoot "src"
$DistRoot = Join-Path $ProjectRoot "dist"
$PackageDir = Join-Path $DistRoot $OutputName
$ZipPath = Join-Path $DistRoot "$OutputName.zip"
$BootstrapSource = Join-Path $ProjectRoot "bootstrapper\Program.NetFramework.cs"
$BootstrapManifest = Join-Path $ProjectRoot "bootstrapper\app.manifest"
$ExePath = Join-Path $DistRoot "GuestProfileResetSetup.exe"

if (Test-Path -LiteralPath $PackageDir) {
    Remove-Item -LiteralPath $PackageDir -Recurse -Force
}
New-Item -ItemType Directory -Path $PackageDir -Force | Out-Null

Copy-Item -Path (Join-Path $SourceDir "*") -Destination $PackageDir -Recurse -Force
foreach ($doc in @("README.md", "CHAT_SESSION_PROGRESS.md")) {
    $docPath = Join-Path $ProjectRoot $doc
    if (Test-Path -LiteralPath $docPath) {
        Copy-Item -LiteralPath $docPath -Destination $PackageDir -Force
    }
}

$delProfCandidates = @(
    (Join-Path $ProjectRoot "DelProf2.exe"),
    (Join-Path (Split-Path -Parent $ProjectRoot) "DelProf2.exe"),
    "$env:SystemRoot\System32\DelProf2.exe"
)

$delProf = $delProfCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if ($delProf) {
    Copy-Item -LiteralPath $delProf -Destination (Join-Path $PackageDir "DelProf2.exe") -Force
    Write-Host "Included DelProf2.exe from $delProf"
} else {
    Write-Warning "DelProf2.exe was not found. Add it beside Setup_Guest_Profile_Reset.bat before installing on a new machine."
}

if (Test-Path -LiteralPath $ZipPath) {
    Remove-Item -LiteralPath $ZipPath -Force
}
Compress-Archive -Path (Join-Path $PackageDir "*") -DestinationPath $ZipPath -Force

if (Test-Path -LiteralPath $BootstrapSource) {
    Write-Host "Building single-file setup executable..."
    $csc = @(
        "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
        "$env:SystemRoot\Microsoft.NET\Framework\v4.0.30319\csc.exe"
    ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

    if (-not $csc) {
        Write-Warning "Could not find csc.exe. The zip package was built, but the single EXE was not."
    } else {
        & $csc /nologo /target:exe /platform:x64 /optimize+ "/out:$ExePath" "/win32manifest:$BootstrapManifest" "/resource:$ZipPath,payload.zip" /reference:System.IO.Compression.dll /reference:System.IO.Compression.FileSystem.dll "$BootstrapSource"
        if ($LASTEXITCODE -ne 0) {
            throw "Bootstrapper compile failed with exit code $LASTEXITCODE"
        }
        Write-Host "Setup exe:      $ExePath"
    }
}

Write-Host "Package folder: $PackageDir"
Write-Host "Package zip:    $ZipPath"
