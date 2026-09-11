# RSS Studio Pro

RSS Studio Pro는 **macOS와 Apple Silicon을 위한 로컬 우선 2D 애니메이션 제작 도구**입니다. 한 문장으로 영상을 뽑는 생성기가 아니라, 사용자가 샷·레이어·키프레임·노출표·레퍼런스·Take를 직접 관리하는 전문 제작 환경을 목표로 합니다.

현재 저장소는 동작하는 MVP입니다. 프로젝트 편집, 이미지 기반 샷 구성, MLX 이미지 편집, 이미지 투 비디오 생성, Metal 합성, Take 비교와 시퀀스 출력까지 하나의 macOS 앱에서 연결합니다. 다만 생성 모델의 작화 일관성과 복수 인물 연기는 아직 상업 애니메이션 완성도에 도달하지 않았습니다.

## 설계 기준

- 기준 장비: MacBook Pro, Apple Silicon, 48GB unified memory
- 프로젝트 규격: 1920×1080, 24fps
- 샷 길이: 2~10초
- 프리뷰: 빠른 반복과 동작 확인 우선
- 최종 렌더: 속도보다 품질 우선
- 저장 방식: 이미지·영상 자산을 포함하는 이동 가능한 `.rssproject` 패키지
- 실행 원칙: 가능한 처리는 로컬에서 수행하고 MLX, Metal, Core ML을 사용

## 현재 구현된 기능

### 프로젝트와 설정집

- 최근 프로젝트 시작 화면과 새 프로젝트 생성
- Character Bible: 설명, 외형 항목, 정체성 규칙, 승인된 레퍼런스
- Location Bible: 장소 설명과 레퍼런스
- Style Bible: 선화, 채색, 음영, 배경, 조명, 카메라, 움직임, 금지 요소로 분리된 스타일 정의
- 작화 레퍼런스 분석과 프롬프트용 스타일 정보 생성
- 프로젝트 단위 렌더러 바인딩

### 샷 편집

- 샷 추가·복제·삭제와 2~10초 길이 설정
- Character, Background, Prop, Effect 레이어
- 한 장면 이미지에 들어간 주·보조 캐릭터 Bible 연결과 개별 정체성 프롬프트
- 이미지·오디오 가져오기
- 위치, 크기, 회전, 불투명도 키프레임과 hold/linear/ease 보간
- Camera, World Time, Layer 트랙
- X-Sheet/Exposure 편집
- foreground/background 점과 add/erase 브러시를 이용한 마스크 입력
- SAM 2.1 MLX 캐릭터 분리
- Depth Anything V2 Core ML 깊이맵 생성과 오버레이
- 시간대별 접촉 가이드, 캐릭터별 연기 비트, 대사 큐, 간단한 립싱크 데이터

### 생성과 렌더

- Qwen Image Edit 2511 MLX 이미지 편집: 빠른 4-bit와 Final용 8-bit 경로
- 세로 레퍼런스를 16:9 샷 캔버스에 준비하고 생성 결과 크기를 검증
- LTX 2.5 MLX 첫 프레임 기반 영상 생성
- Final 렌더용 Real-ESRGAN MLX 애니 영상 선화 복원과 1080p 마감
- Core Image/Metal 레이어 합성 및 HEVC `.mov` 출력
- 프리뷰와 최종 렌더 분리
- 진행 상태, 현재 작업, 예상 잔여 시간 표시
- Take 생성·승인·거절·승격·재시도·삭제·A/B 비교
- 승인 Take를 이어 붙인 시퀀스 출력과 SRT 자막 출력
- 렌더 전 제작 검사와 결과 영상 품질 검사
- 승인된 정면·측면·3/4 Character Bible 레퍼런스를 함께 사용하는 얼굴 중심 일관성 검사

### 일관성 제어

레이어마다 다음 `LockPolicy`를 지정할 수 있습니다.

| 정책 | 의미 |
| --- | --- |
| `HARD_PIXEL` | 해당 픽셀을 그대로 보존 |
| `LAYER` | 레이어 경계와 내용을 강하게 보존 |
| `STRUCTURE` | 포즈·형태·공간 구조를 보존 |
| `IDENTITY` | 캐릭터의 얼굴·의상·고유 특징을 보존 |
| `STYLE` | 선화·채색·음영 등 작화 특성을 보존 |
| `FREE` | 생성 모델이 자유롭게 변경 가능 |

