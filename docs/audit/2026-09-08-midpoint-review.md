# RSS Studio 중간 코드 감사

기준 커밋: `6f6617e`. 작성: 2026-09-08. 이번 작업은 진단이며 제품 코드·사용자 프로젝트·모델은 변경하지 않았다.

## 판정

현재는 이미지/영상 생성 도구를 연결한 제작 프로토타입이다. 전문 애니메이션 편집기로 완료됐다고 평가할 수 없다. 데이터 모델과 실제 렌더러 사이에 연결되지 않은 기능이 많으며, 저장 실패와 취소 실패 가능성을 먼저 해결해야 한다. 기능 개수와 기존 테스트 통과 수로 제품 완성도를 과대평가했다.

## 확인 방법과 한계

- Sources의 Core/Studio 파일, SAM worker/setup, 테스트, 설치된 이미지 엔진의 비율 계산 코드, LTX 문서를 검토했다. 외부 모델 전체 구현과 가중치의 정확성을 감사한 것은 아니다.
- 저장된 `/Users/seowon/Downloads/Untitled.rssproject`를 읽기 전용으로 확인했다. 다른 저장본까지 같은 상태라고 일반화하지 않는다.
- 별도 회귀 재현 5개는 모두 실패했다. 정상이어야 하는 동작을 assertion으로 작성해 결함을 확인했다. 소스는 `RegressionProbes.swift`에 보존했으며 기본 테스트 타깃에는 넣지 않았다.
- 기존 59개 검사는 별도로 실행해 모두 통과했다(`baseline-tests.log`). 특히 LTX 계약 테스트의 대역은 실제 영상 대신 `movie` 문자열을 쓴다. 실행 인자/파일 생성 테스트이지 영상 품질·취소·오디오·1080p 규격 검사가 아니다. 실제 Qwen/LTX를 새로 돌려 화풍이나 10초 성능을 비교하지 않았다.
- 코드 경로상 확정된 결함과 사용자 증상의 원인이 확정된 경우를 구분했다. 충돌·메모리 초과를 이번에 사용자 앱에서 유발하지 않았다. 취소/파이프는 별도의 작은 프로세스로 재현했다.

## 실제 저장본에서 확인된 두 증상

1. AI Edit 이미지의 PNG 실제 크기는 **432×1360**, 마스크는 없다. 설치된 mlx-gen 0.36.0의 `DimensionResolver.resolve_image_canvas`에 해당 원본, 1024×576, `source-aspect`를 넣으면 **432×1360**이 재현된다. `exact-resize`에서는 1024×576이다. 즉 화면만 잘린 것이 아니라 세로 출력이 저장돼 있다. 현재 Swift 코드는 입력을 미리 가로 캔버스로 바꾸도록 추가됐지만, 엔진에 명시적 canvas policy를 전달하거나 결과 크기를 검증하지 않는다. 이 저장본이 어느 바이너리에서 생성됐는지는 확인되지 않았다.
2. Take 1–6의 rendererID가 모두 `local.metal-compositor`이다. 이 경로는 텍스트로 캐릭터 연기를 생성하지 않는다. 따라서 이 저장본의 정지 영상을 단지 저품질 프리뷰 탓으로 설명할 수 없다.

## 우선순위별 발견 사항

P1은 저장·출력·작업 제어에 직접 영향을 주는 우선 수정 사항, P2는 기능 정확성과 재현성 문제다.

### P1-01. 영상 생성 불가 시 정적 출력으로 조용히 대체됨

`Sources/RSSCore/Rendering.swift:216` 부근. Router는 videoGeneration을 필수 조건이 아닌 점수로 사용한다. LTX가 없거나 canRender가 false여도 Metal/Manifest가 선택될 수 있다. 원하는 렌더러가 등록돼 있지만 입력을 처리할 수 없는 경우에도 다른 렌더러로 넘어간다.

재현: 영상 지시문이 있고 Manifest만 등록한 요청이 오류 없이 Manifest를 선택한다. 고쳐야 할 동작: 애니메이션 생성 요청에 호환 영상 엔진이 없으면 구체적인 오류를 반환하고 정적 합성은 명시적으로 선택하게 한다.

