# RSS Studio workstation migration

Source: user-supplied 60-section UI specification, 2026-09-08. Existing audit repairs remain in scope.

## A. Existing architecture

`RSSStudioApp.swift` owns the App, EditorView, five-workspace enum, split views, inspector, generation actions, Take actions, playback and timeline. `RSSProjectDocument.swift` bridges native FileDocument to `ProjectArchive` / `ProjectStore`. `BibleEditors.swift` owns Character, Location and Style authoring. Launch/settings are separate SwiftUI files. Core rendering, asset processing, persistence and exporters already exist and remain authoritative.

## B. Feature migration map

Paths below are relative to Sources/RSSStudio unless prefixed RSSCore. Rows group controls that share the exact state/action surface; every existing control is retained during migration.

| existingFeatureName | existingViewOrSourceFile | existingActionOrMethod | existingStateDependency | newWorkspace | newPanel | newControl | migrationNotes |
|---|---|---|---|---|---|---|---|
| New/Open/Recents | ProjectLaunchView | create/chooseProject/open | newDocument/openDocument | Start | Launch | New/Open/recent rows | Native document API retained |
| Save/Save As/Close/Undo/Redo | RSSProjectDocument | FileDocument/native commands | document | Global | File/Edit menus | Native actions | Never replace save with custom placeholder |
| Project name/canvas/fps | ProjectSettingsView | frameRateBinding | project | Global | Settings sheet | Existing fields | Preserve fps lock and duration conversion |
| Add/select/rename/duration Shot | RSSStudioApp Editor/Board | addShot/resize/selection | shots/selection | BOARD | list/inspector | Add/name/duration | Keep frame-rate-aware creation |
| Duplicate/delete Shot | EditorView | duplicateShot/deleteShot | shots | BOARD | context menu | Duplicate/Delete | Preserve relation remap; no Takes copied |
| Reorder Shot | BoardWorkspace | move | shots | BOARD | storyboard | Reorder | Existing order drives sequence export |
| Character fields/identity/appearance | BibleEditors CharacterBibleEditor | bindings | characters | PROJECT | Bible detail | Fields/rule list | Reuse bindings |
| Character reference import/role/approval/delete | CharacterBibleEditor | importReference | assets/references | PROJECT | Reference browser | thumbnails/role/status | Keep approval semantics |
| Location fields/references | LocationBibleEditor | bindings | locations | PROJECT | Bible detail | Fields/reference browser | Add missing import using shared pattern |
| Style profile/import/analyze | StyleBibleEditor | importAndClassifyReferences/analyzeStyle | style/assets | PROJECT | Style Lab | Add/Analyze | Analysis is not model training |
| Style category notes/references | StyleBibleEditor | dimension/importReference | style.dimensions | PROJECT | disclosures | Notes/reference strip | Eight categories retained |
| Image import/empty layer | LayerInspector | importImage/addLayer | shot.layers/assets | SHOT | Layers sidebar | Add Layer menu | Existing asset registration |
| Layer select/name/type/visibility/reorder | LayerInspector | bindings/move | shot.layers/selectedLayerID | SHOT | sidebar/header | Layer rows | No data-model duplication |
| Layer duplicate/delete | LayerInspector | duplicateLayer/deleteLayer | shot | SHOT | layer menu | Duplicate/Delete | Relationship-safe methods |
| Preservation | LayerInspector | lockPolicy binding | layer.lockPolicy | SHOT | Preserve | Friendly exclusive picker | One policy; no fake multiple locks |
| Position/scale/rotation/opacity/interpolation/keyframes | LayerTransformEditor | loadValues/setKeyframe/deleteKeyframe | tracks/playhead | SHOT | Transform | Numeric fields/diamond | Grouped keyframes retained |
| Mask points/brush | CanvasPreview | gesture/MaskRasterEditor | assets/maskPoints/tool | SHOT | Mask mode | Keep/Remove/Add/Erase | Immutable raster edits |
| Segment/clear points | LayerInspector | segment | source/maskPoints/task | SHOT | Mask | Segment/Clear | SAM command retained |
| Depth generation/overlay/delete | LayerInspector/CanvasPreview | generateDepth/deleteDepth | layer.depth/showsDepth | SHOT | Depth | Generate/Overlay/Delete | Core ML retained |
| AI instruction/quality/reference/seed/generate | LayerInspector | editWithQwen | edit fields/assets | SHOT | AI Image Edit | Generate Variation | Qwen under Advanced |
| Generated approve/reject | LayerInspector | approve/reject | approval/layer | SHOT | candidate review bar | Approve/Reject | Keep prior approved work |
| Save Look/recipe | LayerInspector | saveLookToStyleBible/loadRecipe | style/recipe | SHOT | result menu | Save Look/Load Recipe | Full frozen recipe retained |
| Engine selection/plugins | RendererChoice/LayerInspector | renderer binding | preferredRendererID | SHOT | Generate Advanced | Engine | All registered choices retained |
| Direction/presets/quality/seed | MotionDirectionEditor | apply/bindings | motionPrompt/quality/seed | SHOT | Motion | Direction/Presets | Existing presets |
| Performance beats/quick beats/delete | PerformanceBeatEditor | add/addQuick | beats/playhead | SHOT | Performance | Ordered beats | Timeline shared frame |
| Camera values/keyframes/interpolation/delete | CameraKeyframeEditor | setKeyframe/deleteKeyframe | camera track | SHOT | Camera | Fields/diamond | Separate from layer |
| Contacts/anchors/range/Maintain/delete | InteractionEditor | addConstraint/binding | constraints | SHOT | Contacts | Contact form | Unsupported backend conflict explained |
| Audio import/name/mute/start/duration/gain/delete | AudioClipEditor/LayerInspector | importAudio/removeAudioClip | audioClips | SHOT | Audio | Compact clip rows | Safe timing/unlinking |
| Dialogue/speaker/text/audio | DialogueEditor | addCue | dialogueCues/characters | SHOT | Dialogue | Cue editor | Same cue model |
| Generate/manual/clear visemes | DialogueEditor | generateVisemes/setViseme/clearVisemes | visemes/playhead | SHOT | Lip Sync Advanced | Existing controls | No backend removal |
| Play/stop/frame navigation | EditorView/TimelineView | togglePlayback/moveToKeyframe | playhead | SHOT | transport | Native controls | Shared time |
| Keyframe/dialogue/viseme/beat markers | TimelineView | marker rendering | tracks/cues/beats | SHOT | Timeline | Distinct markers | No invented action tracks |
| Exposure add/delete/hold | TimelineView | addExposure | xSheet | SHOT | X-Sheet | On Ones/Twos/Threes | Replace ambiguous seconds labels |
| Readiness/quality profile/Preview/Final | LayerInspector/EditorView | render | quality/shot/task | SHOT | Generate | Generate Take | Same router and quality modes |
| Task status/cancel | EditorView/LayerInspector | task bindings/cancel | activeTask/renderTask | Global | Activity/status | Phase/progress/cancel | History remains UI state |
| Review/play/compare | TakeRow/NativeVideoPlayer | preview/compare | selectedTakeID/comparisonTakeID | REVIEW | viewer | Single/Compare | Keep synchronized playback |
| Select Take | TakeRow | promoteTake | isPromoted | REVIEW | inspector | Select Take | Export still uses isPromoted |
| Retry/variation/improve | LayerInspector | retake | frozen plan | REVIEW | actions | Retry/Variation/Create Retake | Original remains immutable |
| Partial retake/range | LayerInspector | retakeRange | range/parent plan | REVIEW | Retake | Range | Endpoint conditioning; no seamless guarantee |
| Quality analysis/details | LayerInspector/TakeRow | analyzeTake | reports | REVIEW | inspector | Analyze/details | Heuristics remain advisory |
| Notes/lineage/Finder/delete | TakeRow | notes/open/deleteTake | Take | REVIEW | details/menu | Existing actions | Deletion never deletes shared file |
| Selected sequence | EditWorkspace | selection/order | shots/promoted Takes | EDIT | sequence | Clips/viewer | Reuse actual sequence order |
| Project checks | DeliverWorkspace | checkProject | project | DELIVER | Checks | Check Project | Advisory vs blocking retained |
| Movie/SRT | EditorView/DeliverWorkspace | exportSequence/exportSubtitles | project/task | DELIVER | Output | Export Movie/SRT | Existing exporters |

