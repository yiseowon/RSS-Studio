# RSS Studio 전체 코드 감사 — 2026-09-09

## 2026-09-09 수정 결과

이 문서 아래의 발견 사항은 수정 전 상태를 보존한 기록이다. 같은 날 진행한 안정화 작업으로 다음 항목을 반영했다.

- **해결:** Layer에 Character/Location Bible 연결을 저장하고 RenderPlan, LTX 프롬프트, BOARD/SHOT UI가 같은 연결을 사용한다.
- **해결:** 작화 이미지는 사용자가 `Drawing Look`에서 직접 선택했을 때만 Qwen에 전달하며 Identity A/B/작화 이미지의 중복 입력을 제거한다.
- **해결:** Motion 생성에는 video-generation capability가 필수다. Metal/manifest renderer로 정지 영상을 잘못 생성하는 경로와 LTX가 depth를 조용히 무시하는 경로를 차단했다.
- **해결:** 문서별 임시 Take 미디어 수명을 관리하고, 렌더 중간 파일과 삭제된 Take의 소유 파일을 정리한다. 누락된 Take를 저장할 때 화면과 다른 패키지를 만들지 않고 명시적으로 실패한다.
- **해결:** Application Support 설치 backend를 우선하고 개발 backend는 준비된 경우에만 예비 경로로 쓴다. 최신 Release binary, 문서 형식 Info.plist, ad-hoc 서명을 포함한 재현 가능한 앱 빌드 스크립트를 추가했다.
- **해결:** Take ID/번호/승격/계보/패치 범위/RenderPlan 관계를 검증하고 DELIVER와 exporter가 같은 준비 조건을 사용한다.
- **해결:** 문서를 닫을 때 실행 작업을 취소하고, 품질 분석 실패를 Take 메모에 기록한다. UI의 잘못된 SF Symbol, nil Picker, 음수 geometry 경고도 제거했다.
- **해결:** SAM repository commit, Python package version, weight checksum을 고정했다. 실제 다인물 생성 검사는 파일 존재만으로 성공하지 않고 사람 검토 체크리스트를 요구한다.
- **검증:** Core 80개 테스트 통과, Release 앱 빌드 및 서명 검증 통과, 새 앱 시작 로그에서 SwiftUI layout/picker/symbol 경고 없음.

아래 세 항목은 결함 은폐 없이 현재 제품 한계로 남겨 둔다. Final은 아직 1024 기반 1080p 출력이므로 UI와 README에 정확히 표시한다. `.rssproject` 저장은 이동 가능한 패키지를 만들기 위해 포함된 Take 동영상을 저장 시 다시 읽으므로 대형 프로젝트의 증분 저장 최적화가 필요하다. SwiftPM 구성에는 실제 메뉴 클릭과 창 리사이즈를 수행하는 Xcode UI test target이 없어서 이번에는 Release 앱 실행 로그와 Core 저장 왕복 검사로 검증했다. `RSSStudioApp.swift` 화면 분리는 기능 안정화 뒤의 유지보수 작업으로 남아 있다.

## 범위와 기준

- 기준 커밋: `b1aee19 Improve art direction and add 8-bit final rendering`
- 추가 확인: 현재 작업 트리에 남아 있는 다인물 이미지 편집 실험 7개 파일
- 검토 범위: `Package.swift`, `Sources/RSSCore`, `Sources/RSSStudio`, `Tests/RSSCoreTests`, `Backends`, README와 기존 감사 문서
- 코드 규모: Swift 소스와 테스트 약 8,467줄. 가장 큰 파일은 `RSSStudioApp.swift` 2,557줄
- 실행 확인:
  - `swift test`: 74개 통과, 실제 모델을 쓰는 4개 검사 건너뜀, 실패 0
  - `swift build -c release`: 통과
  - Core 라인 커버리지: 84.79%
  - UI 자동화 또는 문서 저장 통합 테스트: 없음

이번 결과에서 P1은 다음 개발 전에 고쳐야 하는 제품 핵심 결함, P2는 MVP를 다른 사용자가 지속적으로 쓰기 전에 고쳐야 하는 결함, P3은 유지보수성과 품질 측정의 한계다.