### P1-02. LTX가 편집된 장면을 소비하지 않음

`Sources/RSSCore/LTXVideoRenderer.swift:82`. 첫 번째 visible source의 원본 Data만 읽는다. 배경/소품 합성, mask, opacity, 레이어 변환, X-Sheet, depth, interaction constraints, dialogue/viseme를 전달하거나 적용하지 않는다. 카메라 트랙은 존재 여부만 프롬프트에 영향을 주고 수치값은 영상에 적용하지 않는다. `HARD_PIXEL`도 픽셀 복원이 아닌 텍스트 보존 요청으로 약화된다.

대책: 공통 합성기로 승인된 첫 프레임을 만들고, 엔진이 지원하는 입력과 지원하지 않는 제약을 구분한다. HARD_PIXEL은 생성 후 보호 레이어를 결정적으로 합성해야 한다.

### P1-03. 취소가 실제 추론 작업으로 전파되지 않음

`LTXVideoRenderer.swift:72`, `QwenImageEdit.swift:72`, `AssetProcessing.swift`, `MetalCompositorRenderer.swift`. 부모 Task에서 `.cancel()`을 호출하지만 실제 실행은 별도 `Task.detached`다. detached task handle을 취소하지 않으므로 LTX 내부 `Task.isCancelled` 검사에 부모의 취소가 전달되지 않는다. Qwen/SAM에는 프로세스 취소 경로도 없다. Metal 인코더 대기 루프도 취소/실패 상태를 확인하지 않는다.

