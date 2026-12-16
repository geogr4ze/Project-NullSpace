# 50-wave campaign

The runtime source of truth is [waves.json](../data/waves/waves.json). All enemy counts are fixed; only their arrival order and existing spawn positions are randomized. Victory follows the last enemy in wave 50, not the last spawn.
Each spawned ship carries its wave generation and unique per-wave spawn ID.
Only outstanding IDs from the active generation can count as kills, so duplicate,
stale and test-enemy deaths cannot release spawn slots or advance the campaign.
The HUD displays only the actual started wave number (for example, "Wave: 12").

## Difficulty and spawning

Threat weights: Basic 1, Speed 2, Support 4, Tank 7, Railgun 9, Mineship 6.
The first three waves use fixed budgets of 10, 15, and 20. Subsequent budgets are:

- Waves 4–10: round(20 * 1.15^(wave - 3)), approximately 15% growth per wave.
- Waves 11–50: round(53 * 1.06^(wave - 10)), approximately 6% growth per wave.

These formulas are design targets for the predetermined rosters, not runtime generation.
Threat estimates do not guarantee measured difficulty; interactions, shop upgrades and
spawn caps can affect gameplay. No enemy health, damage, weapon settings or AI are
scaled by wave.

Waves 1–3 are Basic-only (10, 15, and 20 ships). Speed first appears in wave 4
(one ship), with three in wave 5 and two additional Speed ships per wave through
wave 10. Support, Tank, Railgun, and Mineship debut at waves 10, 15, 20, and 25,
respectively, each with one ship. Later rosters vary the balance of fast threats,
support fields, shielding, ranged fire and mines rather than only adding Basics.

The simultaneous cap allows all 10, 15 and 20 Basic ships in the opening waves,
then gradually increases to 40 in wave 50. Spawn intervals range from 0.12–0.20 s,
with faster reinforcements again in the late campaign. The cap counts living enemy
ships, not mines or projectiles; spawning waits for a kill when full. The timer
pauses with the game. New ships use the existing right-edge spawn path.

## Wave roster

