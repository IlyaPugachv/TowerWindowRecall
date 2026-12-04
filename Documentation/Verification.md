# Verification — 3 December 2026

The user explicitly authorized builds, execution and testing after the initial source-only implementation. Checks below refer to this checkout and retain the original app bundle identifier `TowerWindowRecall.TowerWindowRecall`.

**Later source changes:** the 4 December presentation refresh (status bar, launch/loading, onboarding, Tower Yard, ambient motion and icon), plus the audio-thread correction made after the original test run, have not been built or executed. Results below describe the earlier tested revision, not verification of the current UI/audio revision.

## Environment

- Xcode 27.2 (27B52), selected per command with `DEVELOPER_DIR`; global developer-directory settings were not changed.
- Existing iPhone 18 Pro simulator, iOS 27.2, UDID `6FB540DB-C3BD-4101-9773-697FABDB1087`.
- Existing project DerivedData reused. No device or runtime created or downloaded.
- Device Hub sound output for this simulator set to zero during testing. The original value was 0.6.
- User-owned iPhone 18 Pro and iPhone 18 Pro Max simulators were already booted; only Pro is used for this run.

## Foundation core

`Tools/verify_core.sh` compiled and ran the production Foundation models, catalog, generator and progress store on macOS, with temporary test archives separate from the installed app.

Result: **48 groups, 8,161 assertions, 2,364 generated patterns, zero failures**.

Coverage includes all 30 campaign answers and supplied control examples; content validation; all generator rules, grids and difficulty bands; practice bounds; campaign collapse/rebuild/replay and stars; duplicate/concurrent result application; Endless rotation, height bands and records; draft revision ordering; 900-attempt and 100-run retention; durable receipts; independent settings and reset; failed writes/retry; corrupt and future-version archives.

This harness does not exercise SwiftUI, UIKit lifecycle, speech, audio playback or physical haptics. Random sampling is not an exhaustive proof of generator behavior; the deterministic fallback after sixteen collisions is source-reviewed, not forced by this harness.

## Build

The initial Debug build reproduced the reported Swift compiler diagnostic failure in `OnboardingView`. Splitting its view expressions and explicitly typing the optional grid tap closure resolved the failure. A subsequent Debug simulator build succeeded.

Three weak-capture concurrency warnings in audio and VoiceOver notification callbacks were corrected. The final Debug app and UI-test target compile successfully. After the last source changes, Release for `generic/platform=iOS` also succeeded with `CODE_SIGNING_ALLOWED=NO`; this is an unsigned device-platform build, not a physical-device run or signed distribution artifact. The remaining build warning is skipped App Intents metadata extraction because the app has no App Intents dependency.

## Native UI execution

Native computer control launched the application and confirmed its first introduction screen, but Device Hub did not expose app buttons to CUA and coordinate actions failed with `noWindowsAvailable`. The user explicitly approved XCUITest as the alternate UI automation tool.

### Completed behavioral coverage

- All five introduction pages and the three interactive examples, including a deliberate Focus error and its explanation.
- All 30 authored campaign levels through real taps: exact answers, all grid sizes, 30 permanent floors, 90 stars and the final skyline.
- Recall toggle; Sequence Undo/Clear, incomplete Check and the full-input cap; original/answer review.
- Partial Recall and ordered Sequence retained after Home/activate and terminate/relaunch; no repeated study on Resume.
- Saved result retained after relaunch without adding another floor.
- Three misses, stability 2 → 1 → 0, map re-entry with one segment, Collapse retained after relaunch, explicit Rebuild restoring three segments.
- All three Guided Practice rules on 4 × 6, exact answers from observed signals, empty setup preview, saved configuration and no gold/distractor accessibility labels while answering.
- Endless failure cycle, Collapse, New Run, Resume and explicit replacement recording a stopped run.
- Separate successful Endless run through seven observed random patterns: first six floors rotate Recall/Sequence/Focus, the seventh increases to five targets, height/streak reach seven, Resume retains the run and explicit replacement preserves its lifetime record and stopped-run history. The focused test passed in 158.477 seconds.
- Largest Dynamic Type preference (Accessibility XXXL): distinct Campaign/Practice navigation, all 24 windows on a 4 × 6 board individually reachable with at least 44 × 44 points, 12-step input, Check gating, Undo/Clear and accessible campaign-map nodes. The final focused test passed in 204.083 seconds, and its four retained screenshots were visually inspected. Headings wrap; the gameplay body scrolls and commands remain pinned.
- Actual VoiceOver on iOS 27.2: three guided signals remain locked until successful speech completion; interrupted speech is repeated successfully; the answer facade exposes coordinates without the original signals. Native audits of Tower Yard and the Recall board passed for hit regions, element descriptions and traits. The final regression rerun passed both VoiceOver tests (119.130 seconds and 14.143 seconds). VoiceOver was restored to off.
- History rule/source/facade/study/timing filters, saved result/review, run history; independent audio/haptic settings across relaunch, About and How to Play.
- Manual pause, background and process termination during Guided Study return to neutral Ready; paused help correctly opens Guided Practice even when the discarded answer was empty.

