# RSS Anime Core 기술 조사

## 결론

RSS Studio Pro의 첫 자체 튜닝 모델은 **FLUX.2 Klein Base 4B를 MFLUX에서 LoRA 학습한 `RSS Anime Core v0.1`**로 만드는 것이 가장 현실적이다. 이 모델은 키프레임의 선화, 셀 채색, 얼굴 비율, 배경 미술을 담당한다. 현재 사용 중인 Qwen Image Edit 2511은 복수 레퍼런스와 지시 기반 편집에 계속 사용하고, LTX 2.5는 움직임 생성기로 유지한다.

권장 렌더 경로는 다음과 같다.

```text
레이아웃·캐릭터·장소 레퍼런스
        ↓
RSS Anime Core v0.1
(FLUX.2 Klein 4B + RSS Style LoRA)
        ↓
Qwen Image Edit 2511
(정체성·구도·부분 수정)
        ↓
승인된 시작/종료 키프레임
        ↓
LTX 2.5 MLX
(움직임·오디오)
        ↓
Real-ESRGAN MLX + 합성
```

이 선택은 “가장 강한 단일 모델”을 고른 결과가 아니다. **48GB Apple Silicon에서 실제로 반복 학습할 수 있고, 상업 제품에 넣을 수 있으며, RSS가 필요한 이미지 편집 구조까지 확장 가능한 기반**을 고른 결과다.

## 현재 문제가 프롬프트만으로 해결되지 않는 이유

현재 생성 실패는 영상화 이전 키프레임에서 이미 나타난다. 원본 애니와 비교하면 얼굴 윤곽과 눈매가 둥글게 바뀌고, 옆모습의 코·턱 구조가 무너지며, 제한된 셀 명암 대신 부드러운 광택과 그라데이션이 들어간다. 교실도 평면적인 배경 미술 대신 광원과 재질 표현이 강한 범용 일러스트로 재해석된다.

프롬프트는 모델이 이미 학습한 표현 중 어느 방향으로 갈지를 고른다. 모델 내부에 방송 애니 특유의 선, 명암 단계, 작화 생략법과 옆모습 설계가 충분히 형성되지 않았다면, 문장을 길게 써도 매 샷에서 같은 규칙을 안정적으로 재현하기 어렵다. Qwen Image Edit 2511은 이전 버전보다 캐릭터 일관성과 image drift가 개선됐고 LoRA 활용도 강화됐지만, 공식 설명 자체가 범용 이미지 편집 모델이다.^1

따라서 RSS는 프롬프트를 계속 숨겨서 보강하는 수준을 넘어, 원하는 결과를 모델 가중치에 반복적으로 반영하는 adapter 학습이 필요하다.

## 후보 평가

아래 평가는 공개 문서로 확인 가능한 기능과 RSS의 기준 장비를 함께 고려한 기술 판단이다. 점수는 절대적인 화질 순위가 아니라 RSS 적합도다.

| 후보 | 애니 기본기 | 48GB 로컬 학습 | 편집·레퍼런스 | 제품 라이선스 | RSS 적합도 | 판단 |
| --- | ---: | ---: | ---: | ---: | ---: | --- |
| FLUX.2 Klein Base 4B | 3/5 | 5/5 | 5/5 | 5/5 | **4.5/5** | 1순위 학습 코어 |
| Animagine XL 4.0 | 5/5 | 3/5 | 2/5 | 4/5 | 3.8/5 | 애니 화질 비교 기준 |
| Z-Image 6B | 3/5 | 4/5 | 2/5 | 5/5 | 3.6/5 | 2순위 생성 후보 |
| Qwen Image Edit 2511 | 3/5 | 1/5 | 5/5 | 5/5 | 3.5/5 | 편집·합성 유지 |
| Krea 2 Raw/Turbo | 4/5 | 3/5 | 3/5 | 2/5 | 3.1/5 | 선택형 외부 후보 |
| Anima 2B | 5/5 | 2/5 | 2/5 | 0/5 | 2.5/5 | 상업 코어에서 제외 |
| LTX 2.5 LoRA | 해당 없음 | 2/5 | 4/5 | 3/5 | 후속 단계 | 움직임 학습 전용 |