렌더 전 `RenderPlanCompiler`가 이 정책을 백엔드가 이해하는 실행 지시로 변환합니다. 선택한 백엔드가 요청한 잠금을 보장할 수 없으면 조용히 무시하지 않고 렌더를 거부합니다.

## 화면 구성과 기본 사용 순서

처음 프로젝트를 만드는 단계부터 최종 영상 출력까지의 자세한 설명은 [RSS Studio Pro 사용설명서](docs/RSS-Studio-Pro-사용설명서.md)를 참고하세요.

상단 작업 공간은 `PROJECT → BOARD → SHOT → EDIT → REVIEW → TRAIN → DELIVER` 순서로 사용합니다.

1. **PROJECT**에서 Character/Location/Style Bible을 만들고 레퍼런스를 추가합니다.
2. **BOARD**에서 샷을 추가하고 순서를 잡습니다.
3. **SHOT**에서 이미지와 오디오를 가져오고 레이어 종류와 LockPolicy를 정합니다. 두 인물이 함께 있는 이미지라면 주 캐릭터와 `함께 있는 캐릭터`를 각각 연결합니다.
4. **EDIT**에서 Direction에 인물, 행동, 속도, 감정을 구체적으로 적습니다. Motion Beat와 카메라 키프레임, Exposure를 필요한 프레임에 추가합니다.
5. **REVIEW**에서 `Create Preview`로 동작을 확인합니다. 결과가 괜찮으면 Take를 승인하거나 승격하고 `Create Final`을 실행합니다.
6. 선택적으로 **TRAIN**에서 권리를 확보한 이미지·설명 데이터로 Anime Core LoRA 파일럿을 실행합니다.
7. **DELIVER**에서 샷별 승격 Take를 검사한 뒤 전체 시퀀스와 자막을 출력합니다.

프로젝트는 macOS 문서 방식으로 저장됩니다. `⌘S`, **파일 → 저장**, 또는 상단 저장 아이콘을 누르고 `.rssproject` 위치를 지정하면 이후 변경 사항이 같은 패키지에 저장됩니다. 생성된 Take도 패키지의 `Takes/`에 함께 들어갑니다.

더 자세한 조작 순서는 [실전 사용설명서](docs/RSS-Studio-%EC%8B%A4%EC%A0%84-%EC%82%AC%EC%9A%A9%EC%84%A4%EB%AA%85%EC%84%9C.md)를 참고하세요.

자체 애니 작화 튜닝의 기반 모델 비교, 데이터 설계와 검증 기준은 [RSS Anime Core 기술 조사](docs/RSS-Anime-Core-%EA%B8%B0%EC%88%A0%EC%A1%B0%EC%82%AC.md)에 정리되어 있습니다. 바로 실행할 첫 실험 사양은 [RSS Anime Core 첫 학습 계획](docs/RSS-Anime-Core-%EC%B2%AB%ED%95%99%EC%8A%B5%EA%B3%84%ED%9A%8D.md)을 참고하세요.

## 요구 사항

- macOS 15 이상
- Apple Silicon Mac
- Xcode 16 이상과 Swift 6.2 toolchain
- 영상 생성 사용 시 충분한 여유 저장 공간
- LTX 사용 시 Homebrew `ffmpeg`

모든 모델은 저장소에 포함하지 않습니다. 모델 캐시와 개발용 런타임을 합치면 수십 GB가 필요할 수 있습니다.

## 빌드와 실행

```sh
git clone https://github.com/yiseowon/RSS-Studio.git
cd RSSStudio
swift test
swift run RSSStudio
```

Xcode에서는 `Package.swift`를 열고 `RSSStudio` executable scheme을 실행해도 됩니다.

Finder에서 실행할 수 있는 개발용 앱 번들은 다음 명령으로 재현할 수 있습니다.

```sh
./scripts/build-app.sh
open "dist/RSS Studio Pro.app"
```

