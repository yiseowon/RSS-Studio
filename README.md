# RSS Studio Pro

**RSS Studio Pro**는 Apple Silicon Mac에서 2D 애니메이션을 샷 단위로 제작하는 SwiftUI 앱입니다. 캐릭터와 장소의 기준 이미지, 작화 규칙, 레이어, 키프레임과 노출표를 같은 프로젝트에 보관합니다. 편집한 샷을 로컬 영상 생성 백엔드에 전달하고, 여러 테이크를 비교해 선택한 결과를 시퀀스와 자막으로 내보낼 수 있습니다.

프로젝트의 기본 화면은 1920 × 1080, 24 fps이며 샷 하나의 길이는 2–10초입니다. 새 프로젝트를 만들 때 해상도와 프레임 속도를 선택할 수 있습니다. 앱 실행, 프로젝트 편집과 뷰어 재생에는 모델 설치가 필요 없습니다.

## 실행 화면

예시 프로젝트 **달빛 정거장**의 샷 편집기입니다. 왼쪽에서 레이어를 고르고 하단 타임라인에서 재생 헤드를 움직이면 해당 프레임의 합성을 확인할 수 있습니다.

![RSS Studio Pro 샷 편집기에서 달빛 정거장의 레이어, 합성 화면과 타임라인을 확인하는 모습](docs/screenshots/rss-shot.jpg)

같은 프로젝트의 보드에서 샷 네 개의 썸네일과 선택한 샷의 연출 노트를 확인할 수 있습니다.

![RSS Studio Pro 보드에서 달빛 정거장의 샷 목록과 연출 노트를 확인하는 모습](docs/screenshots/rss-board.jpg)

## 시작하기

### 필요 환경

- Apple Silicon Mac과 macOS 15 이상
- Swift 6.2 이상과 macOS SDK. Xcode 또는 호환되는 Command Line Tools를 사용합니다.
- 영상 생성과 복원에는 선택한 백엔드의 런타임, 가중치, 여유 저장 공간이 필요합니다. 기존 생성 실험은 48GB 통합 메모리 환경을 기준으로 하며, 모델 캐시와 런타임은 수십 GB를 사용할 수 있습니다.

### 빌드와 실행

```sh
git clone https://github.com/yiseowon/RSS-Studio.git
cd RSS-Studio
./scripts/build-app.sh
open "dist/RSS Studio Pro.app"
```

스크립트는 Swift release 빌드를 Finder에서 열 수 있는 `.app`으로 묶고 개발용 ad-hoc 서명을 적용합니다. 터미널에서는 `swift run RSSStudio`를 실행할 수 있고, Xcode에서는 `Package.swift`를 열어 `RSSStudio` scheme을 실행할 수 있습니다. 여러 Mac에 배포할 패키지에는 별도의 Developer ID 서명과 공증이 필요합니다.

앱을 열고 **새 프로젝트**를 선택합니다. **보드**에서 연출 노트를 적고, **샷**에서 배경 또는 캐릭터 레이어에 이미지를 가져옵니다. 하단 타임라인에서 다른 프레임을 선택해 레이어나 카메라의 변형 키프레임을 추가한 뒤 **재생**으로 움직임을 확인할 수 있습니다. `⌘S`로 저장할 위치를 선택하면 편집 내용과 사용 자산이 `.rssproject` 패키지에 들어갑니다.

## 작업 공간