The initial long journey stopped on a map-node selector; its successor completed the campaign, Practice and Endless activities, then stopped on a native Picker label. These were diagnosed from the actual accessibility tree. The affected history/settings and three lifecycle tests were run separately afterward: **4 tests passed, zero failures**. Additional focused runs resolved transient-signal snapshot races and large-text scrolling in the test harness; actual UI defects uncovered by those runs are listed below. Previously successful campaign activities were not repeated solely to obtain a green aggregate label.

### Fixes made from verification

- Decomposed the onboarding view expression responsible for the compiler diagnostic failure.
- Fixed weak captures in asynchronous notification handlers.
- Corrected background study interruption to Ready without an additional Resume step.
- Added the missing button trait to campaign map nodes.
- Added opaque cream backing behind headings where scenery interfered with reading.
- Kept architectural windows visible on tall completed towers and aligned the roof/foundation artwork.
- Guided VoiceOver requires a successful announcement; interrupted speech offers Repeat Signal without advancing the pattern. Queued speech, both String/attributed-string completion payloads, stable retry focus and cancellation-safe delayed posting are supported. Real VoiceOver testing passed after these changes.
- Large-text gameplay now uses wrapping headings, a scrollable board, pinned commands and bounded icon sizes. Home uses stacked commands/counters; the campaign map switches to one column. Visual inspection, not frame assertions alone, exposed the original clipping.
- Decorative frame slices are excluded from accessibility and construction buttons have explicit interaction/accessibility shapes. This corrected oversized hit frames and wrong navigation at large text sizes; the final observed Practice frame is `(20, 727, 362, 52)` inside the 402 × 874-point app.

### Packaged resources

Inspected the built app: original bundle ID, minimum OS 18.0, device family `[1]`, portrait-only iPhone orientations and LaunchScreen storyboard are present. All 13 CAF files are packaged; the packaged content.json is byte-identical to the supplied file. Artwork is compiled into Assets.car. The source resource set contains 20 main images, eight UI images, twelve sound effects and one musical loop. This does not constitute audible playback verification.

### Remaining scope

Audio output remains muted: timbre, musical-loop audition and physical haptics are not verified. No physical device, other simulator size/OS, frame-rate instrument or signing/distribution run has been used.

## Evidence

Build/test logs, compact summaries and selected screenshots are kept under `/private/tmp/tower-window-recall-qa`. Final successful bundles include `history-lifecycle.xcresult`, `accessible-controls.xcresult` and `voiceover-final.xcresult`. Heavy intermediate failed-run bundles and automatically recorded failure videos were removed after diagnosis. Xcode could not collect its optional simulator diagnostics because the global developer directory points to Command Line Tools; this did not prevent successful test execution, and the global setting was left unchanged. Source test harnesses remain in the project for repeatable checks. No commit, push, archive, IPA or publication was requested or performed.

The installed app retains the progress created by these checks (30 campaign floors and 90 stars) and its test Practice settings. App data was not reset or removed.

## Final environment restoration

The application and test runner are terminated (no matching launchctl processes). The temporary installed XCTest runner was removed; the game and its data remain. Device Hub confirms VoiceOver off, Text Size 3 and Sound restored to 0.6. Both user-booted simulators remain booted; no simulator was started or shut down by this verification. Final `git diff --check` passes. No changes were committed.
