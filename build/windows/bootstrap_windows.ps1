Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$venv = "C:\Users\weifl\AppData\Local\ghd-zh-build-venv"

if (-not (Test-Path -LiteralPath $venv)) {
  python -m venv $venv
}

& "$venv\Scripts\python.exe" -m pip install --upgrade pip setuptools wheel pyinstaller
Write-Host "Windows build environment ready: $venv"
