# Campaign introduction

The introduction is a deterministic, silent 40-second visual-only sequence for a new
campaign. Escape or Enter skips it. The cinematic creates no combat actors and never
writes progression, difficulty, currency, statistics or save data. Completion preserves
the existing routing to first-flight training or directly into the selected campaign.
Both possible destinations are preloaded before the cinematic plays.

| Time | Shot |
| --- | --- |
| 0–5.8s | Four flight-group ships approach a mysterious signal in a rearranged copy of the original star art. |
| 5.8–10.6s | 32 contact fighters converge from three directions. The squad breaks formation, evades, suffers ramming damage and returns Ion Blaster fire. Four SPEARs hold the distant backline and fire their first staggered volley. |
| 10.6–14.2s | The squad finishes its return-fire volleys, destroying six attackers in total. The second SPEAR volley hits two wingmen. A supermine charges, pulling pixel particles inward and warping the nearby starfield. |
| 14.2–19.4s | The shockwave separates the player; their ship spins, sheds sparks, loses engine power and fades to black. |
| 19.4–27s | The original gameplay starfield appears beneath the blackout. A dark, powerless hull slowly drifts. |
| 27–32.4s | Engine and hull illumination return, followed by unanswered blue radio pulses. |
| 32.4–40s | A hard cut reveals an independent hostile station shot with no player ship visible. The incoming signal powers up the reactor and hangars, and reinforcements deploy. The cinematic hard-cuts to the actual player at the destination arena’s usual spawn, facing right. |

Ships use the existing gameplay textures at their native 0.098 artwork scale, with the
correct up-facing sprite rotation for both factions and a wide camera that never enlarges
the battlefield above gameplay size. Four SPEARs are the only firing hostile craft: each fires
twice from its real barrel, tracking predicted trajectories with a smooth turn and independent
backward recoil. Each of the four blue pilots fires twice with the native Ion Blaster projectile,
using the real muzzle and predicted attacker intercepts. Six kills produce actual cosmetic wrecks;
the remaining contact fighters do not fire. The blue pilots ease into and out of their firing
headings while preserving their continuous flight paths.
Camera motion and flight trajectories use continuous cubic paths, velocity-based rotation
with capped yaw, historical nozzle particle emission, and integrated shockwave impulses.
All firing, impacts and hull breakups are visual only. The supermine uses the gameplay
void-lens shader with a separate cosmetic pixel shockwave. The station is original layered pixel artwork assembled in code.
At the final cut the live arena is already present with its original gameplay starfield,
but combat is locked and all HUD elements are hidden for 0.65 seconds. The existing
power-up reveals the actual hull/shield and counts up resources, slides the allowed
action tabs together, then reveals the settings gear. First-time training preserves
its center spawn and lesson-specific hidden controls; its instruction hologram fades
in before control is released. The one-shot prologue entry flag is not persisted, and
other gameplay entries retain their existing timing. No additional loading screen
or final blackout is introduced.

The starfield swap happens entirely during blackout. There are no captions, HUD or sound
effects. The passage of years is implied through the dark hull and drifting shot, not text.

## Verification

Run the headless `campaign_prologue_test.gd` and `arena_layout_test.gd` suites to verify
the timeline, state isolation, field change, camera, lens and responsive world bounds.
Manually review rendered frames, animation pacing and the Windows export.