## 결론

현재 코드는 단순 화면 모형이 아니라 프로젝트 편집, 패키지 저장, 이미지 편집, 영상 생성, 합성, Take 관리와 출력이 연결된 **작동하는 개발용 MVP**다. 데이터 모델과 렌더러 추상화도 기본 방향은 맞다.

하지만 아직 전문 제작 도구의 핵심인 “Bible에 적은 인물과 장소가 샷의 어떤 레이어인지 정확히 알고, 해당 정보를 모든 렌더 단계에 끝까지 전달한다”는 연결이 없다. 지금의 작화·다인물 편차는 모델 성능만의 문제가 아니며, 이 연결 부재와 레퍼런스 역할 혼입이 직접 영향을 준다. 저장 미디어 수명 관리와 배포 경로에도 출시를 막는 문제가 있다.

## P1 — 다음 개발 전에 해결

### P1-1. Character/Location Bible이 Shot Layer와 구조적으로 연결되지 않는다

`Layer`는 이름, 종류, 이미지, LockPolicy만 저장하며 `characterID`나 `locationID`가 없다 (`Sources/RSSCore/Models.swift:261`). BOARD의 Add Character/Add Location도 승인 이미지 한 장을 일반 레이어로 복사할 뿐 Bible ID를 기록하지 않는다 (`Sources/RSSStudio/BoardWorkspace.swift:99`). RenderPlan에는 프로젝트의 모든 Character/Location Bible이 통째로 들어가지만 (`Sources/RSSCore/Rendering.swift:40`), 어떤 레이어가 어느 Bible인지 알 방법이 없다.

영향:

- 두 명 이상일 때 얼굴·의상 규칙을 각 레이어에 안정적으로 대응시킬 수 없다.
- Location Bible을 만들어도 영상 렌더러가 현재 샷의 장소를 확정할 수 없다.
- `IDENTITY` 잠금은 실제 참조 연결이 아니라 일반적인 프롬프트 문장에 가까워진다.
- 샷을 다시 열거나 Take를 재생성할 때 사용자가 잠깐 선택했던 UI 상태에 의존한다.

수정 방향: `Layer`에 명시적인 Bible binding을 추가하고, RenderPlan에는 사용 중인 Bible만 레이어별 역할과 함께 컴파일해야 한다. 이미지 편집, 영상 생성, 품질 검사도 같은 binding을 사용해야 한다.

### P1-2. 작화 레퍼런스가 장면 내용까지 끌고 들어오는 구조다

Drawing Look이 Automatic이면 승인된 Style 참조 중 종횡비가 가장 가까운 이미지 한 장을 자동 선택한다 (`Sources/RSSStudio/RSSStudioApp.swift:1277`). 이 이미지는 정체성 참조들과 같은 Qwen `--image` 입력 배열에 들어간다 (`Sources/RSSStudio/RSSStudioApp.swift:1187`). 프롬프트는 역할을 구분하라고 지시하지만 모델 입력 자체에는 강제 분리가 없다.

실제 단체샷 검사에서는 스타일 참조의 기타가 “no guitar” 지시에도 결과에 섞였고, 도쿄역 장소도 제대로 유지되지 않았다. 그런데 검사는 결과 파일 존재만 확인하므로 통과했다 (`Tests/RSSCoreTests/GroupShotLiveTests.swift:33`).

영향:

- 특정 결과는 매우 잘 나오고, 같은 설정의 다른 결과는 구도·소품·인물이 크게 흔들린다.
- 작화를 배우게 하려고 넣은 프레임이 포즈, 소품, 배경의 숨은 지시로 작동한다.
- 레퍼런스를 많이 넣을수록 품질이 무조건 좋아지지 않는다.

수정 방향: Automatic 스타일 참조 삽입을 제거하거나 사용자에게 선택 결과를 보여주고, 캐릭터/의상/작화/장소/포즈를 서로 다른 단계로 처리한다. 장기적으로는 Style Adapter 또는 LoRA 같은 전용 조건 경로가 필요하다.

### P1-3. 영상 생성 화면에서 Metal renderer를 직접 고르면 10초 정지 영상이 다시 만들어질 수 있다

