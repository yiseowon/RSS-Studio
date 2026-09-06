#!/bin/zsh
set -euo pipefail

target_dir="${1:-${HOME}/Library/Application Support/RSS Studio/Backends/SAM21MLX}"
script_dir="${0:A:h}"
repository_url="https://github.com/eisneim/sam2.1_mlx.git"
weights_url="https://huggingface.co/eisneim/sam2.1_mlx/resolve/main/sam2.1_hiera_small.safetensors"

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
cp "${script_dir}/worker.py" "${target_dir}/worker.py"

python3.13 -m venv "${target_dir}/.venv"
"${target_dir}/.venv/bin/pip" install --upgrade pip
"${target_dir}/.venv/bin/pip" install mlx opencv-python-headless numpy safetensors huggingface-hub

if [[ ! -f "${target_dir}/weights/sam2.1_hiera_small.safetensors" ]]; then
  curl --fail --location --output "${target_dir}/weights/sam2.1_hiera_small.safetensors.part" "${weights_url}"
  mv "${target_dir}/weights/sam2.1_hiera_small.safetensors.part" "${target_dir}/weights/sam2.1_hiera_small.safetensors"
fi

"${target_dir}/.venv/bin/python" -m py_compile "${target_dir}/worker.py"
print "SAM 2.1 MLX installed at ${target_dir}"
