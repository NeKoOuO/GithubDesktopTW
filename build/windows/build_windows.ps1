Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
$venv = "C:\Users\weifl\AppData\Local\ghd-zh-build-venv"
$python = Join-Path $venv "Scripts\python.exe"
$pyinstaller = Join-Path $venv "Scripts\pyinstaller.exe"
$outDir = Join-Path $repoRoot "dist\windows"
$workDir = "C:\Users\weifl\AppData\Local\ghd-zh-build-work\windows"
$specDir = Join-Path $workDir "spec"
$pyiWorkDir = Join-Path $workDir "tmp"

if (-not (Test-Path -LiteralPath $python)) {
  throw "Build venv not found. Expected: $python"
}

New-Item -ItemType Directory -Force -Path $outDir | Out-Null
New-Item -ItemType Directory -Force -Path $specDir | Out-Null
New-Item -ItemType Directory -Force -Path $pyiWorkDir | Out-Null

& $pyinstaller `
  --noconfirm `
  --clean `
  --onefile `
  --name "GithubDesktopZhTool" `
  --distpath $outDir `
  --workpath $pyiWorkDir `
  --specpath $specDir `
  --add-data "$repoRoot\Windows;Windows" `
  --add-data "$repoRoot\Linux;Linux" `
  "$repoRoot\tools\ghd_zh_tool.py"

if ($LASTEXITCODE -ne 0) {
  throw "PyInstaller failed with exit code $LASTEXITCODE"
}

Write-Host "Windows package built at: $outDir\GithubDesktopZhTool.exe"
