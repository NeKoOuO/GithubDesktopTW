#!/usr/bin/env bash
set -euo pipefail

venv="${HOME}/.venvs/ghd-zh-build"
python3 -m venv "${venv}"
source "${venv}/bin/activate"
python -m pip install --upgrade pip setuptools wheel pyinstaller

echo "WSL Ubuntu build environment ready: ${venv}"