### FLUX.2 Klein Base 4B

FLUX.2 Klein Base 4B는 Apache 2.0으로 공개된 4B 모델이다.^2 MFLUX는 Apple Silicon에서 이 모델의 LoRA 학습, 다중 LoRA 적용, 이미지 생성과 다중 이미지 편집을 지원한다. 특히 입력 이미지와 결과 이미지 쌍을 이용하는 edit fine-tuning을 지원하는 현재 MFLUX 모델은 FLUX.2 Klein Base 4B/9B다.^3

RSS에 중요한 장점은 세 가지다.

- 20B Qwen보다 작아서 48GB 장비에서 학습 실험을 반복할 수 있다.
- 일반 작화 LoRA와 캐릭터 LoRA를 따로 학습하고 동시에 적용할 수 있다.
- 이후 `레이아웃/분해 레이어 → 완성 애니 프레임`의 쌍으로 편집 adapter를 학습할 수 있다.

기본 모델이 애니 전용은 아니므로 첫 결과가 곧바로 원작 애니처럼 나오지는 않을 수 있다. 대신 RSS가 원하는 데이터를 사용해 방향을 바꿀 수 있고, 로컬 학습 경로가 실제로 존재한다는 점이 가장 크다.

### Animagine XL 4.0

Animagine XL 4.0은 SDXL을 약 840만 장의 애니 이미지로 다시 학습한 3B 애니 특화 모델이다. 모델 카드는 상업적 사용과 수정·배포를 허용하는 OpenRAIL++ 조건을 명시한다.^4 애니 캐릭터와 태그 이해는 후보 중 강한 편이므로 `RSS Anime Core`의 화질 기준선으로 사용할 가치가 있다.

하지만 RSS의 핵심인 다중 레퍼런스 편집과 입력 구조 보존이 기본 기능은 아니다. Apple Silicon에서 SDXL LoRA 학습 자체는 가능하지만, RSS에 넣을 수 있는 안정적인 headless MLX 학습 계약은 MFLUX의 FLUX.2 경로보다 약하다. Draw Things는 macOS LoRA 학습을 제공하지만 최근 CLI checkpoint 저장과 일부 최신 모델의 역전파 오류가 공개 이슈로 남아 있다.^5

따라서 Animagine은 첫 제품 백엔드보다 **같은 프롬프트에 대한 애니 화질 비교 모델**로 사용한다.

### Qwen Image Edit 2511

Qwen Image Edit 2511은 Apache 2.0이고 20B BF16 모델이다. 공식 모델 카드는 캐릭터 일관성, 다인물 일관성, image drift 억제와 LoRA 활용을 주요 개선점으로 제시한다.^1 Hugging Face Diffusers에는 Qwen Image용 DreamBooth LoRA 학습 스크립트도 있다.^6

문제는 이 학습 예제가 CUDA/PyTorch 기반 Qwen Image용이며, RSS가 사용하는 Qwen Image Edit 2511의 네이티브 MLX 학습을 보장하지 않는다는 점이다. 현재 MFLUX 기능표도 Qwen은 추론 가능, 학습 불가로 분류한다.^7 이미 검증된 Qwen MLX 편집기를 버릴 이유는 없지만, 첫 로컬 자체 모델의 학습 기반으로 잡으면 학습 포팅 자체가 별도 연구 프로젝트가 된다.

### Z-Image

Z-Image는 Apache 2.0의 6B 모델이며 소비자 하드웨어의 생성·미세조정을 겨냥한다.^8 MFLUX는 Base와 Turbo LoRA 학습을 지원한다. 모델 문서는 Base가 일반 이미지 편집에서 느리고 약할 수 있다고 명시하고, FLUX.2처럼 paired edit training을 제공하지 않는다.^9

텍스트로 새 이미지를 만드는 화질이 FLUX.2보다 좋을 가능성은 별도 A/B 시험으로 확인할 가치가 있다. 하지만 RSS는 레이어와 구도를 보존하며 고쳐야 하므로 첫 코어는 FLUX.2가 더 적합하다.

### Krea 2

