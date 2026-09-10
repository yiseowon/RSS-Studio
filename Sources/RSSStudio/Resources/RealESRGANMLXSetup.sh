#!/bin/bash
set -euo pipefail

backend_root="${RSS_REALESRGAN_MLX_ROOT:-$HOME/Library/Application Support/RSS Studio/Backends/RealESRGANMLX}"
source_root="$backend_root/source"
venv_root="$backend_root/.venv"
weights_root="$backend_root/weights/Real-ESRGAN-animevideov3"
revision="52c0fc1044277900b995308095a1f3cc484a3581"
python_binary="${RSS_PYTHON:-/opt/homebrew/bin/python3.13}"

if [[ ! -x "$python_binary" ]]; then
    python_binary="$(command -v python3)"
fi

mkdir -p "$backend_root" "$weights_root"
if [[ ! -d "$source_root/.git" ]]; then
    git clone https://github.com/xocialize/realesrgan-mlx.git "$source_root"
fi
git -C "$source_root" fetch --depth 1 origin "$revision"
git -C "$source_root" checkout --detach "$revision"

"$python_binary" -m venv "$venv_root"
"$venv_root/bin/python" -m pip install --upgrade pip
"$venv_root/bin/python" -m pip install "$source_root"
"$venv_root/bin/python" - "$weights_root" <<'PY'
import sys
from huggingface_hub import snapshot_download

snapshot_download(
    repo_id="mlx-community/Real-ESRGAN-animevideov3",
    local_dir=sys.argv[1],
    allow_patterns=["*.safetensors", "*.json", "LICENSE*", "README*"],
)
PY

echo "Installed Real-ESRGAN MLX anime-video finisher at $backend_root"