| Wave | Basic | Speed | Support | Tank | Railgun | Mineship | Total | Threat | Max alive | Interval (s) |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 0 | 0 | 0 | 0 | 0 | 10 | 10 | 10 | 0.12 |
| 2 | 15 | 0 | 0 | 0 | 0 | 0 | 15 | 15 | 15 | 0.12 |
| 3 | 20 | 0 | 0 | 0 | 0 | 0 | 20 | 20 | 20 | 0.12 |
| 4 | 21 | 1 | 0 | 0 | 0 | 0 | 22 | 23 | 22 | 0.12 |
| 5 | 20 | 3 | 0 | 0 | 0 | 0 | 23 | 26 | 23 | 0.12 |
| 6 | 20 | 5 | 0 | 0 | 0 | 0 | 25 | 30 | 24 | 0.12 |
| 7 | 21 | 7 | 0 | 0 | 0 | 0 | 28 | 35 | 25 | 0.12 |
| 8 | 22 | 9 | 0 | 0 | 0 | 0 | 31 | 40 | 26 | 0.12 |
| 9 | 24 | 11 | 0 | 0 | 0 | 0 | 35 | 46 | 27 | 0.12 |
| 10 | 23 | 13 | 1 | 0 | 0 | 0 | 37 | 53 | 28 | 0.14 |
| 11 | 24 | 14 | 1 | 0 | 0 | 0 | 39 | 56 | 28 | 0.14 |
| 12 | 26 | 13 | 2 | 0 | 0 | 0 | 41 | 60 | 28 | 0.14 |
| 13 | 27 | 16 | 1 | 0 | 0 | 0 | 44 | 63 | 28 | 0.14 |
| 14 | 27 | 14 | 3 | 0 | 0 | 0 | 44 | 67 | 29 | 0.14 |
| 15 | 28 | 14 | 2 | 1 | 0 | 0 | 45 | 71 | 29 | 0.16 |
| 16 | 28 | 16 | 2 | 1 | 0 | 0 | 47 | 75 | 29 | 0.16 |
| 17 | 24 | 15 | 3 | 2 | 0 | 0 | 44 | 80 | 30 | 0.16 |
| 18 | 22 | 18 | 3 | 2 | 0 | 0 | 45 | 84 | 30 | 0.16 |
| 19 | 28 | 20 | 2 | 2 | 0 | 0 | 52 | 90 | 30 | 0.16 |
| 20 | 24 | 18 | 3 | 2 | 1 | 0 | 48 | 95 | 31 | 0.18 |
| 21 | 26 | 20 | 3 | 2 | 1 | 0 | 52 | 101 | 31 | 0.18 |
| 22 | 23 | 22 | 2 | 2 | 2 | 0 | 51 | 107 | 31 | 0.18 |
| 23 | 29 | 19 | 4 | 3 | 1 | 0 | 56 | 113 | 31 | 0.18 |
| 24 | 21 | 24 | 3 | 3 | 2 | 0 | 53 | 120 | 32 | 0.18 |
| 25 | 29 | 23 | 4 | 3 | 1 | 1 | 61 | 127 | 32 | 0.20 |
| 26 | 20 | 24 | 4 | 3 | 2 | 2 | 55 | 135 | 32 | 0.20 |
| 27 | 22 | 28 | 4 | 4 | 1 | 2 | 61 | 143 | 33 | 0.20 |
| 28 | 21 | 26 | 5 | 4 | 2 | 2 | 60 | 151 | 33 | 0.20 |
| 29 | 17 | 30 | 4 | 4 | 3 | 2 | 60 | 160 | 33 | 0.20 |
| 30 | 19 | 30 | 5 | 5 | 2 | 3 | 64 | 170 | 34 | 0.20 |
| 31 | 19 | 32 | 6 | 4 | 3 | 3 | 67 | 180 | 34 | 0.20 |
| 32 | 22 | 36 | 5 | 5 | 2 | 4 | 74 | 191 | 34 | 0.20 |
| 33 | 23 | 32 | 7 | 6 | 3 | 3 | 74 | 202 | 34 | 0.20 |
| 34 | 18 | 37 | 7 | 5 | 4 | 4 | 75 | 215 | 35 | 0.20 |
| 35 | 21 | 38 | 6 | 7 | 3 | 5 | 80 | 227 | 35 | 0.18 |
| 36 | 20 | 40 | 8 | 7 | 4 | 4 | 83 | 241 | 35 | 0.18 |
| 37 | 23 | 45 | 7 | 7 | 4 | 5 | 91 | 256 | 36 | 0.18 |
| 38 | 26 | 42 | 9 | 8 | 5 | 4 | 94 | 271 | 36 | 0.18 |
| 39 | 24 | 48 | 8 | 9 | 4 | 6 | 99 | 287 | 36 | 0.18 |
| 40 | 27 | 50 | 10 | 8 | 5 | 6 | 106 | 304 | 37 | 0.18 |
| 41 | 27 | 51 | 10 | 10 | 6 | 5 | 109 | 323 | 37 | 0.18 |
| 42 | 35 | 57 | 9 | 10 | 5 | 7 | 123 | 342 | 37 | 0.18 |
| 43 | 32 | 55 | 12 | 11 | 6 | 7 | 123 | 363 | 37 | 0.18 |
| 44 | 37 | 60 | 11 | 12 | 7 | 6 | 133 | 384 | 38 | 0.18 |
| 45 | 39 | 62 | 14 | 11 | 7 | 8 | 141 | 407 | 38 | 0.16 |
| 46 | 37 | 64 | 13 | 14 | 7 | 9 | 144 | 432 | 38 | 0.16 |
| 47 | 38 | 70 | 14 | 14 | 8 | 9 | 153 | 458 | 39 | 0.16 |
| 48 | 37 | 72 | 16 | 15 | 9 | 9 | 158 | 485 | 39 | 0.16 |
| 49 | 39 | 76 | 16 | 16 | 9 | 11 | 167 | 514 | 39 | 0.16 |
| 50 | 32 | 80 | 18 | 17 | 10 | 12 | 169 | 545 | 40 | 0.16 |

## Editing the campaign

Each JSON entry specifies the wave number, threat, spawn_interval, max_alive and a map of enemy IDs to positive counts. Omitted enemy IDs mean zero. The loader validates all 50 entries, registered IDs, counts, cap and increasing threat at startup. When editing counts, update the threat and cap to match, and update this document and design_notes.txt.

To add an enemy, implement its gameplay/scene and register its unique id and threat in Wavecontrol.enemies alongside its existing stats. Then include that id only in the waves where it should appear. No new columns or placeholders are needed. Existing enemy scene/type wiring still needs to be updated for a genuinely new enemy type.

If exporting a standalone Godot build, include data/waves/*.json in the export preset's non-resource file filter because the loader uses FileAccess.

Run tests via the normal test runner. The integration regression starts each wave,
checks its actual HUD and scene-instantiated enemy roster, records real ship deaths,
rejects invalid or duplicate kills and verifies a single victory after wave 50:
```bash
godot --headless --path . res://tests/test_runner.tscn -- res://tests/wave_campaign_test.gd
```