대책: 취소 핸들러와 실행 Task/Process 수명 관리를 연결하고, 프로세스 종료 및 실패 상태를 테스트한다. Swift 취소는 협력적이며 `.cancel()`만으로 작업이 자동 종료되지 않는다. [Swift 공식 문서](https://docs.swift.org/swift-book/LanguageGuide/Concurrency.html)

추가 재현: `ProcessProbes.swift`에서 부모를 취소한 뒤 동일한 detached 패턴의 `Task.isCancelled` 값은 false였다. 실제 LTX 모델 실행을 취소한 실험은 아니며 해당 실행 패턴의 취소 전파 결함을 확인한 것이다.

### P1-04. stderr 파이프가 가득 차면 영구 대기 가능

`QwenImageEdit.swift:94`, `LTXVideoRenderer.swift:177`, `AssetProcessing.swift`, `ExternalProcessRenderer.swift`. stderr를 Pipe로 연결한 뒤 프로세스 종료 전까지 읽지 않는다. 자식이 파이프 용량 이상 로그를 쓰면 쓰기에서 막히고 부모는 종료를 기다린다. timeout도 없다.

대책: 실행 중 계속 drain하거나 작업별 로그 파일에 기록한다. 대량 stderr, 비정상 종료, 취소를 포함한 프로세스 계약 검사 필요.

추가 재현: 2MiB stderr를 쓰는 자식이 drain 전에는 살아 있었고, drain한 뒤 2,097,152 bytes를 읽고 종료 코드 0으로 끝났다(`process-probes.log`). 감사 프로세스는 정상 종료했으며 대기 자식을 남기지 않았다.

### P1-05. 비동기 결과가 오래된 배열 위치에 기록됨

`RSSStudioApp.swift:1264`, `:1431`. SAM/Depth 작업 시작 시 layer index를 잡고 await 이후 그대로 사용한다. 처리 중 레이어 삭제/추가/정렬이 가능하다. 다른 레이어에 결과를 붙이거나 index out of bounds가 날 수 있다. Inspector는 Shot 배열 index 기반 Binding을 받으므로 Shot 삭제/전환과 장기 작업도 별도 검증이 필요하다.

대책: 작업에 projectID/shotID/layerID를 고정하고 완료 시 현재 상태에서 ID로 재탐색한다. 없어졌으면 결과를 orphan job로 보관하거나 폐기한다.

### P1-06. 여러 모델 작업을 동시에 시작할 수 있음

`RSSStudioApp.swift`의 isRendering/isAIEditing/isSegmenting/isRetaking은 각각 분리된 view state다. Qwen 실행 중 LTX나 Retake를 시작할 수 있고 작업공간을 떠나면 해당 view state의 수명도 달라진다. 단일 `activeTask`는 서로 덮어쓴다. 48GB 머신에서 여러 대형 모델이 동시 적재될 위험이 있다.

대책: 문서/앱 수준의 실제 작업 목록과 GPU 작업 동시 실행 제한을 둔다. UI boolean만으로 자원 관리를 대신하지 않는다.

### P1-07. 30/60fps 프로젝트에서 새 Shot 추가가 저장을 막음 — 재현

`RSSStudioApp.swift:315`는 `Shot(name:)`로 항상 48프레임을 만든다. 60fps에서는 0.8초, 30fps에서는 1.6초가 돼 저장 validator의 2초 하한에 걸린다. 재현 검사에서 `.invalidShotDuration(...0.8)` 확인.

대책: 새 Shot 길이를 프로젝트 fps × 선택된 기본 초로 생성한다.

### P1-08. 정상 UI 편집 후 참조가 깨져 저장 실패 — 재현

- `Models.swift:736`: resize로 오디오를 제거하지만 살아남은 대사의 audioClipID를 지우지 않는다. `.invalidDialogueCue` 재현.
- `RSSStudioApp.swift:1549`: Reject는 `removeLayer` 대신 배열만 삭제한다. 트랙/노출/접촉 참조가 남아 `.missingLayerReference` 재현.
- `RSSStudioApp.swift:1876`: Audio 시작 위치를 늘릴 때 길이를 함께 줄이지 않는다. 범위 밖 클립이 될 수 있다. Audio Delete도 대사의 링크를 정리하지 않는다.

대책: 관계를 정리하는 공통 모델 mutation을 UI 모든 경로에서 사용한다. 저장 단계의 검사 자체를 없애는 것은 해결책이 아니다.

### P1-09. Take 삭제가 프로젝트 밖 파일까지 직접 삭제함

`RSSStudioApp.swift:1467`: 저장된 outputRelativePath를 그대로 removeItem에 전달한다. 프로젝트의 소유 렌더 폴더인지 확인하지 않는다. 프로젝트 복사본들이 같은 절대경로 Take를 공유하므로 한 복사본에서 삭제하면 다른 복사본도 깨진다. Undo로 항목을 되돌려도 파일은 돌아오지 않는다.

대책: 우선 문서에서 참조만 제거하고 파일 정리는 소유권/참조 확인 후 별도로 수행한다. 외부 경로는 삭제하지 않는다.

### P1-10. 프로젝트 파일만으로 Take를 보존/이동할 수 없음

`ProjectStore.swift:43`, `:63`은 이미지/오디오 원본을 패키징하지만 Take 동영상은 패키징하지 않는다. outputRelativePath에는 실제로 Application Support 절대경로가 들어간다. 다른 Mac 이동, 렌더 폴더 정리, 복사본 삭제에 취약하다.

대책: 패키지 내부 Takes 또는 명확한 외부 미디어 연결/모으기 기능 중 하나를 구현한다. 대용량 영상은 전부 Data로 읽기보다 파일 단위로 관리한다.

### P2-01. 프리뷰와 최종 합성의 좌표/마스크 의미가 다름

`RSSStudioApp.swift:2384`는 x/y를 화면 point로 적용하지만 Metal은 캔버스 pixel로 적용한다. 창 크기에 따라 같은 100 이동의 결과가 달라진다. SwiftUI/CI의 rotation 좌표계도 통일이 필요하다. mask point/brush 좌표는 layer/camera transform의 역변환을 하지 않는다.

`LayerPreviewImage`는 grayscale mask를 SwiftUI alpha mask로 그대로 사용한다. SAM 마스크는 불투명 grayscale이므로 luminance-to-alpha 변환 없이는 검은 부분도 alpha가 남는다. Metal은 CIBlendWithMask로 luminance를 적용한다. 두 화면의 마스킹이 다를 수 있다.

대책: 공통 렌더 좌표계·프레임 합성 결과를 Viewer와 export가 공유한다. 마스크 표시와 클릭 좌표에도 같은 변환을 사용한다.

### P2-02. Qwen 새 구도와 기존 마스크가 충돌

`RSSStudioApp.swift:1316`, `:1331`, `QwenImageEdit.swift:81`. source는 Shot 캔버스로 재배치하지만 mask는 변환 없이 전달한다. 생성 결과에도 원래 mask를 다시 붙인다. 인물 위치/크기나 화면 비율이 바뀌면 마스크가 어긋난다. 저장된 아랴 사례는 mask=nil이라 이 결함의 실제 발생 사례로 보지는 않는다.

대책: 장면 구성 생성과 국소 inpaint를 분리하고 source/mask를 같은 변환으로 처리한다. 새 완성 장면에 예전 인물 mask를 자동 상속하지 않는다. 출력 이미지 decode/크기 검사도 추가한다.

### P2-03. 프리뷰/Final 해상도가 프로젝트 비율과 불일치

`LTXVideoRenderer.swift:90`는 가로/세로만 구분해 square에도 16:9를 사용한다. `writeFittedPNG`는 모든 입력을 추가로 0.9배 축소해 원래 비율이 맞아도 검은 여백을 만든다. 두 단계 엔진은 512×288을 512×256으로 정렬할 수 있고 현재 preview는 이를 다시 보정하지 않는다. Final은 1024×576 요청 후 Lanczos 확대이며 네이티브 1080p 생성 또는 SeedVR2 복원은 아니다.

대책: 모델 정렬 제약을 포함한 공통 resolution 계획, 정확한 결과 비율/프레임 수 검증. 확대 출력과 원생성 해상도를 구분한다.

### P2-04. LTX 출력은 사용자 오디오를 버림

`LTXVideoRenderer.swift:104`의 `-an`은 생성 오디오 제거 목적이지만 이후 사용자 AudioClip을 합치는 단계가 없다. 오디오 mux는 Metal renderer 전용이다.

대책: 렌더러 공통 finishing 단계로 사용자 오디오 믹스를 이동한다. 생성 음악 제거와 사용자 사운드 보존을 별개로 처리한다.

### P2-05. Frozen Take도 자산 수정 후 재현이 달라짐

`RSSStudioApp.swift:2447`에서 brush가 같은 asset key의 Data를 덮어쓴다. 복제 레이어·복제 Shot·과거 RenderPlan도 같은 key를 참조한다. plan은 고정돼도 mask bytes는 달라진다.

대책: 편집 시 새 mask asset/version을 만들고 현재 레이어만 새 참조를 갖게 한다.

### P2-06. Image Edit Recipe가 실제 요청을 기록하지 않음

`RSSStudioApp.swift:1330`: await 이후 변경 가능한 editPrompt/steps/seed/reference를 읽어 저장한다. 실제 전달한 합성 프롬프트, style reference, source snapshot, 캔버스 크기는 recipe에 없다. 같은 seed라도 재현 가능한 recipe가 아니다.

대책: 작업 시작 시 요청 snapshot을 저장한다. 최소한 최종 prompt, 모든 입력 asset, 크기, 모델 revision, 실행 파라미터가 필요하다.

### P2-07. Partial Retake는 양 끝 보존을 구현하지 않음

`RSSStudioApp.swift:1577` 이후는 시작 프레임만 추출해 일반 I2V를 실행한 뒤 잘라 붙인다. 종료 이미지 조건이 없고 이후 continuity 점수만 계산한다. `VideoRangePatcher`도 색/크기/transform을 통일하지 않는다. 특히 최종 영상에 preview 해상도 구간이 섞이면 품질 차이가 날 수 있다. 패치 결과의 renderPlan은 원본 전체 plan이라 패치 생성 조건을 재현하지 못한다.

대책: 시작/종료 프레임 keyframe 조건 또는 native retake를 검토하고 결과규격을 통일한다. 겹침/blend도 검증 후 적용한다.

### P2-08. Deliver 설정이 실제 export를 보장하지 않음

`SequenceExporter.swift:36` 이후는 promoted 영상 실제 duration을 그대로 이어 붙이고 passthrough한다. 현재 Shot 길이/Canvas/fps로 정규화하지 않는다. preview Take 승격도 가능하므로 UI의 1080p 표기가 1080p 결과를 보장하지 않는다. Shot 길이 변경 후 옛 Take를 쓰면 SRT는 새 Shot 길이를 기준으로 해 영상과 어긋난다.

대책: export 사전 검사에서 실제 미디어 규격과 타이밍을 확인하고, final conform 또는 명확한 그대로 출력 모드를 제공한다.

### P2-09. 품질 검사 이름이 측정 능력을 과장

`VideoQualityAnalyzer.swift`는 최대 24개 32×18 밝기 sample 기반이다. subject drift는 피사체 검출이 아니라 배열 중간 절반의 밝기 차이다. 눈 깜빡임을 놓치거나 조명/카메라 이동을 연기로 볼 수 있다. `VisualIdentityAnalyzer.swift`는 전체 이미지 feature print이고 revision/실측 calibration 없이 threshold 12를 사용한다. 캐릭터 동일성을 검증했다고 볼 수 없다.

대책: 현 검사는 보조 신호로 유지한다. 자동 실패 판정/자동 corrective prompt보다 사용자 review 중심으로 사용하고, 측정 이름과 confidence를 정확히 표시한다.

### P2-10. ‘작화 학습’은 아직 구현되지 않음

`StyleAnalyzer.swift`는 64×64 색 분포·채도·밝기·가로 edge 빈도로 설명문을 만든다. 가중치 학습, LoRA, 스타일 embedding 추출은 없다. `BibleEditors.swift` 자동 분류도 가로세로 비율 기준이다. Qwen은 승인 스타일 이미지 하나를 넘기지만 LTX는 profile 텍스트만 읽는다. Character appearance/identityNotes와 Location Bible도 LTX에서 실제 제어로 쓰이지 않는다.

대책: 현 기능은 ‘레퍼런스 정리/색 분석’으로 평가한다. 학습은 별도 데이터셋·평가·adapter 로딩 경로가 생긴 뒤 추가한다.

### P2-11. 진행률·저장 표시가 실제 상태와 분리됨

`RSSStudioApp.swift:618`는 렌더 중이 아니면 무조건 Saved automatically를 표시한다. 실제 문서 저장 성공 여부와 연결돼 있지 않다. LTX/Qwen은 quiet/no-progress로 실행하고 몇 개 고정 fraction만 전달해 추론 중 세부 진행을 알 수 없다. ETA는 고정 예상 초이며 실제 측정 학습이 없다. crashed rendering Take를 재시작 시 복구하는 경로도 없다.

대책: 저장은 문서 상태, 작업은 실제 job 상태로 표시한다. 수치를 모르면 ‘처리 중/예상 미정’으로 표현한다.

### P2-12. 입력 검증 및 배포 경로 미완성

`Models.swift:832`는 canvas/frameRate 양수, ID 중복, keyframe/beat 범위 등을 충분히 검사하지 않는다. canvas width=0인 JSON이 decode를 통과하는 재현을 확인했다. initializer precondition은 synthesized decoding을 방어하지 못한다. `ProjectSettingsView`는 performanceBeats가 있어도 fps 변경을 허용하고 시간 보존 rescale을 하지 않는다.

`LTXVideoRuntime`/Qwen은 컴파일 당시 `#filePath` 기반 개발 폴더와 절대경로 virtualenv에 의존한다. model readiness도 파일/폴더 일부 존재만 확인한다. 앱 복사만으로 배포 가능한 상태가 아니다.

### P2-13. A/B 재생과 Take 선택 상태가 완전히 연결되지 않음

`RSSStudioApp.swift:349`는 두 번째 player의 synchronizesPlayhead를 false로 만든다. 두 영상이 독립 재생하고 공통 scrub에도 두 번째는 따라가지 않는다. `NativeVideoPlayer.updateNSView`는 URL 변경 시 player item을 교체하지 않으며 A/B 뷰에는 result 단일 뷰의 `.id(url)`도 없다. 비교 Take 변경 시 오래된 영상이 남을 수 있다.

Edit 작업공간에서 Shot과 Take를 함께 선택해도 selection의 onChange가 selectedTakeID를 nil로 초기화하는 경로가 있다. Shot 전환과 Take 선택을 하나의 상태 변경 규칙으로 처리해야 한다.

## 무엇을 유지하고 무엇을 바꿀지

유지할 가치가 있는 부분: RSSCore 데이터 모델, 프로젝트 asset 패키지 기초, Metal 합성, renderer protocol, SAM/Depth adapter, Take lineage, native AVFoundation playback/export. 전면 재작성보다 공통 처리 경로를 연결하는 편이 낫다.

1. 모델 실행을 담당하는 공통 job/process 수명 관리부터 정리한다. 중복 프로세스 래퍼에 각각 취소/로그 패치를 넣는 것보다 공유 실행 경로가 적절하다.
2. Viewer와 생성 첫 프레임, final compositor의 좌표/마스크/레이어를 공통화한다.
3. 저장·asset version·출력 ownership을 보장한다.
4. 그 다음 기존 모델의 제어 기능을 연결한다. UI 재디자인은 보류한다.

## 더 나은 후보에 대한 확인

- **현재 LTX MLX를 우선 활용:** upstream에 keyframe, retake, extend가 있으며 2.5 지원 표가 있다. native retake는 Beta로 경계 품질 한계도 명시돼 있다. 우리 방식보다 유리한 후보지만 품질 보장은 아니다. 2.5 IC-LoRA family는 공식 task LoRA를 기다린다는 제한이 있어 depth/pose를 곧바로 연결 가능하다고 약속하면 안 된다. [upstream 기능/지원표](https://github.com/dgrauet/ltx-2-mlx), [성숙도 문서](https://github.com/dgrauet/ltx-2-mlx/blob/main/docs/PIPELINE_MATURITY.md)
- **작화 맞춤은 reference conditioning 또는 LoRA가 실제 방향:** Qwen 공식 2511 자료는 multi-person consistency와 LoRA 활용을 설명한다. 현재 색 통계를 더 복잡하게 만드는 것으로는 학습을 대체할 수 없다. [Qwen 모델 카드](https://huggingface.co/Qwen/Qwen-Image-Edit-2511), [LTX 공식 trainer](https://github.com/Lightricks/LTX-2/blob/main/packages/ltx-trainer/README.md)
- **TeleStyle 계열:** 내용 보존 스타일 전이 목적은 요구에 맞는다. 공식 기본 환경은 PyTorch/CUDA이며 V2 및 SenseNova 변종을 같은 MLX backend로 취급하면 안 된다. 이 Mac의 48GB에서 검증된 교체재라고 이번 감사로 판정하지 않는다. [공식 프로젝트](https://github.com/Tele-AI/TeleStyle)
- **SeedVR2:** 복원 후보이며 연기 생성/인물 동일성/저장 버그를 해결하는 모델이 아니다. 현재 final에 통합되지 않았고 이번에 Mac inference나 품질 비교를 수행하지 않았다. [공식 저장소](https://github.com/ByteDance-Seed/SeedVR)

## 실제 완료 기준

- 동일 장면이 Viewer와 생성 첫 프레임에서 일치한다.
- 영상 엔진이 없으면 정지 영상 성공으로 대체되지 않는다.
- 처리 중 취소/Shot 전환/레이어 삭제가 결과 오기입이나 충돌을 만들지 않는다.
- 저장→종료→다시 열기→복사본 열기에서 원본과 Takes가 유지된다.
- 24/30/60fps Shot 추가·길이 변경·레이어 거절·Audio 삭제 후 저장이 된다.
- 고정배경+작은 동작 한 Shot을 끝까지 생성·재생·수정·1080p 출력한다. 프레임 규격과 작업 의도는 소수의 실영상으로 확인한다.

위 기준이 충족되기 전에는 버튼이나 모델 수를 더 늘리는 것을 완료 진척으로 세지 않는다.
