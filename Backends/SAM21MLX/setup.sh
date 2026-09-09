#!/bin/zsh
set -euo pipefail

target_dir="${1:-${HOME}/Library/Application Support/RSS Studio/Backends/SAM21MLX}"
script_dir="${0:A:h}"
repository_url="https://github.com/eisneim/sam2.1_mlx.git"
repository_commit="036f2d02a9069871fd2bf47109ff3b522cd222c4"
weights_url="https://huggingface.co/eisneim/sam2.1_mlx/resolve/main/sam2.1_hiera_small.safetensors"
weights_sha256="0b3a0198309acc9d1879d0a78aedc4adea10cf2fa9ff6ab173872fc6f4ae3eef"

if [[ "${2:-}" == "--check" ]]; then
  test -x "${target_dir}/.venv/bin/python"
  test -f "${target_dir}/worker.py"
  test -d "${target_dir}/sam2.1_mlx/src"
  test -f "${target_dir}/weights/sam2.1_hiera_small.safetensors"
  print "SAM 2.1 MLX is ready at ${target_dir}"
  exit 0
fi

mkdir -p "${target_dir}/weights"
if [[ ! -d "${target_dir}/sam2.1_mlx/.git" ]]; then
    git clone --depth 1 "${repository_url}" "${target_dir}/sam2.1_mlx"
fi
git -C "${target_dir}/sam2.1_mlx" fetch --depth 1 origin "${repository_commit}"
git -C "${target_dir}/sam2.1_mlx" checkout --detach "${repository_commit}"
cp "${script_dir}/worker.py" "${target_dir}/worker.py"

python3.13 -m venv "${target_dir}/.venv"
"${target_dir}/.venv/bin/pip" install --upgrade pip
"${target_dir}/.venv/bin/pip" install \
    mlx==0.31.2 \
    opencv-python-headless==5.0.0.93 \
    numpy==2.5.2 \
    safetensors==0.8.0 \
    huggingface-hub==1.30.0

if [[ ! -f "${target_dir}/weights/sam2.1_hiera_small.safetensors" ]]; then
  curl --fail --location --output "${target_dir}/weights/sam2.1_hiera_small.safetensors.part" "${weights_url}"
  mv "${target_dir}/weights/sam2.1_hiera_small.safetensors.part" "${target_dir}/weights/sam2.1_hiera_small.safetensors"
fi
actual_sha256="$(shasum -a 256 "${target_dir}/weights/sam2.1_hiera_small.safetensors" | awk '{print $1}')"
[[ "${actual_sha256}" == "${weights_sha256}" ]] || { print -u2 "SAM checkpoint checksum mismatch"; exit 1; }

"${target_dir}/.venv/bin/python" -m py_compile "${target_dir}/worker.py"
print "SAM 2.1 MLX installed at ${target_dir}"