Krea 2는 Qwen Image 계열 VAE와 Qwen3-VL text encoder를 사용하는 13B 모델이다. MFLUX는 q8 기반 QLoRA와 gradient checkpointing으로 Raw 모델에 학습하고 Turbo 모델에 adapter를 적용하는 경로를 제공한다.^10

다만 첫 다운로드가 약 33GB이고, 모델 가중치는 Apache 2.0이 아닌 별도 Community License를 사용한다.^10 48GB에서 가능하더라도 메모리 여유와 반복 속도가 FLUX.2 4B보다 불리하다. 첫 실험의 성공을 확인한 뒤 화질 상한 비교용으로 남기는 편이 낫다.

### Anima

Anima는 수백만 장의 애니·일러스트 데이터를 학습한 2B 애니 전용 모델이다. 크기와 애니 기본기는 매력적이지만 공식 모델의 라이선스가 non-commercial이다.^11 RSS Studio Pro의 기본 자체 모델로 배포할 수 없으므로 후보에서 제외한다. 별도 상업 라이선스가 확보되기 전에는 내부 화질 참고용 이상으로 의존하지 않는다.

### LTX 2.5 LoRA

LTX 공식 trainer는 LoRA, full fine-tuning, IC-LoRA와 validation video 생성을 지원한다.^12 Apple Silicon용 `ltx-2-mlx`도 T2V/V2V LoRA 학습을 구현했다.^13

그러나 저장소에 포함된 변경 기록에서 실제 M5 Pro 검증 사례는 **64GB, 192×192, 74개 클립, rank 32, 2,000 step**이다. gradient checkpointing으로 22B dev 모델의 역전파를 64GB에 맞춘 결과이므로 48GB 기준 머신에서 같은 설정을 전제할 수 없다. 무엇보다 현재 문제는 시작 이미지의 작화이므로 영상 LoRA를 먼저 학습해도 잘못된 얼굴과 배경을 고칠 수 없다.

## 최종 권장 구조

### RSS Anime Core v0.1

`FLUX.2 Klein Base 4B + RSS-TV2D-Style LoRA`를 첫 자체 모델로 정의한다.

이 LoRA가 학습할 범위는 다음과 같다.

- 일정한 외곽선과 내부선 굵기
- 2~3단계로 제한된 셀 명암
- 눈, 코, 턱, 귀의 2D 애니 비례
- 정면·3/4·측면에서 유지되는 얼굴 설계
- 단순화된 재질과 하이라이트
- 방송 애니 배경의 면 분할, 투시, 정보량
- 과도한 피부 광택, 렌즈 블러, 3D 렌더 질감 억제

캐릭터 고유 외모와 특정 작품의 색감은 이 모델에 넣지 않는다. 공통 작화와 특정 정체성을 함께 학습하면 캐릭터가 모든 장면에 새어 나오거나 배경이 특정 교실만 반복될 위험이 커진다.

### RSS Character Adapter

캐릭터마다 별도 LoRA를 둔다.

- 정면, 3/4, 양쪽 측면
- 상반신과 전신
- 무표정, 미소, 화남, 슬픔, 당황
- 눈을 감은 얼굴과 입 모양
- 기본 의상 앞·뒤·옆

Style Bible은 Style Adapter를, Character Bible은 Character Adapter를 참조한다. Render Router는 두 adapter를 자동으로 조합하되 Take의 RenderPlan에는 정확한 파일 hash와 강도를 저장한다.

### RSS Cel Finish Adapter

두 번째 이미지 학습은 paired edit 방식으로 진행한다.

```text
입력: 러프 레이아웃, 분리 레이어 합성, depth/pose guide
출력: 승인된 완성 애니 키프레임
지시: 구도와 정체성을 유지하고 RSS TV 2D 작화로 마감
```

FLUX.2 Klein의 edit fine-tuning이 이 구조를 직접 지원한다.^3 생성 모델이 매번 장면 전체를 새로 해석하는 문제를 줄이고, RSS의 Layer와 LockPolicy가 실제 학습 데이터 구조로 연결되는 단계다.

## 데이터 설계

### 첫 검증 데이터

