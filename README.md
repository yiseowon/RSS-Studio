# RSS Studio

macOS/Apple Silicon용 고품질 2D 애니메이션 제작 환경의 첫 실행 골격이다. 프로젝트 데이터와 Shot Engine은 UI 및 특정 생성 모델에서 분리되어 있다.

## 실행

```sh
swift run RSSStudio
```

## 현재 포함된 기반

- 1080p/24fps 프로젝트와 2~10초 shot 제약
- Character, Location, 분해형 Style Bible
- Layer, Track, Keyframe, X-Sheet/Exposure, Take
- 6단계 LockPolicy
- renderer protocol, registry/router, async Shot Engine
- 원자적 JSON 프로젝트 저장과 schema version 검사
- ML backend 연동 전 end-to-end 경로를 검증하는 manifest renderer
- 이동 가능한 `.rssproject` 패키지(`project.json + Assets/`) 열기/저장
- 이미지 자산 가져오기와 프로젝트 내 포함
- Preview/Final 렌더와 Take 상태·결과 기록
- LockPolicy를 backend 실행 지시로 변환하는 Render Plan compiler
- Metal/Core Image 레이어 합성과 1080p HEVC `.mov` 출력
- 독립 Camera/World Time/Layer 트랙과 시간 구간 상호작용 constraint
- playhead와 2콤마 exposure 편집, 프레임별 X-Sheet 합성
- 승인 상태가 있는 Character/Location reference와 8분할 Style Bible
- semantic layer/depth/rig/mesh 및 프로젝트별 model binding
- Character/Location/Style Bible 편집 화면
- JSON manifest 기반 외부 renderer 프로세스 계약과 프로젝트별 renderer 선택
- Layer Track의 hold/linear/ease 보간과 위치·회전·크기·opacity 애니메이션
- playhead 기반 레이어 transform keyframe 편집기
- 캔버스 foreground/background 점 프롬프트와 SAM 2.1 MLX RGBA 분리
- Add/Erase mask brush, 원본+mask 합성, generated layer 승인·거절
- Qwen Image Edit 2511 4-bit MLX 레이어 편집과 마스크 제한 편집
- LTX 2.5 MLX 첫 프레임 image-to-video Shot 렌더링

## SAM 2.1 개발 환경

현재 adapter는 프로젝트의 `.venv`, `Backends/SAM21MLX/worker.py`, `work/vendor/sam2.1_mlx`를 사용한다. Small checkpoint는 `work/vendor/sam2.1_mlx/weights/sam2.1_hiera_small.safetensors`에 둔다. 캔버스에서 레이어를 선택하고 점을 추가한 뒤 **Segment with SAM**을 실행하면 원본을 유지한 채 새 cutout layer가 생성된다.

Qwen 편집은 MLX-Gen의 `AbstractFramework/qwen-image-edit-2511-4bit`를 사용한다. 선택 레이어에 편집 지시를 입력하면 결과가 승인 전 새 레이어로 들어오며, mask가 있으면 생성 레이어에도 그대로 적용되어 바깥 영역을 보존한다.

LTX 영상 렌더는 `work/ltx-venv`와 `work/models/ltx-2.5-q4`를 개발 환경에서 찾는다. Shot에 motion prompt를 쓰고 LTX 2.5 MLX renderer를 선택하면 첫 번째 visible image layer를 24fps 영상으로 만들고 정확한 Shot 길이로 잘라 Take에 저장한다.
