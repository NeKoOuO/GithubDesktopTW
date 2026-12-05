Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
$repoRootForWsl = $repoRoot -replace "\\", "/"
$repoRootLinux = (& wsl.exe -d Ubuntu -- wslpath -a "$repoRootForWsl").Trim()
$buildScript = "$repoRootLinux/build/linux/build_linux.sh"

& wsl.exe -d Ubuntu -- bash -lc "chmod +x '$buildScript' && '$buildScript'"
if ($LASTEXITCODE -ne 0) {
  throw "WSL Linux build failed with exit code $LASTEXITCODE"
}
Write-Host "Linux build requested through WSL Ubuntu."