버튼 활성화 조건은 “소스 이미지 + Direction + LTX 설치”만 확인한다 (`Sources/RSSStudio/RSSStudioApp.swift:1304`). Advanced의 Renderer picker에서는 Metal compositor도 선택할 수 있고 (`Sources/RSSStudio/RSSStudioApp.swift:1041`), RenderRouter는 사용자가 고른 renderer를 그대로 우선한다 (`Sources/RSSCore/Rendering.swift:219`). Metal compositor는 키프레임 합성기이므로 키프레임이 없는 정지 레이어에서 영상 생성 Direction을 수행하지 않는다.

영향: UI는 Video renderer가 준비됐다고 표시하고 Create Preview를 활성화하지만, 실제로는 정지 영상이 완성될 수 있다. 사용자가 이전에 겪은 “매우 빨리 끝난 10초 정지 화면”을 재현할 수 있는 경로다.

수정 방향: Create Preview/Final의 renderer 선택을 실제 요청과 함께 검증한다. Motion Direction이 있으면 video generation capability가 없는 수동 renderer를 선택하지 못하게 하거나, 별도의 “Layer Preview” 작업으로 명확히 분리한다.

### P1-4. 프로젝트를 열고 저장할수록 Take 미디어를 반복 복사하고 임시 파일을 남긴다

문서를 열 때 패키지 속 모든 Take를 새 `RSSMedia-UUID` 임시 디렉터리로 꺼내며 정리 소유자가 없다 (`Sources/RSSCore/ProjectStore.swift:38`). 저장할 때는 모든 Take를 `.immediate` FileWrapper로 다시 읽는다 (`Sources/RSSCore/ProjectStore.swift:63`). LTX는 `first-frame.png`, `generated.mp4`, `take.mov`를 렌더 작업 폴더에 모두 남기고 (`Sources/RSSCore/LTXVideoRenderer.swift:87`), Take 삭제는 모델 배열에서 행만 제거한다 (`Sources/RSSStudio/RSSStudioApp.swift:1387`).

영향:

- Take가 쌓이면 저장 한 번마다 큰 동영상 전체를 다시 메모리/디스크로 처리한다.
- 문서를 여러 번 열거나 Take를 삭제·재생성해도 임시 파일과 중간 렌더가 계속 남는다.
- 1TB 기준 머신에서 긴 프로젝트를 반복 작업하면 저장 공간이 조용히 줄어든다.

추가 결함: 저장 중 Take 파일이 사라져 있으면 패키지용 복사본만 failed로 바꾸고 현재 화면의 프로젝트 상태는 completed/promoted로 남긴다 (`Sources/RSSCore/ProjectStore.swift:69`). 저장 직후 화면과 디스크 내용이 달라진다.

수정 방향: 문서 세션별 media cache owner를 두고 종료 시 정리하며, Take 삭제 시 소유 파일도 제거한다. 저장은 변경된 미디어만 스트리밍/증분 처리하고, 저장 전 누락 상태를 사용자 문서 모델에도 반영해야 한다.

### P1-5. 만들어진 앱이 소스 저장소 위치에 묶여 있다

앱은 컴파일 당시 `#filePath`로 개발 저장소 루트를 만든다 (`Sources/RSSStudio/RSSStudioApp.swift:80`). LTX와 Qwen resolver는 이 값이 있으면 Application Support 설치본보다 저장소 내부 `.venv`와 `work/models`를 먼저 또는 항상 선택한다 (`Sources/RSSCore/LTXVideoRenderer.swift:46`, `Sources/RSSCore/QwenImageEdit.swift:194`).

영향:

- 앱 번들을 다른 폴더나 다른 Mac으로 복사하면 모델을 Application Support에 제대로 설치해도 개발 경로를 찾다가 unavailable이 될 수 있다.
- 현재 컴퓨터에서도 저장소를 이동하거나 지우면 생성 기능이 깨진다.
- README가 설명하는 배포 환경 기본 경로와 실제 앱 동작이 다를 수 있다.

수정 방향: Debug 빌드에서만 개발 경로를 허용하고, Release는 환경 변수 → Application Support → 명확한 미설치 상태 순으로 해석해야 한다. 서명 가능한 `.app` 패키징 절차도 저장소에 재현 가능하게 추가해야 한다.

