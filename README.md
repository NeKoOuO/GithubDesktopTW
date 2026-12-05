# GithubDesktopTW

### 目前最新版本 3.5.6（Windows；對照檔與繁中產物來自 [B.M GitHub Desktop 正體中文化](https://github.com/BoringMan314/bm-githubdesktop-tw)，依 [MIT License](LICENSE) 授權，`Copyright (c) 2026 BoringMan314`）

此工具為 GitHubDesktop 的正體中文化。

GitHubDesktop官網：https://desktop.github.com

---

### Windows

開啟 `GithubDesktopZhTool.exe`，點選即可。
>翻譯有關問題、錯字，可以開 Issue 回饋

#### Windows UI Tool (new)

新增 `Windows/GithubDesktopZhTool.UI.ps1`，提供：

- 自動偵測 GitHub Desktop 安裝路徑
- 顯示目前版本資訊
- 一鍵套用繁中檔案（會先自動備份）
- 一鍵還原最近一次備份

執行方式（PowerShell）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Windows\GithubDesktopZhTool.UI.ps1
```

自我檢查（不開 GUI）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Windows\GithubDesktopZhTool.UI.ps1 -SelfTest
```

---

### Cross-platform CLI + Packaging

新增跨平台工具：`tools/ghd_zh_tool.py`  
支援 `Windows / Linux / WSL Ubuntu / Android(Termux)`。

> 建議在純英文路徑建置（例如 `C:\Users\weifl\AppData\Local\ghd-repo-build`），可避免部分打包工具在中文路徑下失敗。

常用指令：

```powershell
python .\tools\ghd_zh_tool.py self-test
python .\tools\ghd_zh_tool.py detect --platform windows
python .\tools\ghd_zh_tool.py detect --platform wsl --distro Ubuntu
python .\tools\ghd_zh_tool.py apply --platform windows
python .\tools\ghd_zh_tool.py apply --platform wsl --distro Ubuntu
python .\tools\ghd_zh_tool.py restore --platform windows
```

#### Build: Windows EXE

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build\windows\bootstrap_windows.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\build\windows\build_windows.ps1
```

輸出：`dist\windows\GithubDesktopZhTool.exe`

#### Build: Linux binary (through WSL Ubuntu)

```powershell
wsl -d Ubuntu -- bash -lc "chmod +x /mnt/c/Users/weifl/OneDrive/文件/GitHub/GithubDesktopTW/build/linux/bootstrap_wsl_ubuntu.sh && /mnt/c/Users/weifl/OneDrive/文件/GitHub/GithubDesktopTW/build/linux/bootstrap_wsl_ubuntu.sh"
powershell -NoProfile -ExecutionPolicy Bypass -File .\build\linux\build_linux_from_windows.ps1
```

輸出：`dist/linux/GithubDesktopZhTool`

#### Package: Android (Termux)

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build\android\package_termux.ps1
```

輸出：`dist/android/GithubDesktopZhTool-Termux.zip`

---

### Mac

將裡面的 `main.js` 和 `renderer.js` 複製替換本地 GithubDesktop 資料

本地 GithubDesktop 資料夾目錄一般為：/Applications/GitHub Desktop.app/Contents/Resources/app
>由於本人身邊設備只有 Windows，翻譯有關問題無法測試，有問題請使用簡中原版

---

### Linux

Linux版 GithubDesktop 倉庫：https://github.com/shiftkey/desktop

將裡面的 `main.js` 和 `renderer.js` 複製替換本地 GithubDesktop 資料

本地 GithubDesktop 資料夾目錄一般為：/usr/lib/github-desktop/resources/app
>由於本人身邊設備只有 Windows，翻譯有關問題無法測試，有問題請使用簡中原版

---

工具原地址：[GithubDesktopZhTool](https://github.com/robotze/GithubDesktopZhTool)
