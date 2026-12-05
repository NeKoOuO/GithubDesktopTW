Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.."))
$distRoot = Join-Path $repoRoot "dist"
$androidDistRoot = Join-Path $distRoot "android"
$pkgRoot = Join-Path $repoRoot "dist\android\GithubDesktopZhTool-Termux"
$zipPath = Join-Path $repoRoot "dist\android\GithubDesktopZhTool-Termux.zip"

New-Item -ItemType Directory -Force -Path $distRoot | Out-Null
New-Item -ItemType Directory -Force -Path $androidDistRoot | Out-Null

if (Test-Path -LiteralPath $pkgRoot) {
  Remove-Item -LiteralPath $pkgRoot -Recurse -Force
}

New-Item -ItemType Directory -Force -Path $pkgRoot | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $pkgRoot "tools") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $pkgRoot "Linux") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $pkgRoot "Windows") | Out-Null

Copy-Item -LiteralPath (Join-Path $repoRoot "tools\ghd_zh_tool.py") -Destination (Join-Path $pkgRoot "tools\ghd_zh_tool.py") -Force
Copy-Item -LiteralPath (Join-Path $repoRoot "Linux\main.js") -Destination (Join-Path $pkgRoot "Linux\main.js") -Force
Copy-Item -LiteralPath (Join-Path $repoRoot "Linux\renderer.js") -Destination (Join-Path $pkgRoot "Linux\renderer.js") -Force
Copy-Item -LiteralPath (Join-Path $repoRoot "Windows\main.js") -Destination (Join-Path $pkgRoot "Windows\main.js") -Force
Copy-Item -LiteralPath (Join-Path $repoRoot "Windows\renderer.js") -Destination (Join-Path $pkgRoot "Windows\renderer.js") -Force

$launcher = @'
#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
exec python3 "$SCRIPT_DIR/tools/ghd_zh_tool.py" "$@"
'@
Set-Content -LiteralPath (Join-Path $pkgRoot "ghd-zh-tool") -Value $launcher -Encoding UTF8

$install = @'
#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail
pkg install -y python
mkdir -p "$HOME/.local/bin"
cp ./ghd-zh-tool "$HOME/.local/bin/ghd-zh-tool"
chmod +x "$HOME/.local/bin/ghd-zh-tool"
echo "Installed: $HOME/.local/bin/ghd-zh-tool"
echo "Run: ghd-zh-tool self-test"
'@
Set-Content -LiteralPath (Join-Path $pkgRoot "install.sh") -Value $install -Encoding UTF8

$readme = @'
# GithubDesktopZhTool for Android (Termux)

1. Copy this folder into Termux.
2. Run:
   bash install.sh
3. Verify:
   ghd-zh-tool self-test

Common use:
- Detect: ghd-zh-tool detect --platform linux
- Apply:  ghd-zh-tool apply --platform linux --target /usr/lib/github-desktop/resources/app
- Restore: ghd-zh-tool restore --platform linux --target /usr/lib/github-desktop/resources/app
'@
Set-Content -LiteralPath (Join-Path $pkgRoot "README-TERMUX.md") -Value $readme -Encoding UTF8

if (Test-Path -LiteralPath $zipPath) {
  Remove-Item -LiteralPath $zipPath -Force
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory(
  $pkgRoot,
  $zipPath,
  [System.IO.Compression.CompressionLevel]::Optimal,
  $false
)

if (-not (Test-Path -LiteralPath $zipPath)) {
  throw "Zip package was not created: $zipPath"
}

Write-Host "Android Termux package: $zipPath"
