# Shop and progression

A run begins with the stock single-target gun and dash. Shield, energy blades, Shockwave
(the existing wave mode and pulse), and Heavy Armament (laser and gravity well) are separately
purchased. The latter two are display labels only: original mode IDs and input actions remain.
Both campaign and sandbox have the same unlocks and zero credits. Campaign starts with 150
energy. Sandbox retains its 10,000
starting energy and balance editors. Reset Ship retains purchases; Reset Progression clears
all purchases, cash, and multipliers, restores test energy and stock stats, and preserves enemies.
Every sandbox upgrade row also has a Reset button: it refunds all purchased tiers of that track
at their original prices. Refunding equipment also refunds its dependent tracks, hides locked
upgrades, and switches an unequipped weapon back to the default gun. Current resources are clamped
to restored capacities; unrelated upgrades, arena state, existing projectiles, and existing
ability cooldowns are preserved. Campaign purchases cannot be refunded.

Press the HUD shop button or M between waves to open the solid, screen-space holographic panel.
The arena keeps running; Play, Autoplay, other panel inputs and fresh combat inputs are locked
while the shop is open. The Ship, Economy and Equipment tabs start visible. Mode tabs appear
on purchase, and shield/blade tracks remain hidden until their equipment is owned. Exit with
Return to game, Escape or M. The opaque panel opens as a full-width line at its top edge,
then reveals downward without scaling its contents; closing reverses that motion. Each tab
remembers its scroll position and the last selected tab survives reopening. Refunding its
required equipment falls back to Equipment and discards that tab's saved scroll. A new run
or Reset Progression clears all shop navigation. Neither animation recreates the ship.
Shop rows wrap and stack purchase controls at smaller viewport widths, and the entire layout
scales within narrow or short windows. The shield HUD row remains absent until unlocked,
then expands with the same timeline as the heat row.

## Balance and stats

`Shopcontrol.UPGRADES` is the authoritative item catalogue. Forty-eight repeatable upgrade tracks, a one-time
automatic-fire upgrade, and four equipment purchases use base prices and level caps. Most tracks have five levels;
prices scale by 1, 1.5, 2, 3, 4.5 (rounded to whole credits). The money multiplier retains
its 1, 1.8, 3, 4.5, 6.5 price curve. The purchase is applied only if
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
up to 1.5x. With early multiplier purchases between waves, the theoretical available balance
after the 49th wave is about 32,543 credits (after the cost of the multiplier). The complete
catalogue costs 54,448 credits, so this represents about 60% of the shop. Credit rewards
and wave rosters themselves are unchanged. These are initial balance estimates, not playtest results.

Energy pickups grant 40 energy before the pickup multiplier. The laser spends 3, 6, 10, or
14 energy per projectile depending on the heat immediately before shooting: below 37.5%,
37.5–50%, 50–75%, and 75% or above, respectively. A stock full firing cycle burns roughly
1,000 energy at 60 physics ticks per second. Laser efficiency costs 120 base credits, has five
tiers, and reduces the base projectile cost by 10 percentage points per tier, rounded to the
nearest whole energy unit (minimum one). Its damage, heat generation and firing cadence are
unchanged. Shield impacts now produce damage-scaled pixel splashes, flashes and ripples.
Railgun shots scatter violet sparks on an active shield (including a shield-breaking hit)
and are absorbed. On an exposed hull, they deal damage once and continue through unchanged,
leaving violet and metallic debris at the exit point. Standard hull impacts use blue particles.
These effects do not change damage, shield regeneration, projectile size or player aim.

Stationary shop bounds are aligned to display pixels, and the shop and sandbox borders are
at least two logical pixels and widened if required by the display scale, up to eight logical
pixels to preserve content in very small windows. HUD gauge and button borders also adapt to scale;
row expansion and movement are not snapped mid-animation.

## Verification

Run `godot --headless --path . res://tests/test_runner.tscn -- res://tests/shop_progression_test.gd`.
This checks the starting loadout, locked mode selection, actual overlay purchases and dynamic tabs,
transaction safety and caps, responsive two-dimensional layouts, top-down reveal and remembered
tab/scroll state, live wave/input locks, fixed
projectile sizes, representative live stat changes, and economy constraints. Existing
combat tests equip their fixture's required equipment before exercising upgraded combat systems.
Manually check presentation, opening/closing, scroll/navigation, and balance with a normal playthrough.

## Compact Upgrade Bay layout

The centered panel caps its logical width at 1200 pixels and uses smaller
outer margins, section gaps, tier spacing and row padding while preserving
the shared border/text clearance, stable addition/subtraction slots, full
descriptions, category scroll restoration and sandbox reset controls. Narrow
windows switch to stacked upgrade rows; large windows retain horizontal rows.
