# Tower Window Recall — implementation handoff

Implementation date: 3 December 2026. Working branch: `main`. The checkout was clean before implementation. The initial handoff was source-only. The user subsequently authorized builds and testing; current execution evidence and limitations are recorded in [Verification.md](Verification.md). No commits or pushes were performed.

## Implemented source

| Requirement | Implementation |
|---|---|
| SwiftUI, iPhone, portrait, iOS 18+ | Existing `project.xcproj`, original bundle ID retained, deployment/family/orientation/display name configured |
| 30 authored levels, five districts | Exact supplied `content.json`, validated by `ContentCatalog` before opening the game |
| Recall / Sequence / Focus | Separate ordered/set answers, pure `AttemptEvaluator`, common bottom-origin `FacadeBoard` |
| Fixed campaign and variable practice timings | `GameSession` monotonic deadlines; observation begins from the board's visibility callback |
| Campaign integrity | Per-level build IDs, three stability segments, best stars, first-completion floors, explicit Rebuild/Replay |
| Endless | Unlock at L06, rotating rules after saved checks, height-based bands, uniform sampling, bounded anti-repeat fallback |
| Practice | Per-rule setup, numeric bounds, timing choices, Guided Study, separate streak/history |
| Guided accessibility | Manual hide/next, VoiceOver step announcement completion, hidden answer-state target labels |
| Loading and introduction | System storyboard, animated resource preparation, five pages with isolated interactive demonstrations |
| Full navigation | Tower Yard, native navigation stack, campaign map/cards/rewards, setup, gameplay/pause, result/review, history/statistics, settings/about, finale |
| Review and history | Immutable original pattern and answer snapshots; set differences and ordered sequence comparison; rule/source/grid/timing/guided filters |
| Persistence | One actor-owned versioned archive in Application Support; atomic file replacement; confirmed archive only after successful write |
| Idempotency | Lifetime round receipts and durable build/run last-result snapshots, independent of bounded history |
| History bounds | Latest 900 attempts and 100 ended/stopped runs; lifetime progression and records remain separate |
| Interruption recovery | Opaque scene mask, cancelled unfinished study without penalty, fresh generated patterns, persisted answer restoration in Pause, saved result priority |
| Storage errors | Content/read errors separated; explicit reset confirmation; start failure, staged result retry, unsaved-leave warning, persistent unavailable-storage notice |
| Audio and haptics | Semantic events, 3-player bounded pools, one music player, independent toggles, ambient audio category, no spatial/answer cues during study |
| Materials and layout | Shared raster artwork, source-aware nine-region stretching, at least 44 pt window hit areas, reduced-motion branches, readable shape markers |

## Resources

- 20 primary images and 8 UI images: `Assets.xcassets`. The app icon source is stored once in `AppIcon.appiconset`.
- ImageGen prompts, dimensions, production adjustments and provenance: `ArtManifest.md` and `ArtManifest.json`.
- 12 effects and one original instrumental loop: `Resources/Audio`.
- Audio provenance, levels and score: `AudioManifest.md`; reproducible original synthesis source: `Tools/create_audio.py`.
- The 48-second music contains exactly 2,304,000 stereo frames at 48 kHz. Note tails wrap across the boundary.

## Presentation refresh — 4 December 2026

- Status bar hidden app-wide through generated Info.plist settings and the SwiftUI root.
- Launch storyboard contains only the full-screen Canal Yard background.
- Startup displays the looping construction vignette for at least 2.5 seconds while actual resources prepare; no percentage or progress bar. Resource failures retain Retry/Reset actions, and unusually slow preparation is allowed to finish before entering the game.
- Tower Yard and all five introduction pages use a fixed, adaptive composition without scroll containers. Decorative space yields to controls. Tower Yard caps Dynamic Type at XXXL; introduction copy uses bounded scaling and retains VoiceOver labels.
- Slow sky drift/light particles loop behind menu screens. Memory boards retain a still background, and Reduce Motion/background lifecycle stop decorative motion.
- Original ImageGen app icon refreshed with polished gold, glowing windows and small reward accents; see ArtManifest.md for prompt/provenance.
- Visual direction informed by the warm focal lighting in [Ocellus's Clash Royale loading art](https://ocellusart.artstation.com/projects/zxYYd6) and the saturated construction-world presentation of [Township](https://playrix.com/games/township). No artwork or branding from those games is included.

This refresh was reviewed in source/diff and by inspecting the icon file. No build, application launch, simulator run, preview or test was performed for these changes. The earlier execution report does not verify the refreshed layouts or current loading/audio code.

## Initial source-only verification

Source and diff review only for app behavior. Read all six supplied specification files and compared implementation responsibilities to their acceptance requirements. The bundled JSON is byte-identical to the supplied file: 30 levels, ten per rule. Reviewed transaction ordering, terminal cycles, retry identities, response locking, interruption handling, practice bounds, coordinates, answer concealment and history retention directly in source. Checked the project configuration diff and `git diff --check`.

Inspected asset files and production metadata independently of the app. CAF headers confirm specified durations, sample rate, channels and bit depth. Graphics dimensions/alpha and facade aperture measurements are documented in the art manifest. These inspections are not app execution or performance evidence.

## Initial verification boundary (superseded by the verification report)

At the initial handoff the project had not been compiled. Follow-up build, interface and persistence checks are documented in [Verification.md](Verification.md); that report distinguishes executed checks from remaining device, audio and performance limits. No claim of release readiness is made. App Store submission also requires actual account-specific support/privacy URLs, screenshots, copyright owner, SKU, categories and questionnaires from `store.md`; publication was not requested.