첫 v0.1 실험은 대규모 크롤링보다 **작지만 엄격하게 선별된 데이터**로 시작한다.

| 구분 | 권장 수량 | 목적 |
| --- | ---: | --- |
| 학습 프레임 | 200~400 | 작화 문법 학습 |
| 검증 프레임 | 40~60 | 과적합과 일반화 확인 |
| 고정 생성 프롬프트 | 24 | 매 checkpoint 비교 |
| 고정 edit 입력/출력 쌍 | 24~48 | 구조 보존 확인 |

수량은 성능 보장이 아니라 시작 범위다. 첫 smoke run의 시간과 메모리를 측정한 뒤 늘린다.

학습 프레임은 같은 컷의 연속 프레임을 여러 장 넣지 않는다. 같은 장면의 인접 프레임이 학습과 검증에 나뉘면 사실상 정답을 본 상태가 되어 검증 점수가 의미를 잃는다. **shot 단위로 train/validation을 분리**한다.

권장 장면 구성은 다음과 같다.

- 얼굴 및 상반신 30%
- 전신과 어려운 포즈 20%
- 측면·후면·하이앵글·로우앵글 15%
- 교실·거리·실내 배경 25%
- 소품 상호작용과 다인물 10%

걷는 장면만 많으면 모델은 인물을 세우거나 걷게 만드는 편향을 학습한다. 앉기, 기대기, 손에 물건 들기, 악기 연주, 정적인 대화, 뒷모습을 의도적으로 포함한다.

### Caption 원칙

caption은 화면에 실제로 보이는 내용을 기술하고 스타일 trigger를 일정하게 유지한다.

```text
rss_tv2d, medium shot, teenage girl seated at a classroom desk,
three-quarter profile, holding a paper with both hands,
flat cel shading, two shadow tones, clean background perspective
```

고유 캐릭터 이름이나 작품명은 Anime Base 데이터에서 제거한다. Character Adapter 데이터에서만 고유 trigger를 쓴다. 작화와 인물의 책임을 분리해야 adapter를 다른 프로젝트에서도 재사용할 수 있다.

### 데이터 권리와 배포

내부 기술 시험과 제품에 포함해 배포하는 모델은 구분한다. 제품에 `RSS Anime Core`라는 이름으로 adapter를 포함하려면 학습 자료의 사용·변형 권리를 추적할 수 있어야 한다. 특정 상업 애니 프레임만으로 학습한 checkpoint는 개인 연구 검증에는 사용할 수 있어도 RSS 기본 모델로 공개 배포하는 근거가 되지 않는다.

## 첫 학습 사양

### 0단계: 환경 smoke test

- 기반: `black-forest-labs/FLUX.2-klein-base-4B`
- trainer: MFLUX 0.19.1 고정
- 해상도: 512px
- 이미지: 정확히 12장
- batch: 1
- rank: 8
- epoch: 2회, batch 1 기준 약 24 update
- checkpoint: 12 update 간격
- 목적: 다운로드, forward/backward, 저장, resume, adapter 적용을 검증

공개된 M5 Pro 48GB 학습 속도 자료는 충분하지 않다. 따라서 전체 학습 시간을 추측하지 않고 이 smoke test의 `초/step`, peak MLX memory, checkpoint 크기를 실제 장비에서 측정한다.

### 1단계: Style Pilot

- 해상도: 768px
- 학습 프레임: 200장
- 검증 프레임: 40장
- batch: 1
- rank: 16
- optimizer: AdamW
- learning rate: `1e-4`에서 시작
- 총 업데이트: 약 800~1,200
- checkpoint: 100 update 간격
- seed: 고정
- 학습 중 preview: checkpoint마다 4장

MFLUX 공식 FLUX.2 예제는 batch 1, rank 16, AdamW `1e-4`를 사용하고 checkpoint/preview 주기를 설정한다.^3 위 설정은 그대로 장시간 돌리기 위한 확정값이 아니라 첫 비교를 위한 출발점이다.

### 2단계: Adapter 강도 시험