이 번들은 로컬 테스트용 ad-hoc 서명을 사용합니다. 다른 Mac에 배포하려면 Developer ID 서명과 공증이 별도로 필요합니다.

모델 없이도 프로젝트 편집, 저장, 데이터 모델 테스트와 deterministic Metal compositor를 사용할 수 있습니다. 생성 관련 버튼은 해당 런타임이 준비된 경우에만 활성화됩니다.

## 로컬 모델 설정

### SAM 2.1 MLX

저장소의 설치 스크립트가 기본적으로 `~/Library/Application Support/RSS Studio/Backends/SAM21MLX` 아래에 Python 환경, 소스와 Small checkpoint를 준비합니다.

```sh
./Backends/SAM21MLX/setup.sh
```

다른 위치를 사용할 때는 다음 환경 변수를 설정할 수 있습니다.

```sh
export RSS_SAM21_PYTHON=/path/to/python
export RSS_SAM21_WORKER=/path/to/worker.py
export RSS_SAM21_SOURCE=/path/to/sam2.1_mlx/src
export RSS_SAM21_WEIGHTS=/path/to/sam2.1_hiera_small.safetensors
```

### Depth Anything V2 Core ML

기본 설치 위치는 다음과 같습니다.

```text
~/Library/Application Support/RSS Studio/Backends/DepthAnythingV2/DepthAnythingV2SmallF16.mlpackage
```

다른 모델 패키지는 `RSS_DEPTH_ANYTHING_MODEL`로 지정합니다.

### Qwen Image Edit 2511 MLX

앱은 기본적으로 `~/.local/bin/mlxgen`과 Hugging Face 기본 캐시를 사용합니다. Draft와 Balanced는 `AbstractFramework/qwen-image-edit-2511-4bit`, Final은 더 많은 메모리를 사용하는 `AbstractFramework/qwen-image-edit-2511-8bit`를 선택합니다. 개발 저장소 안의 `.venv/bin/mlxgen`도 인식합니다.

```sh
mlxgen download --model AbstractFramework/qwen-image-edit-2511-4bit
mlxgen download --model AbstractFramework/qwen-image-edit-2511-8bit
```

8-bit 모델이 없으면 Final 선택 상태를 앱에서 명확히 표시하고 생성을 비활성화합니다. 4-bit로 조용히 대체하지 않습니다.

```sh
export RSS_QWEN_EDIT_EXECUTABLE=/path/to/mlxgen
export HF_HOME=/path/to/huggingface-cache
```

### LTX 2.5 MLX

배포 환경의 기본 위치는 다음과 같습니다.

```text
~/Library/Application Support/RSS Studio/Backends/LTX25MLX/.venv/bin/ltx-2-mlx
~/Library/Application Support/RSS Studio/Backends/LTX25MLX/model
```

개발 환경에서는 `work/ltx-venv`와 `work/models/ltx-2.5-q4`도 인식합니다. 필요한 경로를 직접 지정할 수 있습니다.

```sh
export RSS_LTX_EXECUTABLE=/path/to/ltx-2-mlx
export RSS_LTX_MODEL=/path/to/ltx-2.5-q4
export RSS_FFMPEG=/opt/homebrew/bin/ffmpeg
export RSS_LTX_GEMMA_CACHE=/path/to/models--mlx-community--gemma-3-12b-it-4bit
```

### Real-ESRGAN MLX 애니 영상 마감

Final 렌더는 LTX가 만든 프레임을 프로젝트 해상도로 출력하기 전에 `realesr-animevideov3` MLX 모델로 선화와 디테일을 복원합니다. 앱의 **설정 → 애니 영상 Final 마감**에서 설치와 준비 상태를 확인할 수 있습니다. 직접 설치하려면 다음 명령을 실행합니다.

```sh
./Backends/RealESRGANMLX/setup.sh
```

기본 설치 위치는 `~/Library/Application Support/RSS Studio/Backends/RealESRGANMLX`입니다. 설치되지 않은 Mac에서도 Final 렌더는 Lanczos 1080p 출력으로 완료되며, 사용한 마감 경로는 Take 메모에 기록됩니다. Real-ESRGAN은 프레임별 복원 단계이므로 얼굴이나 손의 시간축 변형 자체를 고치는 모델은 아닙니다. 장기적으로 SeedVR2 계열을 같은 `VideoFinisher` 경계에 추가할 수 있습니다.

