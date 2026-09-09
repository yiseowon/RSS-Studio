# 〈한 음만〉 실제 입력 지시문

이미지 지시문은 SHOT → Layers → AI Image Edit, 동작 지시문은 SHOT → Motion → Direction에 넣습니다. 이미지 Balanced=12 steps, 영상 Balanced, 길이 6초입니다.

이번 자동 테스트는 아래 문장을 그대로 썼습니다. 앱에서는 배경 작화 지시가 자동 추가되어 완전히 같은 결과를 보장하지 않습니다. SH010 첫 결과는 눈 색과 핀을 수정 대상으로 판정했습니다.

## SH010 · Seed 80

입력 레퍼런스 순서: "hitori", "nijika"

### 이미지 지시문

```text
Two-shot at seated eye level. Image 1 is Hitori in her pink tracksuit and dark pleated skirt, seated on the left with a black electric guitar across her lap, looking nervous. Image 2 is Nijika, blonde side ponytail, dark vest and red bow, on the right smiling reassuringly and holding one drumstick upright. Both characters visible waist-up, do not swap their faces or costumes. A small Japanese band rehearsal room, warm tan acoustic wall panels above dark red lower wall panels, black guitar amplifiers, a simple drum kit behind the characters, neutral soft indoor light. Match the supplied Bocchi the Rock television anime character drawings exactly: same costume, simple facial proportions, thin controlled outlines, flat local colors, only one hard-edged shadow tone. Minimal highlights. No glossy surfaces, realistic volumetric shading, airbrushed gradients, dramatic lighting, 3D render, text, labels, colored outline halos, borders, panels or empty margins. Full 16:9 single anime frame.
```

### 영상 Direction

```text
The blonde girl gently raises the drumstick once and speaks reassuringly with a small smile. The pink-haired guitarist glances toward her, blinks nervously, and tightens her grip a little. Both remain in place, small restrained 2D gestures. Locked camera.
```

## SH020 · Seed 81

입력 레퍼런스 순서: "hitori"

### 이미지 지시문

```text
Close-up of Hitori, pink tracksuit, long pink hair, blue eyes and blue/yellow cube hair clips. She looks downward nervously, mouth tiny and closed, shoulders slightly raised. Her right hand holding a guitar pick and the top edge of her black guitar are visible at the bottom. No other person. Eye-level frontal close-up. A small Japanese band rehearsal room, warm tan acoustic wall panels above dark red lower wall panels, black guitar amplifiers, a simple drum kit behind the characters, neutral soft indoor light. Match the supplied Bocchi the Rock television anime character drawings exactly: same costume, simple facial proportions, thin controlled outlines, flat local colors, only one hard-edged shadow tone. Minimal highlights. No glossy surfaces, realistic volumetric shading, airbrushed gradients, dramatic lighting, 3D render, text, labels, colored outline halos, borders, panels or empty margins. Full 16:9 single anime frame.
```

### 영상 Direction

```text
The pink-haired girl hesitates before playing, slowly lifts her pick hand a little, then freezes nervously and blinks. Her gaze shifts down toward the guitar. Keep her mouth mostly closed: this is an internal thought. Small 2D acting, fixed composition.
```

## SH030 · Seed 82

입력 레퍼런스 순서: "ryo"

### 이미지 지시문

```text
Medium shot of Ryo Yamada alone, short blue hair, golden eyes, dark cardigan over white shirt and dark skirt. She sits with a white electric bass across her lap, looking deadpan toward the left, one hand loosely raised with the index finger up as if giving casual advice. Keep both hands anatomically simple. A small Japanese band rehearsal room, warm tan acoustic wall panels above dark red lower wall panels, black guitar amplifiers, a simple drum kit behind the characters, neutral soft indoor light. Match the supplied Bocchi the Rock television anime character drawings exactly: same costume, simple facial proportions, thin controlled outlines, flat local colors, only one hard-edged shadow tone. Minimal highlights. No glossy surfaces, realistic volumetric shading, airbrushed gradients, dramatic lighting, 3D render, text, labels, colored outline halos, borders, panels or empty margins. Full 16:9 single anime frame.
```

### 영상 Direction

