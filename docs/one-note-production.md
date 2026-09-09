# 한 음만 — 30-second RSS Studio production

Original fan scene using Hitori, Nijika, Ryo and Kita. Five six-second shots, 24fps, 1080p delivery. Korean caption dialogue and original synthesized instrument cues; no copied episode dialogue/music or imitated actor voices.

## Script / shots

1. 00–06: Rehearsal room, Nijika and Hitori two-shot. Nijika lifts a drumstick reassuringly; Hitori grips her guitar. 니지카: “봇치, 오늘은 한 음만 편하게 쳐 봐!”
2. 06–12: Hitori close-up with guitar. Her pick hand hesitates; she blinks nervously and stiffens. 히토리(속마음): “한 음… 그 한 음으로 제 인생이 평가되는 건가요…”
3. 12–18: Ryo deadpan medium shot, bass on lap. She casually raises one finger. 료: “실수하면 재즈라고 하면 돼.”
4. 18–24: Kita smiles brightly and leans forward with clasped hands; Hitori is visible beside her. 키타: “괜찮아! 내가 제일 먼저 박수 칠게!” / 히토리: “아직 안 쳤는데…!”
5. 24–30: Hitori plays one note; Nijika reacts warmly beside her. A little relief, then an awkward smile. 니지카: “좋아! 이제 두 음!” / 히토리(속마음): “난이도가 두 배…!”

## Visual rules

Production decision: SH050 reuses the repaired SH010 starting frame for a return to the opening setup, with a new six-second motion generation. SH010 initial generation missed Hitori eye color and clips; SH010 and SH040 receive explicit attribute corrections before video.

Official TV character art references, consistent costumes. Small rehearsal room with warm tan acoustic walls, dark red lower panels, black amplifiers and a drum kit. Stable eye-level composition. Flat cel shadows, restrained highlights, simple original character face construction. No model-generated text; typography in finishing only.

## Plan

- [x] Script and official character references
- [ ] Generate and inspect five starting frames
- [x] Save interim 30-second still storyboard with captions and original sound; not animated Takes
- [ ] Generate five six-second LTX Takes
- [ ] Assemble with RSSCore SequenceExporter and save portable project
- [ ] Add Korean captions and original sound cues
- [ ] Verify duration, frame count, visual continuity and deliver

References: https://bocchi.rocks/tv/character/ (hitori, nijika, ryo, ikuyo); image assets saved under work/one-note-30s/references. Model runs are local, sequential, opt-in tests. Native UI service is unreliable; this production exercises the same core processing/export/archive code directly.

Additional visual comparison references from https://bocchi.rocks/tv/story/?id=04, saved as episode04-1.jpg through episode04-4.jpg. These are original episode stills for inspecting line/face/shadow treatment, not generated production shots. Initial multi-character generations mix Hitori eyes and omit her clips; corrective image edits are running with an explicit Hitori reference. Do not call these approved animation frames yet.
