#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
venv="${HOME}/.venvs/ghd-zh-build"
python_bin="${venv}/bin/python"
pyinstaller_bin="${venv}/bin/pyinstaller"
out_dir="${repo_root}/dist/linux"
work_dir="${repo_root}/build/linux/pyinstaller-work"

if [[ ! -x "${python_bin}" ]]; then
  echo "Build venv not found: ${python_bin}" >&2
  exit 2
fi

mkdir -p "${out_dir}" "${work_dir}"

"${pyinstaller_bin}" \
  --noconfirm \
  --clean \
  --onefile \
  --name "GithubDesktopZhTool" \
  --distpath "${out_dir}" \
  --workpath "${work_dir}" \
  --specpath "${work_dir}" \
  --add-data "${repo_root}/Windows:Windows" \
  --add-data "${repo_root}/Linux:Linux" \
  "${repo_root}/tools/ghd_zh_tool.py"

echo "Linux package built at: ${out_dir}/GithubDesktopZhTool"