```text
The blue-haired bassist casually raises her index finger, makes a small deadpan speaking motion, then lowers her hand. She blinks once and keeps an otherwise impassive expression. Bass remains rigid on her lap. Locked camera, small 2D motion.
```

## SH040 · Seed 83

입력 레퍼런스 순서: "kita", "hitori"

### 이미지 지시문

```text
Medium two-shot. Image 1 is Kita, red shoulder-length hair, yellow-green eyes, beige cardigan, red bow; she is on the left with hands clasped near her chest, smiling warmly. Image 2 is Hitori in pink tracksuit on the right holding a black guitar, looking shy and overwhelmed. Both seated, do not fuse them or exchange designs. A small Japanese band rehearsal room, warm tan acoustic wall panels above dark red lower wall panels, black guitar amplifiers, a simple drum kit behind the characters, neutral soft indoor light. Match the supplied Bocchi the Rock television anime character drawings exactly: same costume, simple facial proportions, thin controlled outlines, flat local colors, only one hard-edged shadow tone. Minimal highlights. No glossy surfaces, realistic volumetric shading, airbrushed gradients, dramatic lighting, 3D render, text, labels, colored outline halos, borders, panels or empty margins. Full 16:9 single anime frame.
```

### 영상 Direction

```text
The red-haired girl leans forward slightly with clasped hands and smiles brightly while speaking, then gives a small encouraging clap. The pink-haired guitarist blinks and recoils only a little with an embarrassed expression. Keep both seated and separate. No camera motion.
```

## SH050 · Seed 84

실제 제작에서는 새 이미지를 만들지 않고 수정된 SH010/start.png를 재사용합니다. 아래 이미지 지시문은 최초 계획이며, 실제로 쓸 것은 영상 Direction입니다.

입력 레퍼런스 순서: "hitori", "nijika"

### 이미지 지시문

```text
Medium two-shot: Hitori on the left in pink tracksuit, seated with her black electric guitar, right hand ready to strike a string and left hand on its neck. Nijika on the right in dark vest and red bow watching with a warm smile, one drumstick in hand. Same simple rehearsal room and costumes, no additional characters. A small Japanese band rehearsal room, warm tan acoustic wall panels above dark red lower wall panels, black guitar amplifiers, a simple drum kit behind the characters, neutral soft indoor light. Match the supplied Bocchi the Rock television anime character drawings exactly: same costume, simple facial proportions, thin controlled outlines, flat local colors, only one hard-edged shadow tone. Minimal highlights. No glossy surfaces, realistic volumetric shading, airbrushed gradients, dramatic lighting, 3D render, text, labels, colored outline halos, borders, panels or empty margins. Full 16:9 single anime frame.
```

### 영상 Direction

```text
At the start the pink-haired guitarist strikes the strings once, then relaxes her shoulders and shows a tiny relieved smile. The blonde girl gives a small approving nod and speaks cheerfully. The guitarist then widens her eyes with comic apprehension. Both remain seated in the same places. Stable 2D outlines, locked camera.
```

## 다인물 이미지 수정 지시문

생성된 장면 이미지를 선택한 다음 AI Image Edit에 넣습니다. Identity는 Hitori의 Approved 레퍼런스를 선택합니다. Balanced, Seed는 SH010=180, SH040=183, SH050은 SH010 수정본 재사용. 수정 결과도 검토가 필요합니다.

실제 수정 실행에서는 아래 문장을 지시문 맨 앞에 추가했습니다: `Image 1 is the scene to edit. Image 2 is the authoritative Hitori character drawing: copy her face construction, blue eyes, exact hair clips and thin flat cel drawing into the pink-haired character in image 1, retaining the seated pose. Do not copy the standing pose or plain background from image 2.`

```text
Edit this frame, keeping exactly the same two people, positions, poses, instruments and room. Correct the pink-haired girl Hitori: bright BLUE irises, very long straight light pink hair, and the distinctive small BLUE and YELLOW cube hair clips together at her temple. Do not give her red or brown eyes. Keep her pink tracksuit. The other girl keeps her own eye color and costume. If the other girl is blonde Nijika, she has red eyes, a long side ponytail and one prominent triangular cowlick above her head. Simplify the rendering into flat television anime cels: remove glossy gradients from skin and hair, reduce each shadow to one flat shape, preserve thin simple outlines and simple faces. Do not add text.
```
