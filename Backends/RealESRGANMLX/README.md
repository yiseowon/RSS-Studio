# Real-ESRGAN MLX final finisher

`setup.sh` installs the optional Apple Silicon anime-video finishing backend into:

```text
~/Library/Application Support/RSS Studio/Backends/RealESRGANMLX
```

The installer pins [xocialize/realesrgan-mlx](https://github.com/xocialize/realesrgan-mlx) and downloads the `mlx-community/Real-ESRGAN-animevideov3` weights. RSS Studio Pro uses it only for Final renders; Preview remains fast. If the backend is absent, Final rendering uses the built-in Lanczos 1080p finishing path.

Run the installer directly or use **RSS Studio Pro → 설정 → 모델 및 저장 공간**:

```sh
./Backends/RealESRGANMLX/setup.sh
```
