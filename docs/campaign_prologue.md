# Campaign introduction

The introduction is a deterministic, silent 40-second visual-only sequence for a new
campaign. Escape or Enter skips it. The cinematic creates no combat actors and never
writes progression, difficulty, currency, statistics or save data. Completion preserves
the existing routing to first-flight training or directly into the selected campaign.

| Time | Shot |
| --- | --- |
| 0–5.8s | Four flight-group ships approach a mysterious signal in a rearranged copy of the original star art. |
| 5.8–10.6s | 32 contact fighters converge from three directions. The squad breaks formation, evades and suffers ramming damage. Four SPEARs hold the distant backline and fire their first staggered volley. |
| 10.6–14.2s | The second SPEAR volley hits two wingmen. A supermine charges, pulling pixel particles inward and warping the nearby starfield. |
| 14.2–19.4s | The shockwave separates the player; their ship spins, sheds sparks, loses engine power and fades to black. |
| 19.4–27s | The original gameplay starfield appears beneath the blackout. A dark, powerless hull slowly drifts. |
| 27–32.4s | Engine and hull illumination return, followed by unanswered blue radio pulses. |
| 32.4–40s | The camera pulls back from the ship to reveal a large armored hostile station launching reinforcements. |

Ships use the existing gameplay textures at their native 0.098 artwork scale, with the
correct up-facing sprite rotation for both factions and a wide camera that never enlarges
the battlefield above gameplay size. Four SPEARs are the only firing craft: each fires
twice from its real barrel, tracking predicted trajectories with a smooth turn and independent
backward recoil. The player and other attackers use movement, contact and evasion only.
Camera motion and flight trajectories use continuous cubic paths, velocity-based rotation
with capped yaw, historical nozzle particle emission, and integrated shockwave impulses.
All firing, impacts and hull breakups are visual only. The supermine uses the gameplay
void-lens shader with a separate cosmetic pixel shockwave. The station is original layered pixel artwork assembled in code.
The starfield swap happens entirely during blackout. There are no captions, HUD or sound
effects. The passage of years is implied through the dark hull and drifting shot, not text.

## Verification

Run the headless `campaign_prologue_test.gd` and `arena_layout_test.gd` suites to verify
the timeline, state isolation, field change, camera, lens and responsive world bounds.
Manually review rendered frames, animation pacing and the Windows export.