각 checkpoint를 `0.5 / 0.7 / 0.9 / 1.0` 강도로 같은 24개 프롬프트에 적용한다. 훈련 loss가 가장 낮은 checkpoint를 자동 채택하지 않는다. 과적합되면 loss는 낮아져도 구도 다양성과 얼굴 일반화가 나빠질 수 있다. DreamBooth 연구도 소수 이미지 개인화에서 prior preservation을 사용해 다양한 장면과 포즈를 보존한다.^14

### 3단계: Character Adapter

Anime Core가 검증을 통과한 후 캐릭터 한 명으로 시작한다.

- 30~60장의 서로 다른 시점과 표정
- 같은 장면의 중복 프레임 제거
- Style Adapter를 끈 상태와 켠 상태 모두 평가
- 원본 의상과 다른 포즈·배경을 검증에 사용

캐릭터 학습이 원본 포즈를 복사하거나 배경까지 끌고 오면 데이터가 부족하거나 checkpoint가 과적합된 것이다.

## 검증 기준

### 고정 평가판

모든 후보와 checkpoint는 같은 prompt, seed, 해상도, 입력 레이아웃으로 비교한다.

1. 정면 무표정 상반신
2. 좌·우 측면 얼굴
3. 책상에 앉아 종이를 드는 손
4. 기타를 연주하는 전신
5. 두 인물 대화 장면
6. 교실 원경
7. 야간 거리
8. 어려운 원근과 뒷모습

각 장면은 최소 세 seed를 사용해 한 장의 우연한 성공이 모델 전체 성능으로 오인되지 않게 한다.

### 통과 조건

- 24개 고정 생성 비교 중 18개 이상에서 base보다 작화 평가가 높음
- 양쪽 측면 얼굴에서 눈·코·턱 배치의 치명적 붕괴 없음
- 셀 명암 단계가 의도한 범위에 머묾
- 교실과 거리에서 사진풍 재질과 과도한 depth blur 감소
- 학습에 없던 포즈와 배경을 생성 가능
- adapter를 껐을 때 base 출력이 정확히 복원됨
- 저장 후 재실행과 resume 결과가 재현됨

자동 점수는 보조로 사용한다. 최종 선택은 블라인드 A/B 이미지판에서 사람이 한다. RSS의 목표는 일반 미학 점수가 아니라 실제 애니 제작자가 승인할 프레임이기 때문이다.

## RSS Studio 통합

### 모델 레지스트리

```text
AnimeAdapter
├── id
├── name
├── kind: baseStyle | projectStyle | character | celFinish | motion
├── baseModelID
├── fileURL
├── sha256
├── defaultWeight
├── trainingRunID
├── datasetManifestHash
└── validationReport
```

### 학습 실행 기록

```text
TrainingRun
├── model/version
├── dataset manifest
├── config snapshot
├── current step / total step
├── elapsed / estimated remaining
├── peak memory
├── checkpoints
├── preview grid
├── state: queued | preparing | training | validating | complete | failed | cancelled
└── log URL
```

모든 학습은 앱 왼쪽 아래의 공통 작업 표시줄에 현재 단계, 진행률, 경과 시간, 예상 잔여 시간을 표시한다. 노트북을 재시동하거나 앱이 종료돼도 마지막 checkpoint에서 resume할 수 있어야 한다.

### Render Router

```text
Style Bible → RSS Anime Core + Project Style
Character Bible → Character Adapter
Shot/Layer → Cel Finish Adapter 필요 여부
Motion → LTX adapter
```

adapter 조합과 강도는 기본적으로 자동 결정한다. 전문 사용자는 Style Lab에서 버전과 강도를 비교할 수 있고, 일반 Shot 화면에는 승인된 모델 이름만 표시한다.

## 개발 순서

1. MFLUX 0.19.1을 독립 runtime으로 설치하고 정확한 버전을 고정한다.
2. FLUX.2 Klein Base 4B 모델 설치와 무결성 검사를 추가한다.
3. 12장 smoke dataset을 2 epoch, 약 24 update로 학습한다.
4. checkpoint 저장, resume, LoRA 적용 전후 차이를 자동 검사한다.
5. Style Bible에 dataset과 adapter version을 연결한다.
6. 고정 24장 validation grid와 A/B 승인 화면을 만든다.
7. 200~400장 Style Pilot을 실행한다.
8. 통과한 checkpoint를 `RSS Anime Core v0.1`로 등록한다.
9. Character Adapter를 분리해 학습한다.
10. 키프레임 승인율이 안정된 뒤 LTX Motion LoRA를 시작한다.