| 작업 공간 | 작업 내용 |
| --- | --- |
| **프로젝트** | Character Bible에 외형, 정체성 규칙, 의상·표정과 승인 레퍼런스를 기록합니다. Location Bible에는 장소 설명과 이미지를, Style Bible에는 선화·채색·음영·배경·조명·모션과 합성 기준을 넣습니다. 레퍼런스의 팔레트와 밝기, 채도 등도 분석할 수 있습니다. |
| **보드** | 샷을 추가·복제하고 카드 드래그로 순서를 정합니다. 길이와 연출 노트를 수정하고 승인된 캐릭터·장소 레퍼런스를 샷의 레이어로 추가합니다. |
| **샷** | 이미지와 오디오를 가져와 캐릭터, 배경, 소품, 효과, 조정 레이어를 구성합니다. 위치·크기·회전·불투명도, 카메라와 보간을 조정하고 노출표에서 프레임 범위별 그림을 지정합니다. 연기 비트, 접촉 가이드, 대사 범위와 입 모양 큐도 편집할 수 있습니다. |
| **편집** | 샷 순서, 전체 길이, 각 샷의 오디오 유무를 확인합니다. 샷에 선택된 테이크를 재생 뷰어에서 엽니다. |
| **검토** | 샷별 테이크를 재생하거나 두 테이크를 비교하고, 출력에 사용할 테이크를 하나 선택합니다. 렌더 계획이 저장된 테이크는 재시도하거나 변형·구간 재생성을 요청할 수 있습니다. |
| **학습** | 이미지와 동일한 이름의 `.txt` 캡션을 검사하고 FLUX.2 Klein Base 4B 기반의 LoRA 파일럿을 실행합니다. 파일럿에는 캡션이 짝지어진 이미지 12장 이상과 로컬 MFLUX 환경이 필요합니다. |
| **출력** | 샷과 테이크 준비 상태를 검사하고, 선택한 테이크를 보드 순서대로 이어 HEVC QuickTime 동영상으로 내보냅니다. 대사 큐는 시퀀스상의 시간에 맞춰 SRT 파일로 내보낼 수 있습니다. |

입력 이미지 위에 전경·배경 점을 찍거나 추가·지우기 브러시로 마스크를 수정할 수 있습니다. SAM 2.1 MLX를 설정하면 점으로 캐릭터를 분리할 수 있고, Depth Anything V2를 설정하면 깊이맵을 만들어 뷰어에 겹쳐 볼 수 있습니다. 한 캐릭터 레이어에 두 인물이 들어 있다면 주 캐릭터와 **함께 있는 캐릭터**를 별도로 Character Bible에 연결할 수 있습니다.

## 이미지와 영상 생성

1. **샷**에서 재사용할 레이어와 레퍼런스를 준비합니다. Qwen Image Edit 2511을 설정하면 샷에 사용할 이미지를 편집할 수 있고, 작화 이미지의 직접 참조는 **Drawing Look**에서 선택합니다.
2. **모션**에서 카메라, 인물의 동작과 속도를 설명합니다. 영상 생성 버튼은 표시 중인 원본 이미지, 모션 지시, 영상 생성이 가능한 렌더러가 준비되면 사용할 수 있습니다.
3. 프리뷰를 만들어 움직임을 확인하고, 최종본을 별도 테이크로 생성합니다. **검토**의 진단은 거의 정지한 프레임, 밝기 급변, 구도·피사체 변화 등을 표시합니다. 얼굴 검사에는 승인된 정면·측면·3/4 캐릭터 레퍼런스를 함께 사용할 수 있습니다. 진단 결과는 테이크를 검토할 때 참고할 수 있습니다.
4. 각 샷에서 **테이크 선택**을 누르고 **출력**으로 이동합니다. 영상 출력에는 샷마다 재생 가능한 테이크가 하나씩 필요합니다.

레이어 보호 정책은 렌더 계획에 기록됩니다. 선택한 백엔드가 요구한 보호 정책이나 제약을 지원하지 않으면 요청을 거부합니다.

| 보호 정책 | 렌더 계획의 지시 |
| --- | --- |
| `HARD_PIXEL` | 원본 픽셀 유지 |
| `LAYER` | 승인된 레이어와 경계 재사용 |
| `STRUCTURE` | 형태, 포즈 및 공간 구조 보존 |
| `IDENTITY` | 캐릭터의 얼굴, 의상 및 고유 특징 보존 |
| `STYLE` | 선화, 채색, 음영 등 작화 특성 보존 |
| `FREE` | 백엔드가 자유롭게 변경 |

## 로컬 백엔드 설정

모델과 런타임은 별도로 준비합니다. **RSS Studio Pro → 설정**에서 각 백엔드의 상태와 누락 항목을 확인할 수 있습니다. 아래 표의 기본 설치 경로는 별도 표기가 없으면 `~/Library/Application Support/RSS Studio/Backends/` 기준입니다.