## P2 — MVP 안정화 전에 해결

### P2-1. LTX가 depth 입력을 조용히 무시할 수 있다

Router는 depth가 있으면 guidance 점수만 올리지만 depth capability를 필수로 요구하지 않는다 (`Sources/RSSCore/Rendering.swift:224`). LTX capability는 video generation 하나뿐이며 (`Sources/RSSCore/LTXVideoRenderer.swift:59`), 지원하지 않는 제어 검사에도 depth가 없다 (`Sources/RSSCore/LTXVideoRenderer.swift:131`). 따라서 depth map을 생성해 붙여도 LTX 영상에는 사용되지 않는다.

수정 방향: capability 요구를 부분 점수가 아니라 필수 집합으로 검사하고, LTX가 depth를 지원할 때까지 명시적으로 거부하거나 UI에 “합성 프리뷰 전용”으로 표시한다.

### P2-2. 문서를 닫아도 장시간 작업이 문서와 함께 취소된다는 보장이 없다

EditorView가 `renderTask`를 보유하지만 (`Sources/RSSStudio/RSSStudioApp.swift:93`), 취소는 화면 버튼에만 연결돼 있고 (`Sources/RSSStudio/RSSStudioApp.swift:121`), 문서/화면 종료 시 취소·정리하는 수명 주기가 없다. 이미지 편집과 분석은 별도 `operationTask`를 사용해 취소 경로도 나뉜다.

영향: 생성 중 문서를 닫거나 창을 닫았을 때 외부 프로세스가 계속 실행되거나, 이미 사라진 화면 상태에 완료 결과를 쓰려 할 수 있다.

수정 방향: 문서 단위 JobController 하나로 모든 작업을 소유하고 document close에서 취소와 cleanup을 수행한다.

### P2-3. 프로젝트 검증이 Take의 논리적 무결성을 충분히 검사하지 않는다

Take ID 중복은 각 shot 안에서만 확인한다 (`Sources/RSSCore/Models.swift:878`). 패키지 파일명은 shot 경로 없이 Take UUID만 사용하므로 (`Sources/RSSCore/ProjectStore.swift:78`), 서로 다른 shot의 같은 Take ID가 충돌할 수 있다. 또한 validation은 다음을 확인하지 않는다.

- promoted Take가 completed인지와 실제 출력 파일이 있는지
- Take 번호가 양수·shot 내 고유인지
- `parentTakeID`가 실제 Take를 가리키는지
- `patchedRange`가 shot 범위 안인지
- 저장된 RenderPlan의 projectID/shotID가 현재 문서와 일치하는지

수정 방향: Take ID를 프로젝트 전체에서 고유하게 검증하고, 위 관계 검증을 `RSSProject.validate()`에 추가한다. 패키지 파일 경로에는 shot ID도 포함한다.

### P2-4. Deliver 준비 표시와 실제 출력 조건이 다르다

DELIVER 화면은 promoted 플래그만 있으면 준비됐다고 표시한다 (`Sources/RSSStudio/RSSStudioApp.swift:701`). 실제 exporter는 promoted이면서 completed인 Take와 유효한 경로를 요구한다 (`Sources/RSSCore/SequenceExporter.swift:36`).

영향: 초록색 준비 상태를 보고 Export를 눌렀는데 그제야 실패할 수 있다.

수정 방향: UI와 ProductionChecker, SequenceExporter가 하나의 readiness 함수를 공유해야 한다.

### P2-5. 실제 모델 테스트가 눈에 보이는 품질 실패를 잡지 못한다

현재 실제 생성 검사는 대부분 “파일이 생겼는가”, “크기가 맞는가” 수준이다. 단체샷 테스트는 포즈, 두 인물 분리, 장소, 금지 소품, 작화 유사도를 검사하지 않는다 (`Tests/RSSCoreTests/GroupShotLiveTests.swift:14`). 실제로 눈에 띄게 잘못된 결과도 테스트상 통과했다.