## 중단 기준

다음 중 하나가 확인되면 FLUX.2 Klein을 고집하지 않고 Z-Image 또는 Animagine 경로와 다시 비교한다.

- 48GB에서 512px rank-8 smoke training이 안정적으로 완료되지 않음
- 1,200 update 내에서 base 대비 작화 개선이 반복적으로 나타나지 않음
- adapter 적용 시 구도·인물 다양성이 심하게 줄어듦
- paired edit가 입력 구도와 캐릭터 정체성을 충분히 보존하지 못함
- 동일 품질에서 학습 시간이 프로젝트 단위 반복을 막을 정도로 김

이 gate를 두면 “이미 오래 돌렸으니 계속 사용한다”는 매몰 비용을 피하고 실제 결과로 기반 모델을 교체할 수 있다.

## Sources

1. Qwen. “[Qwen-Image-Edit-2511 Model Card](https://huggingface.co/Qwen/Qwen-Image-Edit-2511).” 2025.
2. Black Forest Labs. “[FLUX.2 Klein Base 4B Model Card](https://huggingface.co/black-forest-labs/FLUX.2-klein-base-4B).” 2026.
3. MFLUX. “[FLUX.2 Training and Edit Fine-tuning](https://github.com/mflux-community/mflux/blob/main/src/mflux/models/flux2/README.md).” 2026.
4. Cagliostro Research Lab. “[Animagine XL 4.0 Model Card](https://huggingface.co/cagliostrolab/animagine-xl-4.0).” 2025.
5. Draw Things. “[Community LoRA Documentation](https://github.com/drawthingsai/community-docs/blob/main/Documentation.docc/3.LoRa.md),” “[CLI checkpoint issue](https://github.com/drawthingsai/draw-things-community/issues/88),” and “[FLUX.2/Z-Image backward-kernel issue](https://github.com/drawthingsai/draw-things-community/issues/114).” 2026.
6. Hugging Face Diffusers. “[DreamBooth LoRA for Qwen Image](https://github.com/huggingface/diffusers/blob/main/examples/dreambooth/README_qwen.md).” 2026.
7. MFLUX. “[Model and Training Capability Matrix](https://github.com/mflux-community/mflux).” 2026.
8. Tongyi-MAI. “[Z-Image-Turbo Model Card](https://huggingface.co/Tongyi-MAI/Z-Image-Turbo)” and “[Z-Image Technical Report](https://arxiv.org/abs/2511.22699).” 2025.
9. MFLUX. “[Z-Image MLX Training](https://github.com/mflux-community/mflux/blob/main/src/mflux/models/z_image/README.md).” 2026.
10. MFLUX. “[Krea 2 MLX and QLoRA Training](https://github.com/mflux-community/mflux/blob/main/src/mflux/models/krea2/README.md)” and Krea. “[Krea 2 Official Repository](https://github.com/krea-ai/krea-2).” 2026.
11. CircleStone Labs. “[Anima Model Card](https://huggingface.co/circlestone-labs/Anima).” 2026.
12. Lightricks. “[LTX-2 Trainer](https://github.com/Lightricks/LTX-2/blob/main/packages/ltx-trainer/README.md)” and “[Dataset Preparation](https://github.com/Lightricks/LTX-2/blob/main/packages/ltx-trainer/docs/dataset-preparation.md).” 2026.
13. dgrauet. “[ltx-2-mlx](https://github.com/dgrauet/ltx-2-mlx)” and “[Training changelog](https://github.com/dgrauet/ltx-2-mlx/blob/main/CHANGELOG.md).” 2026.
14. Ruiz et al. “[DreamBooth: Fine Tuning Text-to-Image Diffusion Models for Subject-Driven Generation](https://arxiv.org/abs/2208.12242).” 2022.