| 백엔드 | 역할과 설치 경로 |
| --- | --- |
| **SAM 2.1 MLX** | 전경·배경 힌트를 사용한 마스크 생성. `./Backends/SAM21MLX/setup.sh`로 `SAM21MLX/`에 환경과 Small checkpoint를 준비합니다. |
| **Depth Anything V2 Core ML** | 이미지 깊이맵 생성. `DepthAnythingV2/DepthAnythingV2SmallF16.mlpackage`를 둡니다. 다른 모델 위치는 `RSS_DEPTH_ANYTHING_MODEL`로 설정합니다. |
| **Qwen Image Edit 2511 MLX** | Draft·Balanced 이미지 편집에는 4-bit 모델을, Final에는 8-bit 모델을 사용합니다. 기본적으로 `~/.local/bin/mlxgen`과 Hugging Face 캐시를 읽고, 개발 저장소의 `.venv/bin/mlxgen`도 인식합니다. |
| **LTX 2.5 MLX** | 첫 프레임을 입력으로 받는 영상 생성. `LTX25MLX/.venv/bin/ltx-2-mlx`와 `LTX25MLX/model/`을 준비합니다. `ffmpeg` 실행 파일과 Gemma 캐시가 필요합니다. |
| **Real-ESRGAN MLX** | LTX Final의 프레임마다 선화와 디테일을 복원합니다. 앱 설정 또는 `./Backends/RealESRGANMLX/setup.sh`로 `RealESRGANMLX/`에 설치합니다. 준비되지 않았으면 Lanczos로 프로젝트 해상도에 맞추고 사용한 경로를 테이크 메모에 남깁니다. |
| **RSS Anime Core** | MFLUX와 FLUX.2 Klein Base 4B로 작화 LoRA를 학습합니다. 실행 파일과 모델 캐시는 각각 `RSS_ANIME_TRAINER`, `RSS_ANIME_MODEL_CACHE`로 지정할 수 있습니다. |

**Qwen 모델 다운로드**

```sh
mlxgen download --model AbstractFramework/qwen-image-edit-2511-4bit
mlxgen download --model AbstractFramework/qwen-image-edit-2511-8bit
```

8-bit 가중치가 없으면 Final 이미지 편집이 비활성화됩니다. `RSS_QWEN_EDIT_EXECUTABLE`과 `HF_HOME`으로 실행 파일 및 캐시를 바꿀 수 있습니다.

**LTX 환경 변수**

```sh
export RSS_LTX_EXECUTABLE=/path/to/ltx-2-mlx
export RSS_LTX_MODEL=/path/to/ltx-2.5-q4
export RSS_FFMPEG=/opt/homebrew/bin/ffmpeg
export RSS_LTX_GEMMA_CACHE=/path/to/models--mlx-community--gemma-3-12b-it-4bit
swift run RSSStudio
```

LTX 모델 폴더에는 `transformer-distilled.safetensors`와 `spatial_upscaler_x2_v1_1.safetensors`가 필요합니다. 개발 저장소의 `work/ltx-venv`와 `work/models/ltx-2.5-q4` 경로도 지원합니다. SAM 경로를 직접 설정할 때는 `RSS_SAM21_PYTHON`, `RSS_SAM21_WORKER`, `RSS_SAM21_SOURCE`, `RSS_SAM21_WEIGHTS`를 사용합니다. 셸에서 설정한 값으로 실행하려면 같은 터미널에서 앱 실행 파일을 직접 실행합니다.

## 저장 형식과 코드 구조

```text
프로젝트.rssproject/
├── project.json    샷, 레이어, 키프레임, 노출표, 레퍼런스, 테이크 메타데이터
├── Assets/         이미지, 마스크, 깊이맵, 오디오 등 사용 자산
└── Takes/          렌더링한 테이크 파일
```

저장할 때 패키지에 있는 상대 경로를 기록하고, 열 때 스키마 버전과 필요한 자산의 존재를 확인합니다. 저장 당시 진행 중이던 테이크는 다음에 열면 재시도할 수 있도록 실패 상태로 표시됩니다.

