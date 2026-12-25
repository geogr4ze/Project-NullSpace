# 50-wave campaign

The runtime source of truth is [waves.json](../data/waves/waves.json). All enemy counts are fixed; only their arrival order and existing spawn positions are randomized. Victory follows the last enemy in wave 50, not the last spawn.
Each spawned ship carries its wave generation and unique per-wave spawn ID.
Only outstanding IDs from the active generation can count as kills, so duplicate,
stale and test-enemy deaths cannot release spawn slots or advance the campaign.
The HUD displays only the actual started wave number (for example, "Wave: 12").

## Difficulty and spawning

Threat weights: Basic 1, Speed 2, Support 4, Tank 7, Railgun 9, Mineship 6,
Harvester 10.
The first three waves use fixed budgets of 10, 15, and 20. Subsequent budgets are:

- Waves 4–10: round(20 * 1.15^(wave - 3)), approximately 15% growth per wave.
- Waves 11–50: round(53 * 1.06^(wave - 10)), approximately 6% growth per wave.

These formulas are design targets for the predetermined rosters, not runtime generation.
Threat estimates do not guarantee measured difficulty; interactions, shop upgrades and
spawn caps can affect gameplay. No enemy health, damage, weapon settings or AI are
scaled by wave.

Waves 1–3 are Basic-only (10, 15, and 20 ships). Speed first appears in wave 4
(one ship), with three in wave 5 and two additional Speed ships per wave through
wave 10. Support, Tank, Railgun, Mineship and Harvester debut at waves 10, 15,
20, 25 and 30, respectively, each with one ship. Later rosters vary the balance
of fast threats, support fields, shielding, ranged fire, mines and energy denial.
Harvester counts are 0–1 on waves 30–34, 1–2 on 35–39, 1–3 on 40–44 and
2–3 on 45–50. Each Harvester replaces four Basics and three Speed ships
(10 threat points), preserving every existing wave budget and simultaneous cap. These are provisional balance values.

The simultaneous cap allows all 10, 15 and 20 Basic ships in the opening waves,
then gradually increases to 40 in wave 50. Spawn intervals decrease linearly from
0.7 s on wave 1 to 0.1 s on wave 50, rounded to four decimal places in the data.
The cap counts living enemy
ships, not mines or projectiles; spawning waits for a kill when full. The timer
pauses with the game. New ships use the existing right-edge spawn path.

## Wave roster

