# UI acceptance scenarios

These are source-derived scenarios, not a claim that every scenario passed. Execution evidence belongs in `Verification.md` and the corresponding XCTest result bundles. Tests operate through visible controls, never reset local data, and do not inject launch-state seeds.

## Execution order

1. `SmokeTests/testLaunchAndExposeInterface`: observe the actual starting accessibility tree.
2. `FlowTests/testOnboarding`: five informational pages. From Home, use Settings → Replay Introduction.
3. `FlowTests/testCompletePlayerJourney`: campaign, Practice, Endless, history, settings, and answer recovery. It does not repeat completed onboarding on retries.
4. `LifecycleTests/testStudyInterruption` and `LifecycleTests/testSequenceDraftSurvivesBackgroundAndColdLaunch`.
5. Additional accessibility/device-specific cases only after the main journey; they may change saved Practice parameters.

After a downstream selector failure, use `FlowTests/testPracticeAndEndless` or `FlowTests/testHistoryAndSettings` to continue the corresponding already-prepared state without replaying all 30 campaign levels. These targeted cases require the prior campaign/Practice fixtures produced by the main journey; they do not create or inject progress.

Run the named methods individually or in the stated order, without parallel test destinations. Never clear the app's data merely to make a rerun pass. A failure midway can leave a legitimate pending round; inspect and navigate that state first.

## Labels and routes

| Area | Route and exact labels | Assertions |
| --- | --- | --- |
| First onboarding | Four taps on `Next`, followed by `Start Building` | Headings in order: `Tower Window Recall` → `Remember the windows` → `Follow the light` → `Choose the right signals` → `Keep your tower standing` |
| Replay onboarding | Home `Settings` → `Replay Introduction` | `Done` on the last page returns to Settings. `Close` also returns there |
| Campaign entry | Home `Campaign` → `Level 1, First Lights, Window Recall` | Detail action is `Play`, `Resume`, `Replay`, or `Rebuild` according to saved cycle |
| Memory input | `Start` → `Check` | Study input unavailable; neutral answer accessibility; each grid button at least 44×44 and within app bounds |
| Recall/Focus cells | `Row 1, Column 1, not selected` / `Row 1, Column 1, selected` | Repeated tap toggles; empty Check permitted; no correctness information before Check |
| Sequence cells | `Row 1, Column 1` | Ordered insertion; repeated indices retained; `Undo`, `Clear`; Check disabled until required length; extra tap ignored |
| Standard results | `Exact Match`, `Sequence Matched`, `Try Again`, `Build Collapsed` | Accuracy; stars/stability; explicit continuation only |
| Campaign continuation | `Next Level`, `Replay`, `Try Again`, `Rebuild`, `Map` | All 30 fixed fixtures solved; three empty Recall answers consume 3→2→1→0; map re-entry preserves remaining stability |
| Review | `Review` → `Window Review` → `Back` | `Original`, `Your Answer`; sequence step list; miss/extra/distractor explanations |
| Finale | L30 `View Skyline` → `Tower Complete` | `Floors 30/30`, `Stars 90/90`, `Home`; skyline screenshot |
| Practice | Home `Practice`; segments `Recall`, `Sequence`, `Focus`; facade `4 × 6`; switch `Guided Study`; `Start Practice`; `Start` | Empty setup preview; all three exact guided answers; configuration retained by `Change Setup` |
| Guided sets | Visible coordinate labels ending `, gold circle`; distractor labels contain `, blue diamond` | Collect visible signals then `Hide Pattern`; no signal labels remain while answering |
| Guided sequence | `Next Signal` / `Start Recall` | Read one visible signal per step; ordered answer; no hidden-state access |
| Endless | Home `Endless Tower`; result `Continue` / `New Run`; pause `Home`; Home `Resume Run` / `Start New Run` | Recall→Sequence→Focus despite misses; third miss collapses; run survives Home; explicit replacement stores `Stopped` summary |
| History | `History`; segments `Attempts` / `Runs`; rule segments; native menu button labels `Source, All sources`, `Facade, All facades`, `Study, Standard + Guided`, `Timing, All timings` (menu options use the value alone) | Filter Practice + Focus + 4×6 + Guided + 4 seconds; open saved result; Review is immutable; `Lifetime records` and run summaries |
| Settings | `Sound Effects`, `Music`, `Haptics`; `About`; `How to Play` | Independent switches persist through relaunch; restore previous values; no reset confirmation is accepted |
| Draft recovery | Recalling → device Home → activate → `Site Paused` → `Resume`; terminate/relaunch → Home → `Resume Round` → Recalling | Cold launch shows Home with no `Site Paused` or Check; explicit continuation restores the partial set or ordered Sequence directly, without repeat study or automatic Check |
| Study interruption | Guided Study → `Pause` → `Resume` | Neutral Ready with `Pattern interrupted. Start again when ready.` |
| Lifecycle study interruption | Guided Study → device Home/activate → Ready; terminate/relaunch → Home → `Resume Round` → Ready | Cold launch shows Home with no `Site Paused` or leaked signals; explicit continuation opens neutral Ready with `Start`; no penalty or result |

## Evidence and limits

FlowTests keeps five representative screenshot attachments: Home, Recall answer, Sequence answer, Guided Focus study, and final skyline. It intentionally does not capture every campaign level.

The journey's random Endless scenario uses guaranteed failures: empty sets and adjacent repeated Sequence indices. `EndlessTests/testSixFloorsAdvanceDifficultyAndKeepRecord` separately observes timed public signals from immutable accessibility snapshots, answers seven rounds, checks the six-success difficulty transition, then verifies Resume, stopped-run history and retained records. A capture failure is reported separately from an answer-evaluation defect; no hidden state is injected.

Lifecycle UI tests use Guided Study to hold the study phase without racing XCTest's idle detection. Standard 4-second/pulse deadlines are not measured to millisecond precision. `VoiceOverTests` uses the real iOS 27 VoiceOver service and verifies speech-completion gating, including interrupted announcements. `AccessibilityTests` uses the largest per-process Dynamic Type preference, reveals every 4 × 6 cell and exercises twelve-step input. Audible quality and actual frame-rate measurements remain separate from these checks.
