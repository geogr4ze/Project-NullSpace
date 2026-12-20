# Shop and progression

A run begins with the stock single-target gun and dash. Shield, energy blades, Shockwave
(the existing wave mode and pulse), and Heavy Armament (laser and gravity well) are separately
purchased. The latter two are display labels only: original mode IDs and input actions remain.
Both campaign and sandbox have the same unlocks and zero credits. Sandbox retains its 10,000
starting energy and balance editors. Reset Ship retains purchases; Reset Progression clears
all purchases, cash, and multipliers, restores test energy and stock stats, and preserves enemies.

Press the HUD shop button or M between waves to open the solid, screen-space holographic panel.
The arena keeps running; Play, Autoplay, other panel inputs and fresh combat inputs are locked
while the shop is open. The Ship, Economy and Equipment tabs start visible. Mode tabs appear
on purchase, and shield/blade tracks remain hidden until their equipment is owned. Exit with
Return to game, Escape or M. The panel retracts without changing scene or recreating the ship.
Shop rows wrap and stack purchase controls at smaller viewport widths, and the entire layout
scales within narrow or short windows. The shield HUD row remains absent until unlocked,
then expands with the same timeline as the heat row.

## Balance and stats

`Shopcontrol.UPGRADES` is the authoritative item catalogue. Forty-seven repeatable upgrade tracks, a one-time
automatic-fire upgrade, and four equipment purchases use base prices and level caps. Most tracks have five levels;
prices scale by 1, 1.8, 3, 4.5, 6.5 (rounded to whole credits). The purchase is applied only if
credits cover the price, the shop is open, its equipment is owned, and its cap has not been met.
Nothing is mutually exclusive. The base gun fires one shot per click, at most twice per second,
and hits one target.
Automatic fire costs 75 credits; firing-frequency and piercing upgrades are separate.
Stock projectile travel is 1,000 px (gun), 1,200 px (wave), and 1,400 px (laser); range upgrades
increase those distances. At the gun’s range limit, its shot loses collision and damage, then
fades and shrinks into blue pixels over 0.24 seconds. The continuous laser and particles
match its nominal range. Gun, wave and laser keep their authored projectile and collision
dimensions; ability area upgrades (pulse radius and gravity-well radius) remain available.

The current roster awards 24,896 base credits before the final wave, excluding multipliers.
The reward track costs more than ordinary upgrades and adds 10 percentage points per tier,
up to 1.5x. Even a theoretical full-run 1.5x multiplier yields only 37,344 credits before wave 50;
the catalogue costs approximately 72,255 credits, so buying everything remains impossible.
These are initial design balance values, not playtest-proven difficulty settings. Credit rewards
and wave rosters themselves are unchanged.

## Verification

Run `godot --headless --path . res://tests/test_runner.tscn -- res://tests/shop_progression_test.gd`.
This checks the starting loadout, locked mode selection, actual overlay purchases and dynamic tabs,
transaction safety and caps, responsive two-dimensional layouts, live wave/input locks, fixed
projectile sizes, representative live stat changes, and economy constraints. Existing
combat tests equip their fixture's required equipment before exercising upgraded combat systems.
Manually check presentation, opening/closing, scroll/navigation, and balance with a normal playthrough.
