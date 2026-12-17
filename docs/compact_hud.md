# Compact player HUD

- Fixed top-left compact pixel-style status display with dark metallic frames,
  green hull, blue shield, and amber heat. Icons replace normal word labels.
- Health is 174 px wide; shield is 146 px and heat 126 px. Values display current /
  maximum hull and shield, and percentage heat. An unconfigured shield reads zero.
- The heat bar appears for weapon 3 only. Over 0.30 seconds, the energy, money and
  score counters slide down 21 pixels, the thermometer fades in, and the heat gauge
  expands horizontally. Leaving weapon 3 reverses the timeline, including halfway
  through an interrupted animation. Health and shield do not move.
- HUD rows fade separately near the ship (120–240 px from their bounds; 36% minimum)
  and regain opacity smoothly. Wave messages retain their own timed fade; existing
  control tabs remain clickable. Crosshair visuals are untouched.
- Existing energy, money, score, wave and low-energy warning updates stay connected.
  Old world-space player bars are hidden, not removed, so the underlying player
  state, shield logic and heat behavior remain unchanged.

## Verification

Run `godot --headless --path . res://tests/test_runner.tscn -- res://tests/player_hud_test.gd`
to check the real scene, counter positions, reversal, opacity and preserved signals.
Manually verify full-size visual readability, style, heat expansion/retraction,
proximity fade, pause/shop buttons and HUD at different window sizes.
