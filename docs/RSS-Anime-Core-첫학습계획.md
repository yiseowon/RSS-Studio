# RSS Anime Core 첫 학습 계획

## 선택

- 학습 기반: FLUX.2 Klein Base 4B
- 로컬 trainer: MFLUX 0.19.1
- 첫 모델명: RSS Anime Core v0.1
- 첫 목표: 영상이 아닌 2D 애니 키프레임 작화 개선
- 현재 Qwen과 LTX: 제거하지 않고 편집과 움직임 단계에 유지

## 실행 체크리스트

- [x] MFLUX 0.19.1 독립 환경 설치
- [x] FLUX.2 Klein Base 4B 다운로드 및 로컬 캐시 확인
- [x] 정확히 12장인 smoke dataset 준비
- [x] 512px, rank 8, 2 epoch(24 update) 학습
- [x] checkpoint 파일 생성 확인
- [x] 60 update checkpoint에서 중단 후 resume 확인
- [x] 동일 seed에서 base/LoRA 출력 차이 확인
- [x] 실제 실행 시간과 peak memory 기록
- [ ] 200장 Style Pilot dataset 준비
- [ ] shot 단위 train/validation 분리
- [ ] 768px, rank 16, 800~1,200 update 실행
- [ ] 100 update마다 checkpoint와 preview 저장
- [ ] 고정 24개 프롬프트 × 3 seed A/B 평가
- [ ] 승인 checkpoint를 Style Bible에 등록

## 2026-09-10 실측 결과

- 공식 애니 장면 12장, 고유 캡션 12개로 24 update smoke와 120 update pilot을 완료했다.
- 60 update에서 강제 중단한 뒤 같은 checkpoint로 재개해 120 update checkpoint를 생성했다.
- 120 update 로그 기준 첫 loss는 `0.5311`, 마지막 loss는 `0.5870`이었다. 소량 데이터의 단일 loss는 품질 판정값으로 쓰지 않고 고정 seed A/B를 우선한다.
- 24 update smoke는 약 5분 43초였고 OS가 기록한 peak footprint는 약 48.2GB, swap은 0이었다.
- 학습 어댑터를 포함한 512×288, 40-step 생성은 약 30초였고 peak MLX memory는 18.48GB였다.
- 보지 않은 복도 측면 투샷에서 강도 1.6 어댑터는 base보다 얼굴 비율, 눈, 머리카락, 교복 선, 평면 색을 정돈했다.
- 12장 pilot은 학습 경로 검증에는 합격했지만 원작 작화 재현에는 부족하다. 다음 품질 판단은 shot 단위로 분리한 200장 데이터로 진행한다.

## Smoke config 초안

```json
{
  "model": "flux2-klein-base-4b",
  "data": "DATASET_PATH",
  "seed": 20260910,
  "steps": 40,
  "guidance": 1.0,
  "quantize": null,
  "low_ram": true,
  "max_resolution": 512,
  "training_loop": {
    "num_epochs": 2,
    "batch_size": 1,
    "timestep_low": 25,
    "timestep_high": 40
  },
  "optimizer": {
    "name": "AdamW",
    "learning_rate": 0.0001
  },
  "checkpoint": {
    "output_path": "OUTPUT_PATH",
    "save_frequency": 12
  },
  "monitoring": {
    "plot_frequency": 5,
    "generate_image_frequency": 12
  },
  "lora_layers": {
    "targets": [
      {
        "module_path": "transformer_blocks.{block}.attn.to_q",
        "blocks": { "start": 0, "end": 5 },
        "rank": 8
      },
      {
        "module_path": "transformer_blocks.{block}.attn.to_k",
        "blocks": { "start": 0, "end": 5 },
        "rank": 8
      },
      {
        "module_path": "transformer_blocks.{block}.attn.to_v",
        "blocks": { "start": 0, "end": 5 },
        "rank": 8
      },
      {
        "module_path": "transformer_blocks.{block}.attn.to_out",
        "blocks": { "start": 0, "end": 5 },
        "rank": 8
      },
      {
        "module_path": "single_transformer_blocks.{block}.attn.to_qkv_mlp_proj",
        "blocks": { "start": 0, "end": 20 },
        "rank": 8
      },
      {
        "module_path": "single_transformer_blocks.{block}.attn.to_out",
        "blocks": { "start": 0, "end": 20 },
        "rank": 8
      }
    ]
  }
}
```

이 설정은 장기 학습용 확정값이 아니다. 48GB 머신에서 forward, backward, checkpoint, resume가 모두 되는지 측정하기 위한 최소 실험이다. smoke 결과에 따라 `low_ram`, 해상도, rank와 학습 대상 layer를 조정한다.

설정의 최상위 `steps: 40`은 학습 update 수가 아니라 학습 중 preview에 사용하는 denoising step이다. 실제 update 수는 데이터 수, epoch와 batch 크기로 결정된다.

## 학습 폴더 형식

```text
dataset/
├── frame_0001.png
├── frame_0001.txt
├── frame_0002.png
├── frame_0002.txt
├── preview_01.png
└── preview_01.txt
```

Caption 예시:

```text
rss_tv2d, medium shot, a girl seated at a classroom desk, three-quarter profile,
holding a sheet of paper, flat cel shading, two shadow tones, clean line art
```

## 첫 평가 장면

1. 교실 창가에 앉은 인물의 측면 얼굴
2. 책상 위 종이를 양손으로 드는 상반신
3. 기타를 앉아서 연주하는 전신
4. 복도에서 대화하는 두 인물
5. 인물이 없는 교실 원경
6. 저녁 거리의 뒷모습
7. 웃음, 당황, 슬픔의 표정 비교
8. 같은 캐릭터의 정면·3/4·좌우 측면

## 합격 후 제품 연결

- Style Bible에 Adapter 선택과 승인 버전 추가
- RenderPlan에 adapter ID, SHA-256, 강도 기록
- Take마다 학습 모델과 checkpoint 재현 가능
- 일반 사용자는 `RSS Anime Core`만 보고 세부 hidden prompt와 adapter stack은 자동 적용
- Style Lab에서만 base/LoRA A/B와 checkpoint 승인을 제공