수정 방향: 고정된 소수의 제품 검증 장면에 대해 사람 승인 golden 결과와 체크리스트를 저장하고, 자동 검사는 최소한 인물 수, 얼굴 검출, 금지 객체, 구도, 참조 유사도와 motion 여부를 기록해야 한다. 생성 모델의 확률적 특성상 이 점수는 배포 차단보다는 회귀 추적에 사용한다.

### P2-6. UI, 저장, 메뉴, 창 크기 동작이 자동으로 검증되지 않는다

Package의 test target은 RSSCore만 대상으로 한다 (`Package.swift:11`). 사용자가 실제로 문제를 겪은 Command-S, 저장 패널, 탭 배치, 창 축소, picker 선택, 진행 표시, A/B playback은 테스트 범위 밖이다.

수정 방향: 최소 UI smoke test를 별도 Xcode test target으로 만들고 “새 문서 → 이미지 import → 저장 → 재실행 → Take 경로 복구” 흐름을 먼저 자동화한다. Command-S는 직접 앱 UI에서도 다시 확인해야 한다.

### P2-7. Final은 고해상도 생성이 아니라 1024 기반 확대다

LTX preview는 긴 변 512, final은 긴 변 1024로 생성하고 (`Sources/RSSCore/LTXVideoRenderer.swift:94`), final을 Lanczos로 프로젝트의 1920×1080 캔버스에 확대한다 (`Sources/RSSCore/LTXVideoRenderer.swift:110`). SeedVR2 또는 복원 단계는 연결돼 있지 않다.

영향: 파일 규격은 1080p여도 선화·얼굴·손의 실제 정보량은 1080p가 아니다. “Final”이라는 이름이 기대시키는 품질과 차이가 있다.

수정 방향: Final 파이프라인에 검증된 video restoration/upscale 단계를 추가하고, 그 전까지 UI에 “1024 generation → 1080 output”을 정확히 표시한다.

### P2-8. 두 Identity picker가 같은 참조를 동시에 가질 수 있다

Identity B 목록은 현재 A를 숨기지만 (`Sources/RSSStudio/RSSStudioApp.swift:963`), B를 먼저 고른 뒤 A를 같은 이미지로 바꿀 때 B 값을 지우는 상태 보정이 없다. 그러면 같은 데이터가 두 identity 역할로 입력된다 (`Sources/RSSStudio/RSSStudioApp.swift:1191`).

수정 방향: A 변경 시 B와 충돌하면 B를 nil로 만들고, 요청 생성 시에도 중복 path를 거부한다.

### P2-9. 기존 JSON 문서 호환 경로는 참조 자산 검증을 건너뛴다

regular JSON을 열면 `assets = [:]`로 반환하고 즉시 종료한다 (`Sources/RSSCore/ProjectStore.swift:26`). JSON 안에 AssetReference가 있어도 열기 시점에는 오류가 없고 나중에 저장이나 렌더에서 실패한다.

수정 방향: legacy JSON은 자산 참조가 없을 때만 허용하거나, 누락된 자산을 열기 오류로 즉시 보고한다.

## P3 — 품질과 유지보수 한계

### P3-1. “작화 분석”은 학습이 아니다

StyleAnalyzer는 각 이미지를 64×64로 줄여 색상, 평균 채도/밝기, 가로 방향 edge 밀도를 계산한다 (`Sources/RSSCore/StyleAnalyzer.swift:14`). 이 결과는 palette와 짧은 프롬프트 설명일 뿐 선 모양, 얼굴 도식, 채색 규칙을 학습하지 않는다.

따라서 현재 UI에서 작화 참조를 분석해도 GPT 초기 이미지 생성 느낌을 근본적으로 제거하지 못한다. 이 기능은 “작화 메모 자동 작성” 수준으로 이름과 설명을 낮추는 편이 정확하다.

### P3-2. 품질 검사는 거친 경보 장치다

VideoQualityAnalyzer는 최대 24개 프레임의 32×18 밝기 격자를 비교하고 (`Sources/RSSCore/VideoQualityAnalyzer.swift:63`, `Sources/RSSCore/VideoQualityAnalyzer.swift:143`), identity 검사는 Apple Vision의 전체 이미지 feature print를 최대 5개 프레임에 비교한다 (`Sources/RSSCore/VisualIdentityAnalyzer.swift:35`). 얼굴·손·선화·각 캐릭터를 따로 보지 않는다.

