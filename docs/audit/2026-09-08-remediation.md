# Audit remediation — 2026-09-08

This is the implementation follow-up to the midpoint audit, not a claim that the MVP is production complete.

## Implemented

- Directed motion no longer falls back to a manifest/static backend automatically; an incompatible explicit backend reports an error.
- LTX conditions on the composed first frame, including masks, opacity and the initial camera/layer transforms. Unsupported exact pixel locks and animated control tracks are rejected explicitly.
- CLI jobs share one execution gate, use a file-backed bounded log tail, propagate cancellation, and have a timeout. Core ML shares the gate and checks cancellation after native prediction. Native prediction itself is not interruptible mid-call.
- Inspector jobs share the editor task handle. Editing is disabled during an active job; asynchronous layer writes look up IDs again. Shot bindings resolve IDs instead of retaining array positions.
- New Shot duration follows project fps. Audio trim/move/delete and layer rejection preserve relationships. Validation rejects invalid dimensions, rates, duplicate IDs and invalid frame data.
- Take deletion only removes project metadata. Movie files are embedded in saved project packages and restored on open. Missing old media and interrupted jobs are marked failed. Immutable mask edits preserve historical assets.
- Preview translations now use canvas pixels, rotations match the compositor, masks use luminance, and brush/point coordinates invert the displayed transform.
- Qwen explicitly requests an exact canvas and validates decoded output dimensions. New scene compositions do not inherit a character mask. Masked requests that cannot preserve geometry are rejected.
- Image recipes capture request-time settings, source, style reference, full composed prompt and dimensions. Those reference assets are retained in the package.
- LTX uses aligned dimensions, handles square canvases and removes the unconditional 10% inset. User audio is muxed back into generated Takes.
- Range regeneration supplies both start and end images and no longer applies the original layer stack twice. Patching conforms sources to the original movie canvas/fps.
- Sequence export conforms to project canvas/fps/Shot duration and rejects stale shorter Takes. Empty audio tracks are removed before encoding.
- Playback views are recreated when their URL changes; comparison follows the master playhead. Nonfinite player times are ignored. Selecting a promoted Take no longer immediately clears the selection.
- Removed the unverified “Saved automatically” label and fabricated remaining-time countdown. Whole-frame similarity is labeled as visual-review guidance; Style Lab explicitly states it is reference analysis, not model training.

## Verification

68 tests passed, including new regressions for portable Take media, cancellation, 2 MiB process logs, invalid canvas, directed-motion routing, high-fps Shot duration, audio relationships and unsupported pixel locks. Existing Metal video/audio, sequence export, mask, Qwen adapter, LTX adapter and local Core ML depth tests pass. Adapter tests use stub CLIs; they do not establish generated animation quality.

## Remaining verification / limitations

- Real Qwen/LTX inference completed for the six-second Hitori guitar test (see hitori-live-generation.md). Hand/guitar deformation and camera drift remain visible. UI end-to-end and partial-retake boundary quality remain unverified; endpoint conditioning is not a guarantee of seamless motion.
- A full training pipeline, calibrated character-identity metrics, native exact lock-preserving generation and structural/contact/viseme animation backends are not implemented. Unsupported controls are rejected rather than claimed as applied.
- Final LTX output remains a higher-resolution generation plus finishing upscale, not native 1080p inference.
- Partial Take replay still needs a dedicated persisted patch recipe including endpoint images; the saved full-shot plan alone does not exactly reproduce a patch.
- Backend discovery still supports this machine's development checkout. A distributable backend installer and dependency-version validation remain packaging work.
- Stage progress remains coarse; it is not per-diffusion-step telemetry. Native save success/failure is handled by the document system rather than a custom saved-state badge.