## 데이터와 렌더러 구조

`RSSCore`는 SwiftUI 화면이나 특정 모델에 의존하지 않습니다.

```text
RSSProject
├── Character / Location / Style Bible
├── Shot
│   ├── Layer + LockPolicy
│   ├── Track + Keyframe
│   ├── X-Sheet / Exposure
│   ├── Performance Beat / Contact Constraint
│   └── Take / RenderPlan
└── Renderer Binding

ShotEngine
├── RenderRouter
├── MetalCompositorRenderer
├── LTXVideoRenderer
└── ExternalProcessRenderer
```

외부 렌더러는 JSON manifest와 `.rssproject` 요청 패키지를 사용하는 프로세스 플러그인으로 연결할 수 있습니다. 이 구조 덕분에 향후 SCAIL, Wan, AniSora, VACE, ToonComposer 계열을 UI를 다시 만들지 않고 추가할 수 있습니다.

## 테스트

일반 테스트는 모델 다운로드 없이 실행됩니다.

```sh
swift test
```

실제 모델을 사용하는 무거운 생성 검사는 환경 변수로 명시적으로 켭니다.

```sh
RSS_LIVE_HITORI=1 swift test --filter HitoriLiveGenerationTests
RSS_ONE_NOTE=1 swift test --filter OneNoteProductionTests
RSS_LIVE_FINISH=1 swift test --filter realESRGANMLXVideoFinishing
```

이 검사는 로컬 모델, 충분한 저장 공간과 긴 실행 시간이 필요하며 결과물을 `work/` 아래에 만듭니다.

## 저장소에 포함하지 않는 항목

- ML 모델과 Hugging Face 캐시
- Python virtual environment
- `.rssproject` 작업 파일과 생성 영상
- Xcode/Swift 빌드 산출물
- 테스트에 사용한 제3자 캐릭터 이미지와 임시 미디어

각 레퍼런스와 학습 데이터의 사용 권리는 사용자가 직접 확인해야 합니다.

## 현재 한계

- LTX 기반 영상의 얼굴, 손, 선화와 다인물 정체성은 샷에 따라 흔들릴 수 있습니다.
- Real-ESRGAN MLX 마감은 선화와 프레임 디테일을 개선하지만 LTX에서 이미 발생한 잘못된 동작이나 인물 변형을 되돌리지는 못합니다.
- Anime Core 학습기는 FLUX.2 Klein LoRA의 실험적 로컬 학습 경로입니다. 적은 데이터의 결과는 편차가 크므로 검증 이미지 비교 후 체크포인트를 선택해야 합니다.
- Style Bible의 텍스트 규칙은 자동 적용되지만, 작화 이미지는 장면 내용이 섞이는 것을 막기 위해 사용자가 `Drawing Look`에서 직접 고른 경우에만 생성 모델에 전달됩니다.
- `HARD_PIXEL`, 복잡한 animated layer, contact constraint를 영상 생성 백엔드가 보장하지 못하는 경우 해당 요청은 거부됩니다.
- 최종 1080p 출력이 가능해도 생성 모델의 내부 해상도와 정보량 자체가 1080p 품질을 보장하지는 않습니다.
- 모델 자동 설치, 서명·공증된 배포 앱과 복구 가능한 다운로드 관리자는 아직 포함되지 않았습니다.

## 주요 디렉터리

```text
Sources/RSSCore/       데이터 모델, 저장, 렌더 계획, 로컬 백엔드
Sources/RSSStudio/     SwiftUI macOS 앱과 작업 공간 UI
Tests/RSSCoreTests/    단위·회귀·선택형 실제 모델 테스트
Backends/SAM21MLX/     SAM worker와 설치 스크립트
docs/                  사용설명서, 설계 및 점검 기록
```

## 개발 상태

이 프로젝트는 아직 배포판이 아닌 개발 중 MVP입니다. 프로젝트 포맷에는 schema version 검증이 있지만, 중요한 작업 파일은 별도로 백업하는 것을 권장합니다. 라이선스는 아직 지정하지 않았습니다.
