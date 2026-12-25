# Compact player HUD

- Fixed top-left compact pixel-art status display with dark metallic frames,
  green hull, blue shield, and amber heat. Icons replace normal word labels.
- Health is 342 px wide; shield is 286 px and heat 246 px (another approximately 40% larger).
  30 px icons retain the line-art silhouettes on a fine 18-by-18 binary pixel grid.
  Live values use the counters’ Space Grotesk font family at bold weight 700, with
  white text and a subtle 3 px dark outline directly over the bar fill. Values
  display current / maximum hull and shield, and percentage heat. An unconfigured
  shield reads zero.
- The heat bar appears for weapon 3 or while residual heat is positive.
  Over 0.30 seconds, the energy, money and score counters slide down 42 pixels,
  the thermometer fades in, and the heat gauge expands horizontally. The reverse
  animation starts only outside weapon 3 once heat reaches zero, including
  halfway through an interrupted animation. Health and shield do not move.
- At maximum heat, the existing laser lockout triggers a one-second red/amber
  pulse on both the heat bar and thermometer. Small gray-white pixel steam puffs
  drift upward and fade from the thermometer, following its proximity and
  transition opacity. The pulse and steam persist during forced cooling in any
  weapon mode, then return to steady amber with no steam when lockout clears.
  Ordinary partial heat never triggers the warning.
- Hull and shield numbers always show the true current values. The solid bar
  immediately drops on damage; recently lost points linger for 0.25 seconds then
  shrink over 0.40 seconds (red for health, light blue for shield). The matching
  icon briefly flashes; an acquired depleted shield shows two separate jagged
  shield fragments with a visible gap until shield points return. Both bars ease
  toward regeneration increments over 0.40 seconds, blending new increments
  from the displayed fill. Capacity
  upgrades reset the displayed fractions without false damage feedback.
  These animations never alter healing, shield regeneration or damage mechanics.
  Below 80% hull HP, the heart glyph silently expands and contracts in two pulses,
  accelerating from 72 toward 172 beats per minute as health falls. Only the glyph
  changes size; the health gauge and numbers stay fixed. Recovery to 80% or death
  stops the pulse.
- HUD rows fade separately near the ship (120–240 px from their bounds; 36% minimum)
  and regain opacity smoothly. Wave messages retain their own timed fade; existing
  control tabs retain their independent proximity fades. Crosshair visuals are untouched.
- Shop, play/pause and autoplay have 70 px dark metallic buttons with matching
  fine pixel-art icons, hover accents and their existing press animations.
  Play and autoplay retain the bottom-left dock and share a 0.50-second eased
  entrance/retraction; their individual hover responses remain independent.
  Wave completion text types beside them at 22 characters per second without a
  cursor, remains until the next wave, then fades over 0.50 seconds. New-enemy
  tips use the same Space Grotesk family at bottom center and type at 22
  characters per second, holding for six seconds after typing in combat, then
  fading the message and cursor over one second.
  Shop is below the counters and
  synchronizes its vertical position with their animated movement while its
  original horizontal hover/retraction animates independently. Any wave start
  disables and retracts shop; completion of a manual wave restores it to the
  current counter row. Autoplay keeps its pause control while the shop stays hidden.
- Existing energy, money, score, wave and low-energy warning updates stay connected.
  The original world-space player bars, containers, themes, redundant fade timers
  and unused action-button textures are removed. Player capacities, death handling,
  shield activation and heat mechanics remain independent of HUD nodes. The shop
  row signal emits only when its position changes; the actual wave-start signal
  updates action controls once. Counter styling is configured by the HUD.

## Full HD arena

The base logical viewport and default resolution are 1920 × 1080. Existing saved
window preferences are preserved. The viewport determines the full-height right-edge
enemy spawn path, the four physical outer collision walls, the player's start marker
and the inset energy portal spawn area. Ship and projectile sizes are unchanged.
The original gameplay star art stays at its previous uniform scale; additional
space is filled by deterministic rearrangements of the original star pixels rather
than enlarging the background. Menu, sandbox, campaign and training share this field.

## Flight tutorial

The ship initially faces screen-right until the first cursor movement, movement input or
attack. Flight instructions use the same Space Grotesk and blue-bordered hologram, centered
near the bottom. The title and instruction type at 22 characters per second. Completing a
task waits until all text is readable, holds for two seconds and fades only the text over
0.65 seconds. The frame stays in place between tasks. The energy lesson spawns the existing
energy portal ahead of the ship, using a safe inward position near arena borders. When
explaining the HUD or Upgrade Bay, the spotlight shades the surrounding scene by 65%,
without covering the selected control or intercepting its input. The instruction panel
temporarily yields to the open shop and the settings modal. The $500 training balance and
all training purchases reset before the campaign begins.

## Verification

Run `godot --headless --path . res://tests/test_runner.tscn -- res://tests/player_hud_test.gd`
to check the real scene, distinct binary glyph masks, bold bar font and unchanged counter font,
value fit, size, legacy bar removal, counter positions, cooling, animation reversal,
overheat pulse and steam, live-capacity upgrades and regeneration,
real damage and regeneration callbacks, two disconnected shield fragments, opacity, themed button
size/hover/input, shop opening, deduplicated shop-row updates, hidden heat layout
and actual round-start retraction.
Manually verify full-size visual readability, style, heat expansion/retraction,
proximity fade, pause/shop buttons and HUD at different window sizes.

## Loading screen

The main menu uses the shared hologram reveal and centered, responsive HUD-style
loading gauge, with a three-pixel frame, bold outlined percentage and smooth
visual progress driven by the threaded resource loader. No ship-proximity fade
applies. Campaign loading identifies the validated slot and wave, then reports
resource loading and readiness; sandbox omits those details. Text types in
sequence with one blinking underscore cursor. A runtime-only shuffled deck of 21
unattributed quotes avoids repeats until each quote has appeared, including
across campaign and sandbox transitions. After resources are ready, the completed
text remains visible for half a second before the screen retracts.

Run `godot --headless --path . res://tests/test_runner.tscn -- res://tests/loading_screen_test.gd`
for quote rotation, cursor, actual progress gating and responsive centering.

After loading a gameplay scene or retrying a result, the HUD reverses the shutdown
sequence: gauges expand and fill based on restored capacities, counters rise
from zero, controls slide into place, the sandbox panel reveals where applicable,
and the settings gear drops down. Gameplay remains locked until entry completes;
the shared background and persisted quantities never change during the animation.
