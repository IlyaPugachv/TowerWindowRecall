# Original audio resources

Author: procedural composition and synthesis authored for Tower Window Recall in this project, 2026-12-03. Source and reproducible score: `Tools/create_audio.py`. No recordings, external samples, downloaded loops, speech, or third-party compositions are included. These project-created assets are intended for commercial distribution with the app; no third-party attribution is required. This is provenance documentation, not a claim of exclusive copyright in generated output.

All effects are CAF LPCM, signed 16-bit, 48,000 Hz, mono. Peak normalization is -3.2 dBFS with a 4 ms edge envelope. Runtime attenuation follows assets.md.

| File suffix | Duration (seconds) | Runtime gain (dB) |
|---|---:|---:|
| ui_tap | .08 | -19 |
| mark | .11 | -16 |
| unmark | .10 | -18 |
| round_start | .19 | -18 |
| recall_ready | .14 | -19 |
| check | .09 | -20 |
| crane_lift | .44 | -18 |
| floor_settle | .29 | -14 |
| stability_crack | .22 | -17 |
| collapse | .65 | -17 |
| district_complete | .64 | -15 |
| new_record | .52 | -15 |

Prefix: `wr_sfx_`, extension `.caf`.

`wr_music_tower_yard.caf`: original five-part harmonic cycle with wooden plucks, light metallic melody and soft bass. 100 BPM, 20 bars in 4/4, exactly 48 seconds / 2,304,000 frames per channel, stereo 16-bit LPCM at 48 kHz. Source peak -6.2 dBFS, runtime gain -23 dB. Note tails are folded across the sample boundary for cyclic continuity. Playback audition has not been performed. Follow-up simulator tests run with device output muted; see Verification.md for the execution scope.