검사 실패를 렌더 코드에서 `try?`로 삼켜 Take를 completed로 만드는 경로도 있다 (`Sources/RSSStudio/RSSStudioApp.swift:511`). 검사 결과는 현재처럼 advisory로만 봐야 하며, “품질 보증”이라는 표현은 피해야 한다.

### P3-3. UI 핵심 파일이 너무 크고 작업 상태가 분산돼 있다

`RSSStudioApp.swift` 하나가 2,557줄이며 문서 UI, 재생, 렌더, Qwen, SAM, Depth, Retake, Deliver 상태를 함께 가진다. 지금까지 탭 위치, 잘림, 버튼 상태, 비동기 결과 귀속 문제가 반복된 이유와 연결된다.

수정 방향: 화면 모양을 다시 크게 바꾸기 전에 DocumentJobController, RenderWorkflow, LayerInspector, TakeReview, Player를 분리하고 공유 상태의 소유자를 명확히 한다. 추상화를 많이 추가할 필요는 없고, 비동기 작업과 파일 수명부터 분리하면 된다.

### P3-4. SAM 설치가 재현 가능하지 않다

SAM 설치 스크립트는 저장소의 최신 HEAD를 shallow clone하고 Python 패키지 버전도 고정하지 않는다 (`Backends/SAM21MLX/setup.sh:18`). 시간이 지나면 같은 명령으로 다른 조합이 설치될 수 있다.

수정 방향: 검증한 commit과 Python dependency 버전을 고정하고 checksum을 검증한다.

## 확인된 강점

- `RSSCore`와 SwiftUI 앱이 분리돼 있고 renderer protocol/router 구조가 이미 있다.
- 프로젝트 schema와 주요 관계 검증, shot 복제 시 ID 재매핑이 구현돼 있다.
- 외부 프로세스 실행이 중앙화돼 취소, timeout, 로그 drain을 처리한다.
- LTX는 지원하지 않는 HARD_PIXEL/LAYER, 다중 keyframe, X-Sheet, constraint, viseme 요청을 대부분 조용히 무시하지 않고 거부한다.
- Take 출력은 `.rssproject` 안에 포함되므로 저장 파일 자체의 이동성 기반은 마련됐다.
- Core 단위·회귀 검사는 빠르고 현재 모두 통과한다.
- README가 현 한계를 비교적 솔직하게 적고 있다.

## 권장 수정 순서

1. `Layer ↔ Bible` binding과 RenderPlan 전달을 먼저 완성한다.
2. Motion/Layer Preview renderer 경로를 분리해 정지 영상 오작동을 막는다.
3. 자동 스타일 참조 혼입을 없애고 역할별 생성 단계를 만든다.
4. 문서별 JobController와 미디어 소유권/정리 정책을 구현한다.
5. Release runtime 경로와 재현 가능한 앱 번들을 만든다.
6. Take validation과 Deliver readiness를 통합한다.
7. 저장·재실행 UI smoke test를 추가한다.
8. 그 뒤에 Final 복원/upscale와 다인물 품질 파이프라인을 붙인다.

이 순서를 거꾸로 해 모델이나 프롬프트부터 계속 교체하면 좋은 seed는 나올 수 있지만 결과 편차, 저장 안정성, 사용자 혼란은 그대로 남는다.

## 현재 작업 트리 주의사항

감사 시작 전부터 다음 미커밋 변경이 있었다.

- 다인물 Identity A/B 입력과 recipe 저장
- ImageEditPromptCompiler의 두 번째 캐릭터 설명
- ProjectStore의 secondary reference 자산 수집
- 관련 Core 테스트
- opt-in 단체샷 실제 모델 테스트 (`GroupShotLiveTests.swift`, 아직 Git 미추적)

이 변경은 빌드와 일반 테스트를 통과하지만, P1-1과 P1-2를 해결하지 못한다. 다음 수정 전에 하나의 실험 커밋으로 격리하거나 되돌릴 범위를 정해야 한다.