| Wave | Basic | Speed | Support | Tank | Railgun | Mineship | Harvester | Total | Threat | Max alive | Interval (s) |
|:---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1 | 10 | 0 | 0 | 0 | 0 | 0 | 0 | 10 | 10 | 10 | 0.7 |
| 2 | 15 | 0 | 0 | 0 | 0 | 0 | 0 | 15 | 15 | 15 | 0.6878 |
| 3 | 20 | 0 | 0 | 0 | 0 | 0 | 0 | 20 | 20 | 20 | 0.6755 |
| 4 | 21 | 1 | 0 | 0 | 0 | 0 | 0 | 22 | 23 | 22 | 0.6633 |
| 5 | 20 | 3 | 0 | 0 | 0 | 0 | 0 | 23 | 26 | 23 | 0.651 |
| 6 | 20 | 5 | 0 | 0 | 0 | 0 | 0 | 25 | 30 | 24 | 0.6388 |
| 7 | 21 | 7 | 0 | 0 | 0 | 0 | 0 | 28 | 35 | 25 | 0.6265 |
| 8 | 22 | 9 | 0 | 0 | 0 | 0 | 0 | 31 | 40 | 26 | 0.6143 |
| 9 | 24 | 11 | 0 | 0 | 0 | 0 | 0 | 35 | 46 | 27 | 0.602 |
| 10 | 23 | 13 | 1 | 0 | 0 | 0 | 0 | 37 | 53 | 28 | 0.5898 |
| 11 | 24 | 14 | 1 | 0 | 0 | 0 | 0 | 39 | 56 | 28 | 0.5776 |
| 12 | 26 | 13 | 2 | 0 | 0 | 0 | 0 | 41 | 60 | 28 | 0.5653 |
| 13 | 27 | 16 | 1 | 0 | 0 | 0 | 0 | 44 | 63 | 28 | 0.5531 |
| 14 | 27 | 14 | 3 | 0 | 0 | 0 | 0 | 44 | 67 | 29 | 0.5408 |
| 15 | 28 | 14 | 2 | 1 | 0 | 0 | 0 | 45 | 71 | 29 | 0.5286 |
| 16 | 28 | 16 | 2 | 1 | 0 | 0 | 0 | 47 | 75 | 29 | 0.5163 |
| 17 | 24 | 15 | 3 | 2 | 0 | 0 | 0 | 44 | 80 | 30 | 0.5041 |
| 18 | 22 | 18 | 3 | 2 | 0 | 0 | 0 | 45 | 84 | 30 | 0.4918 |
| 19 | 28 | 20 | 2 | 2 | 0 | 0 | 0 | 52 | 90 | 30 | 0.4796 |
| 20 | 24 | 18 | 3 | 2 | 1 | 0 | 0 | 48 | 95 | 31 | 0.4673 |
| 21 | 26 | 20 | 3 | 2 | 1 | 0 | 0 | 52 | 101 | 31 | 0.4551 |
| 22 | 23 | 22 | 2 | 2 | 2 | 0 | 0 | 51 | 107 | 31 | 0.4429 |
| 23 | 29 | 19 | 4 | 3 | 1 | 0 | 0 | 56 | 113 | 31 | 0.4306 |
| 24 | 21 | 24 | 3 | 3 | 2 | 0 | 0 | 53 | 120 | 32 | 0.4184 |
| 25 | 29 | 23 | 4 | 3 | 1 | 1 | 0 | 61 | 127 | 32 | 0.4061 |
| 26 | 20 | 24 | 4 | 3 | 2 | 2 | 0 | 55 | 135 | 32 | 0.3939 |
| 27 | 22 | 28 | 4 | 4 | 1 | 2 | 0 | 61 | 143 | 33 | 0.3816 |
| 28 | 21 | 26 | 5 | 4 | 2 | 2 | 0 | 60 | 151 | 33 | 0.3694 |
| 29 | 17 | 30 | 4 | 4 | 3 | 2 | 0 | 60 | 160 | 33 | 0.3571 |
| 30 | 15 | 27 | 5 | 5 | 2 | 3 | 1 | 58 | 170 | 34 | 0.3449 |
| 31 | 19 | 32 | 6 | 4 | 3 | 3 | 0 | 67 | 180 | 34 | 0.3327 |
| 32 | 18 | 33 | 5 | 5 | 2 | 4 | 1 | 68 | 191 | 34 | 0.3204 |
| 33 | 23 | 32 | 7 | 6 | 3 | 3 | 0 | 74 | 202 | 34 | 0.3082 |
| 34 | 14 | 34 | 7 | 5 | 4 | 4 | 1 | 69 | 215 | 35 | 0.2959 |
| 35 | 17 | 35 | 6 | 7 | 3 | 5 | 1 | 74 | 227 | 35 | 0.2837 |
| 36 | 12 | 34 | 8 | 7 | 4 | 4 | 2 | 71 | 241 | 35 | 0.2714 |
| 37 | 19 | 42 | 7 | 7 | 4 | 5 | 1 | 85 | 256 | 36 | 0.2592 |
| 38 | 18 | 36 | 9 | 8 | 5 | 4 | 2 | 82 | 271 | 36 | 0.2469 |
| 39 | 16 | 42 | 8 | 9 | 4 | 6 | 2 | 87 | 287 | 36 | 0.2347 |
| 40 | 19 | 44 | 10 | 8 | 5 | 6 | 2 | 94 | 304 | 37 | 0.2224 |
| 41 | 23 | 48 | 10 | 10 | 6 | 5 | 1 | 103 | 323 | 37 | 0.2102 |
| 42 | 27 | 51 | 9 | 10 | 5 | 7 | 2 | 111 | 342 | 37 | 0.198 |
| 43 | 20 | 46 | 12 | 11 | 6 | 7 | 3 | 105 | 363 | 37 | 0.1857 |
| 44 | 29 | 54 | 11 | 12 | 7 | 6 | 2 | 121 | 384 | 38 | 0.1735 |
| 45 | 31 | 56 | 14 | 11 | 7 | 8 | 2 | 129 | 407 | 38 | 0.1612 |
| 46 | 25 | 55 | 13 | 14 | 7 | 9 | 3 | 126 | 432 | 38 | 0.149 |
| 47 | 30 | 64 | 14 | 14 | 8 | 9 | 2 | 141 | 458 | 39 | 0.1367 |
| 48 | 25 | 63 | 16 | 15 | 9 | 9 | 3 | 140 | 485 | 39 | 0.1245 |
| 49 | 31 | 70 | 16 | 16 | 9 | 11 | 2 | 155 | 514 | 39 | 0.1122 |
| 50 | 20 | 71 | 18 | 17 | 10 | 12 | 3 | 151 | 545 | 40 | 0.1 |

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

## Registered enemy IDs

Wave JSON uses permanent IDs `enemy1` through `enemy7` in the same order as the
original numeric enemy enum: Sentinel, Razor Wing, Conduit, Bastion, S.P.E.A.R.,
O.R.B. and R.U.I.N. Display names can change without altering rosters. All enemies
share one scene and script for the common behavior; specialized assets and
scripts use their numbered prefix.