| 디렉터리 | 내용 |
| --- | --- |
| [`Sources/RSSStudio/`](Sources/RSSStudio/) | SwiftUI 문서 앱, 작업 공간, 뷰어, 백엔드 상태 UI |
| [`Sources/RSSCore/`](Sources/RSSCore/) | 프로젝트 모델과 패키지 저장, 렌더 계획, 백엔드 어댑터, 영상 품질 검사 및 출력 |
| [`Backends/`](Backends/) | SAM 2.1과 Real-ESRGAN 보조 스크립트 |
| [`Tests/RSSCoreTests/`](Tests/RSSCoreTests/) | 로컬 편집·저장·렌더·출력 회귀 테스트와 선택 실행하는 모델 통합 테스트 |
| [`docs/`](docs/) | 사용설명서, 작화 학습 실험, 설계와 점검 기록 |

`RenderPlanCompiler`가 샷을 레이어별 지시, 키프레임, 노출표와 레퍼런스의 스냅샷으로 만듭니다. `ShotEngine`과 `RenderRouter`가 백엔드의 지원 기능을 확인해 전달합니다. `MetalCompositorRenderer`는 Core Image와 Metal을 이용해 원본 이미지와 키프레임을 합성해 HEVC `.mov`를 쓰는 모델 없는 렌더 경로입니다. LTX는 텍스트와 첫 프레임으로 새 동작을 생성합니다. [외부 렌더러](Sources/RSSCore/ExternalProcessRenderer.swift)는 JSON manifest로 등록하며, `.rssproject` 요청 패키지와 JSON 렌더 계획을 받아 별도 프로세스에서 실행됩니다.

## 테스트

Swift Testing 모듈이 있는 도구 체인에서 기본 테스트를 실행합니다. 모델 다운로드 없이 데이터·패키지 검증, 키프레임과 렌더 계획, 합성 및 영상 출력을 확인할 수 있습니다.

```sh
swift test
```

일부 Command Line Tools 설치에서는 Swift Testing의 탐색 경로를 지정해야 합니다. `no such module 'Testing'`이 표시되고 아래 경로에 `Testing.framework`가 있다면 다음 명령을 사용합니다.

```sh
clt_developer="/Library/Developer/CommandLineTools/Library/Developer"
swift test -Xswiftc -F -Xswiftc "$clt_developer/Frameworks" \
  -Xlinker -rpath -Xlinker "$clt_developer/Frameworks" \
  -Xlinker -rpath -Xlinker "$clt_developer/usr/lib"
```

로컬 가중치와 실행 환경을 준비한 경우에만 다음과 같은 모델 통합 테스트를 따로 켤 수 있습니다. 실제 생성은 시간이 오래 걸리고 개발 폴더 `work/`에 결과가 생길 수 있습니다.

```sh
RSS_LIVE_HITORI=1 swift test --filter HitoriLiveGenerationTests
RSS_ONE_NOTE=1 swift test --filter OneNoteProductionTests
RSS_LIVE_FINISH=1 swift test --filter realESRGANMLXVideoFinishing
```

## 현재 범위

- 생성된 인물의 얼굴, 손, 선화와 두 인물 사이의 정체성은 프레임과 샷에 따라 달라질 수 있습니다. Real-ESRGAN의 프레임별 복원은 선화와 디테일을 보강하며, 시간에 따른 변형이나 잘못된 동작은 검토 과정에서 확인해야 합니다.
- `HARD_PIXEL`, 복잡한 레이어 애니메이션과 접촉 제약은 렌더러의 지원 범위에 따라 제한됩니다. 프로젝트 해상도가 1080p여도 생성에 사용된 내부 해상도와 이미지 정보량이 최종 결과에 영향을 줍니다.
- Anime Core는 실험용 로컬 LoRA 경로입니다. 적은 데이터의 결과 편차를 고려해 검증 이미지를 보고 체크포인트를 선택합니다.
- 모델, Python 가상 환경, 작업 프로젝트, 생성 미디어와 제3자 레퍼런스는 저장소 밖에서 관리합니다. 레퍼런스와 학습 데이터는 사용 권리를 확인한 자료로 준비하세요.

## 더 읽기

- [RSS Studio Pro 사용설명서](docs/RSS-Studio-Pro-사용설명서.md)
- [실전 사용설명서](docs/RSS-Studio-실전-사용설명서.md)
- [RSS Anime Core 기술 조사](docs/RSS-Anime-Core-기술조사.md)
- [RSS Anime Core 첫 학습 계획](docs/RSS-Anime-Core-첫학습계획.md)

이 저장소는 개발 중이며 라이선스가 지정되어 있지 않습니다.