## C–D. Files/components

Extract shell/navigation/activity/status into `StudioChrome.swift`; keep one workspace enum. Incrementally split workspace/inspector/reference components out of RSSStudioApp and BibleEditors. Modify launch/settings in place. Keep native document adapter and core commands.

## E–F. Data and persistence

Phase 1 adds UI state only. Core audit fixes add optional recipe metadata and embedded Take media compatibly. Do not rename persisted enums. Props are existing layer types, not yet independent Bibles; do not invent a parallel asset model. Keep JSON import. Verify round-trip assets and historical plans after each phase.

## G. Phases

0 inventory/map; 1 shell/start/settings; 2 PROJECT/reference browser; 3 BOARD; 4 SHOT shell; 5 tools; 6 Generate; 7 REVIEW; 8 EDIT; 9 DELIVER; 10 resize/accessibility/menus. Each phase must build before the next. Existing controls stay connected until replaced.

## H. Conservative handling

No trained style model, exact generative locks, unsupported motion/pose conditioning or full Bezier editor is implied. Native model calls may require exclusive execution. Preserve playback/review during model work where state can remain read-only. A full NLE, installer and calibrated identity evaluation are separate from this visual migration. Do not discard user documents to restart the app for verification.

## Implementation checkpoint

- Follow-up on workspace-group chrome mismatch: PROJECT/SHOT/REVIEW alone used NavigationSplitView. Replaced them with HSplitView and explicit column frames to remove conditional native navigation chrome. Build passes and bundle updated. Visual verification still unavailable; previous outer-frame fix alone was insufficient according to user screenshots/feedback.

