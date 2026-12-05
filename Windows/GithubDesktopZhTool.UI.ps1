param(
  [switch]$SelfTest
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Write-UiLog {
  param(
    [System.Windows.Forms.TextBox]$LogBox,
    [string]$Message
  )

  $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
  $LogBox.AppendText("[$timestamp] $Message`r`n")
}

function Get-SourceFiles {
  $main = Join-Path $PSScriptRoot "main.js"
  $renderer = Join-Path $PSScriptRoot "renderer.js"

  return [pscustomobject]@{
    Main = $main
    Renderer = $renderer
    Exists = (Test-Path -LiteralPath $main) -and (Test-Path -LiteralPath $renderer)
  }
}

function Normalize-TargetPath {
  param(
    [Parameter(Mandatory = $true)]
    [string]$InputPath
  )

  if (-not (Test-Path -LiteralPath $InputPath)) {
    throw "Path not found: $InputPath"
  }

  $resolved = (Resolve-Path -LiteralPath $InputPath).Path
  $directMain = Join-Path $resolved "main.js"
  $directRenderer = Join-Path $resolved "renderer.js"

  if ((Test-Path -LiteralPath $directMain) -and (Test-Path -LiteralPath $directRenderer)) {
    return $resolved
  }

  $appPath = Join-Path $resolved "resources\app"
  $appMain = Join-Path $appPath "main.js"
  $appRenderer = Join-Path $appPath "renderer.js"
  if ((Test-Path -LiteralPath $appMain) -and (Test-Path -LiteralPath $appRenderer)) {
    return $appPath
  }

  throw "This folder does not look like a GitHub Desktop app folder: $resolved"
}

function Get-GithubDesktopAppPaths {
  $candidates = New-Object System.Collections.Generic.List[string]

  $localRoot = Join-Path $env:LOCALAPPDATA "GitHubDesktop"
  if (Test-Path -LiteralPath $localRoot) {
    $apps = Get-ChildItem -LiteralPath $localRoot -Directory -Filter "app-*"
    $apps = $apps | Sort-Object Name -Descending
    foreach ($dir in $apps) {
      $app = Join-Path $dir.FullName "resources\app"
      $main = Join-Path $app "main.js"
      $renderer = Join-Path $app "renderer.js"
      if ((Test-Path -LiteralPath $main) -and (Test-Path -LiteralPath $renderer)) {
        [void]$candidates.Add($app)
      }
    }
  }

  $pf = Join-Path $env:ProgramFiles "GitHub Desktop\resources\app"
  if (Test-Path -LiteralPath $pf) {
    [void]$candidates.Add($pf)
  }

  $programFilesX86 = ${env:ProgramFiles(x86)}
  if ($env:ProgramFiles -ne $programFilesX86 -and $programFilesX86) {
    $pf86 = Join-Path $programFilesX86 "GitHub Desktop\resources\app"
    if (Test-Path -LiteralPath $pf86) {
      [void]$candidates.Add($pf86)
    }
  }

  return $candidates | Select-Object -Unique
}

function Get-AppVersion {
  param(
    [Parameter(Mandatory = $true)]
    [string]$AppPath
  )

  $packagePath = Join-Path $AppPath "package.json"
  if (-not (Test-Path -LiteralPath $packagePath)) {
    return "unknown"
  }

  try {
    $json = Get-Content -LiteralPath $packagePath -Raw | ConvertFrom-Json
    if ($json.version) {
      return [string]$json.version
    }
  }
  catch {
  }

  return "unknown"
}

function Ensure-Backup {
  param(
    [Parameter(Mandatory = $true)]
    [string]$AppPath
  )

  $backupRoot = Join-Path $AppPath ".zhtool-backups"
  $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
  $backupDir = Join-Path $backupRoot $stamp
  New-Item -ItemType Directory -Force -Path $backupDir | Out-Null

  Copy-Item -LiteralPath (Join-Path $AppPath "main.js") -Destination (Join-Path $backupDir "main.js") -Force
  Copy-Item -LiteralPath (Join-Path $AppPath "renderer.js") -Destination (Join-Path $backupDir "renderer.js") -Force

  return $backupDir
}

function Apply-Translation {
  param(
    [Parameter(Mandatory = $true)]
    [string]$AppPath
  )

  $source = Get-SourceFiles
  if (-not $source.Exists) {
    throw "Source translation files are missing in: $PSScriptRoot"
  }

  $target = Normalize-TargetPath -InputPath $AppPath
  $backupDir = Ensure-Backup -AppPath $target

  Copy-Item -LiteralPath $source.Main -Destination (Join-Path $target "main.js") -Force
  Copy-Item -LiteralPath $source.Renderer -Destination (Join-Path $target "renderer.js") -Force

  return [pscustomobject]@{
    Target = $target
    Backup = $backupDir
    Version = Get-AppVersion -AppPath $target
  }
}

function Restore-Translation {
  param(
    [Parameter(Mandatory = $true)]
    [string]$AppPath
  )

  $target = Normalize-TargetPath -InputPath $AppPath
  $backupRoot = Join-Path $target ".zhtool-backups"
  if (-not (Test-Path -LiteralPath $backupRoot)) {
    throw "Backup folder not found: $backupRoot"
  }

  $latest = Get-ChildItem -LiteralPath $backupRoot -Directory |
    Sort-Object Name -Descending |
    Select-Object -First 1

  if (-not $latest) {
    throw "No backup version found in: $backupRoot"
  }

  $mainBackup = Join-Path $latest.FullName "main.js"
  $rendererBackup = Join-Path $latest.FullName "renderer.js"
  if (-not ((Test-Path -LiteralPath $mainBackup) -and (Test-Path -LiteralPath $rendererBackup))) {
    throw "Backup files are incomplete in: $($latest.FullName)"
  }

  Copy-Item -LiteralPath $mainBackup -Destination (Join-Path $target "main.js") -Force
  Copy-Item -LiteralPath $rendererBackup -Destination (Join-Path $target "renderer.js") -Force

  return [pscustomobject]@{
    Target = $target
    RestoredFrom = $latest.FullName
    Version = Get-AppVersion -AppPath $target
  }
}

function Run-SelfTest {
  $source = Get-SourceFiles
  $paths = Get-GithubDesktopAppPaths
  $result = [pscustomobject]@{
    SourceFilesExist = $source.Exists
    SourceMain = $source.Main
    SourceRenderer = $source.Renderer
    DetectedAppPaths = $paths
    DetectedCount = @($paths).Count
  }

  $result | ConvertTo-Json -Depth 5
}

if ($SelfTest) {
  Run-SelfTest
  exit 0
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object System.Windows.Forms.Form
$form.Text = "GithubDesktopTW Windows UI Tool"
$form.Size = New-Object System.Drawing.Size(900, 520)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedDialog"
$form.MaximizeBox = $false

$labelPath = New-Object System.Windows.Forms.Label
$labelPath.Text = "GitHub Desktop app path"
$labelPath.AutoSize = $true
$labelPath.Location = New-Object System.Drawing.Point(20, 20)
$form.Controls.Add($labelPath)

$comboPath = New-Object System.Windows.Forms.ComboBox
$comboPath.Location = New-Object System.Drawing.Point(20, 45)
$comboPath.Size = New-Object System.Drawing.Size(670, 28)
$comboPath.DropDownStyle = "DropDown"
$form.Controls.Add($comboPath)

$btnDetect = New-Object System.Windows.Forms.Button
$btnDetect.Text = "Auto Detect"
$btnDetect.Location = New-Object System.Drawing.Point(705, 42)
$btnDetect.Size = New-Object System.Drawing.Size(155, 30)
$form.Controls.Add($btnDetect)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = "Browse Folder"
$btnBrowse.Location = New-Object System.Drawing.Point(20, 88)
$btnBrowse.Size = New-Object System.Drawing.Size(155, 30)
$form.Controls.Add($btnBrowse)

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = "Open Folder"
$btnOpen.Location = New-Object System.Drawing.Point(185, 88)
$btnOpen.Size = New-Object System.Drawing.Size(155, 30)
$form.Controls.Add($btnOpen)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = "Apply TW Patch"
$btnApply.Location = New-Object System.Drawing.Point(350, 88)
$btnApply.Size = New-Object System.Drawing.Size(155, 30)
$form.Controls.Add($btnApply)

$btnRestore = New-Object System.Windows.Forms.Button
$btnRestore.Text = "Restore Backup"
$btnRestore.Location = New-Object System.Drawing.Point(515, 88)
$btnRestore.Size = New-Object System.Drawing.Size(155, 30)
$form.Controls.Add($btnRestore)

$btnExit = New-Object System.Windows.Forms.Button
$btnExit.Text = "Exit"
$btnExit.Location = New-Object System.Drawing.Point(705, 88)
$btnExit.Size = New-Object System.Drawing.Size(155, 30)
$form.Controls.Add($btnExit)

$labelInfo = New-Object System.Windows.Forms.Label
$labelInfo.Text = "Info"
$labelInfo.AutoSize = $true
$labelInfo.Location = New-Object System.Drawing.Point(20, 135)
$form.Controls.Add($labelInfo)

$txtInfo = New-Object System.Windows.Forms.TextBox
$txtInfo.Location = New-Object System.Drawing.Point(20, 160)
$txtInfo.Size = New-Object System.Drawing.Size(840, 70)
$txtInfo.Multiline = $true
$txtInfo.ReadOnly = $true
$txtInfo.ScrollBars = "Vertical"
$form.Controls.Add($txtInfo)

$labelLog = New-Object System.Windows.Forms.Label
$labelLog.Text = "Log"
$labelLog.AutoSize = $true
$labelLog.Location = New-Object System.Drawing.Point(20, 245)
$form.Controls.Add($labelLog)

$txtLog = New-Object System.Windows.Forms.TextBox
$txtLog.Location = New-Object System.Drawing.Point(20, 270)
$txtLog.Size = New-Object System.Drawing.Size(840, 190)
$txtLog.Multiline = $true
$txtLog.ReadOnly = $true
$txtLog.ScrollBars = "Vertical"
$form.Controls.Add($txtLog)

function Refresh-AppList {
  $comboPath.Items.Clear()
  $paths = Get-GithubDesktopAppPaths
  foreach ($path in $paths) {
    [void]$comboPath.Items.Add($path)
  }

  if ($comboPath.Items.Count -gt 0) {
    $comboPath.SelectedIndex = 0
  }

  Write-UiLog -LogBox $txtLog -Message ("Detected {0} app path(s)." -f $comboPath.Items.Count)
}

function Update-InfoBox {
  $rawPath = [string]$comboPath.Text
  if ([string]::IsNullOrWhiteSpace($rawPath)) {
    $txtInfo.Text = "No path selected."
    return
  }

  try {
    $path = Normalize-TargetPath -InputPath $rawPath
    $version = Get-AppVersion -AppPath $path
    $backupRoot = Join-Path $path ".zhtool-backups"
    $backupCount = 0
    if (Test-Path -LiteralPath $backupRoot) {
      $backupCount = @(Get-ChildItem -LiteralPath $backupRoot -Directory).Count
    }
    $txtInfo.Text = "Path: $path`r`nVersion: $version`r`nBackup versions: $backupCount"
  }
  catch {
    $txtInfo.Text = "Path is invalid: $rawPath`r`n$($_.Exception.Message)"
  }
}

$btnDetect.Add_Click({
  try {
    Refresh-AppList
    Update-InfoBox
  }
  catch {
    Write-UiLog -LogBox $txtLog -Message ("Detect failed: {0}" -f $_.Exception.Message)
  }
})

$btnBrowse.Add_Click({
  $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
  $dialog.Description = "Select GitHub Desktop app folder or install folder"
  if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
    $comboPath.Text = $dialog.SelectedPath
    Update-InfoBox
    Write-UiLog -LogBox $txtLog -Message ("Selected folder: {0}" -f $dialog.SelectedPath)
  }
})

$btnOpen.Add_Click({
  try {
    $path = Normalize-TargetPath -InputPath ([string]$comboPath.Text)
    Start-Process explorer.exe $path | Out-Null
    Write-UiLog -LogBox $txtLog -Message ("Opened folder: {0}" -f $path)
  }
  catch {
    Write-UiLog -LogBox $txtLog -Message ("Open failed: {0}" -f $_.Exception.Message)
  }
})

$btnApply.Add_Click({
  try {
    $result = Apply-Translation -AppPath ([string]$comboPath.Text)
    Write-UiLog -LogBox $txtLog -Message ("Applied patch to: {0}" -f $result.Target)
    Write-UiLog -LogBox $txtLog -Message ("Backup created: {0}" -f $result.Backup)
    Write-UiLog -LogBox $txtLog -Message ("Detected version: {0}" -f $result.Version)
    Update-InfoBox
    [System.Windows.Forms.MessageBox]::Show(
      "Done. TW patch applied successfully.",
      "Success",
      [System.Windows.Forms.MessageBoxButtons]::OK,
      [System.Windows.Forms.MessageBoxIcon]::Information
    ) | Out-Null
  }
  catch {
    Write-UiLog -LogBox $txtLog -Message ("Apply failed: {0}" -f $_.Exception.Message)
    [System.Windows.Forms.MessageBox]::Show(
      $_.Exception.Message,
      "Apply failed",
      [System.Windows.Forms.MessageBoxButtons]::OK,
      [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
  }
})

$btnRestore.Add_Click({
  try {
    $result = Restore-Translation -AppPath ([string]$comboPath.Text)
    Write-UiLog -LogBox $txtLog -Message ("Restored from backup: {0}" -f $result.RestoredFrom)
    Write-UiLog -LogBox $txtLog -Message ("Target: {0}" -f $result.Target)
    Write-UiLog -LogBox $txtLog -Message ("Detected version: {0}" -f $result.Version)
    Update-InfoBox
    [System.Windows.Forms.MessageBox]::Show(
      "Done. Files restored from latest backup.",
      "Restore completed",
      [System.Windows.Forms.MessageBoxButtons]::OK,
      [System.Windows.Forms.MessageBoxIcon]::Information
    ) | Out-Null
  }
  catch {
    Write-UiLog -LogBox $txtLog -Message ("Restore failed: {0}" -f $_.Exception.Message)
    [System.Windows.Forms.MessageBox]::Show(
      $_.Exception.Message,
      "Restore failed",
      [System.Windows.Forms.MessageBoxButtons]::OK,
      [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
  }
})

$btnExit.Add_Click({
  $form.Close()
})

$comboPath.Add_TextChanged({
  Update-InfoBox
})

Refresh-AppList
Update-InfoBox
Write-UiLog -LogBox $txtLog -Message "UI is ready."
[void]$form.ShowDialog()
