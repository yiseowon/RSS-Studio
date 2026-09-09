# Hitori classroom guitar live test — 2026-09-08

User-requested real model test, using RSSCore QwenImageEditMLXProcessor and LTXVideoRenderer (not stubs). Existing work/goto-hitori-reference.webp supplied the character drawing.

- Image: Qwen 2511 4-bit, 1024×576, 20 steps, seed 42; 342 seconds.
- Video: LTX 2.5 local installed model, final output path, balanced, seed 42; 195 seconds.
- Output verified with ffprobe: HEVC 1920×1080, 24 fps, 144 frames, exactly 6 seconds. Generated internally below 1080p and scaled by the existing final output pipeline. No audio supplied.
- Contact sheet at one-second intervals: visible hand position changes and eyelid changes; not static. Camera composition moves despite locked-camera instruction. Hand/guitar details vary. Source drawing develops more highlights/shading; does not establish faithful TV episode art reproduction or accurate fingering.
- Portable project with source image and completed Take saved in work/hitori-classroom-guitar-test/Hitori Guitar.rssproject. Test is opt-in via RSS_LIVE_HITORI=1 and RSS_LIVE_VIDEO=1; normal tests do not run models. Existing start.png is reused for video retries.
- UI attempt: native computer-use connection worked until Create Project, then native pipe closed again. This is engine end-to-end verification, not successful UI end-to-end verification.

## First-frame strength comparison

Same source, seed, motion, dimensions and steps; changed first-frame strength from 0.9 to 1.0 in a temporary experiment. Completed in 209 seconds; artifacts under work/hitori-classroom-guitar-anchor. Camera drift remains. First-frame mean absolute RGB error at 1024×576 versus source was 5.261 (baseline) and 5.340 (1.0); this simple pixel metric is not an identity/style metric. No demonstrated improvement, so production default restored to 0.9. The experimental Take plan does not record this temporary backend constant; use this note to interpret its provenance.