- Screenshot follow-up: fixed workspace shell expansion/top alignment, full rectangular workspace button hit targets, hidden viewer Picker label, timeline fit/zoom and shared scrubbing. Updated image/video prompts to preserve source line variation instead of imposing uniform lines. 68 tests pass; both installed model CLIs respond to help. This does not verify real generation or resolve the user's unspecified current generation failure. Native UI service still disconnects. Updated app bundle without closing user windows.

- Shell: six workspaces, separate StudioChrome, native Workspace menu, 44pt navigation, Activity and bottom status. Launch and new-project sheet retain native document actions. Recents have context actions.
- PROJECT: three-column asset browser; derived props/media from existing data; shared thumbnail reference browser with filters, preview, roles, approval, deletion and import. Location import fixed. Style categories collapse.
- BOARD: extracted component, Add/Duplicate/Delete, drag reorder, real canvas ratio, duration editing, Character/Location reference insertion through existing layers.
- SHOT: four inspector tabs with Generate; Takes moved into Review-only surface. Model options under Advanced. Contextual mask mode with rollback; native global toolbars removed. Viewer and bottom editor use a vertical split. Timeline/X-Sheet/Curves are connected to actual frame/track data. Curve editing uses existing grouped keyframes and interpolation, not Bezier handles.
- REVIEW: existing Take commands reused, direct Select Take action, shared playback. Further filmstrip/lineage layout and robust task outcomes still need work.
- SHOT sidebar connected: shot picker, Layers/References, visibility, reorder, duplicate/delete, image import and layer insertion. Inspector now edits only the selected layer. Shot changes clear stale layer selections.
- Still pending: complete EDIT viewer layout, DELIVER presentation, deeper keyboard/layout polish, persisted partial-Retake recipe, real-model visual end-to-end checks.
- Continuation verification: build passed and all 68 tests passed after connecting the sidebar. UI interaction remains unverified due to the native computer-use service failure.
- Verification: 68 tests passed after shell/PROJECT changes. Later incremental builds pass. CUA verified new launch screen and creation sheet; its native service crashed while creating the smoke project and could not reconnect after reset. RSS process remained alive. Do not count document UI save or visual layout acceptance as verified.
