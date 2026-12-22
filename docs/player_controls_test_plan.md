# Mouse Aim, Weapon Selection and Dash Controls

Player movement follows the screen X and Y axes independently of cursor aim.
The ship, weapon muzzle, collision shape, and its shield continue rotating
together, so attacks use the same mouse-aimed heading.

## Key bindings

| Input | Action |
|---|---|
| Move mouse | Aim with crosshair (slower while charging/firing the primary laser) |
| W | Move up |
| S | Move down |
| A | Move left |
| D | Move right |
| Left mouse button | Click to fire stock gun; hold with Automatic fire or charged modes/alternates |
| Right mouse button | Default/laser: toggle primary/alternate; wave: instant pulse |
| Right-click during alternate charge | Cancel charge and return to primary mode |
| Scroll down / up | Next / previous unlocked weapon; wraps around |
| 1 / 2 / 3 | Select default / wave / laser directly |

WASD may be combined diagonally, but its input is normalized so diagonals do
not exceed the configured `max_speed`. Existing movement acceleration,
screen-boundary clamping and weapon firing rules remain. Mode changes are
blocked while firing, charging a secondary, dashing or playing the shield animation. Scroll skips
locked modes; number keys cannot select a locked mode. HUD clicks do not fire.
The stock gun requires fresh clicks with a 0.5-second cooldown; a click during cooldown
is not buffered. Buying Automatic fire enables repeat shots while holding the button.

Default mode: right-click once, then hold left-click to retract the shield and
charge a dash; release to travel 150–500 px toward the crosshair at 900 px/s. The shield
returns after the burst; the original cost of 2 energy and 3-second cooldown
remain. Wave mode uses an immediate 325 px repulsion/stun pulse on right-click,
with quadratic distance-based enemy stun (3 s at center, 1 s at edge) and no direct damage. Laser mode
throws a non-damaging gravity anchor, with its independent cooldown and a
charge-controlled throwing distance of 80–500 px and a 200 px field radius. Gravity anchor adds 35% of maximum heat per launch and requires that much remaining capacity. Charging dash or gravity anchor stops WASD and residual drift
while still allowing aim; both suppress the shield until the charge ends
(or the dash completes). Four blue diagonal crosshair markers indicate
charged alternate selection independently of charge and cooldown. Wave mode
always uses the primary cursor; the pulse does not interrupt left-click firing.
Dash costs 2 energy; the optional purchased blades grow during charge
and deal 6 damage per struck enemy once per dash.
The contextual target preview vanishes on release or cancellation;
the crosshair ring shows the selected ability's independent cooldown until ready.
The laser's muzzle ball launches with an eased flight and world-space pixels,
then shows contracting pixel rings and a purely visual final collapse.
See [secondary abilities](secondary_abilities.md) for details.

Old A/D steering and the Shift slow-turn binding are removed. Mouse aiming
remains immediate with default and wave weapons. Holding Fire while the
large laser is selected now limits angular turn speed: it decreases from
45 degrees/second at the start of charge to 5 degrees/second when firing.
WASD target speed falls to 30% while charging/firing; the first actual shot
applies a 270 px/s backward velocity impulse that decays through normal glide.
Releasing Fire eases turn speed back toward normal; changing modes restores
immediate aiming.

## Speed enemy speed

Speed enemy stat retains its existing base `enemy_speed = 1.8` and now has
`speed_multiplier = 1.5`. The multiplier is applied after the spawn's speed
randomization in `Enemy._apply_enemy_stats()`, so the final randomized
movement speed is exactly 1.5× the previous value. Other enemy types use
the default multiplier 1.0.

## Automated checks

From the Godot project root:

```sh
godot --headless --path . res://tests/test_runner.tscn -- res://tests/player_controls_test.gd
```

The test covers four mouse directions, the cursor overlapping the ship,
screen-axis movement independent of ship rotation, normalized diagonal speed,
input bindings, viewport input dispatch, GUI click isolation, multi-notch
scrolling, unlock restrictions, dash charge, direction, energy, movement lock
and recovery, shield suppression/recovery, cursor selection, range, cooldown,
preview lifecycle, gravity attraction and wave repulsion.

## Manual checks

1. Move the mouse to each side and quadrant of the ship: the nose and muzzle
   should point at the cursor, independent of velocity.
2. Hold W while moving the mouse in a circle: the ship should move in the
   upward screen direction. Hold S to move down, A to move left and D to move right.
3. Hold W+A, W+D, S+A and S+D: diagonal movement should not be faster than W.
4. Fire all three weapon modes while moving and strafing: bullets should
   launch toward the cursor using the existing muzzle position.
5. Charge the wave: aiming responds immediately. Charge and fire the laser:
   aiming slows progressively to prevent instant screen-wide sweeps. Test
   smooth recovery after releasing Fire and during overheat.
6. Click and release right-click once, then tap or hold/release left-click in default mode.
   Verify alternate stays selected after releasing right-click, but successful
   activation returns to primary; the cooldown ring remains visible.
   Hold WASD before and during charging: the ship must stop immediately and
   continue aiming. Change aim during the burst: the dash follows its original
   direction. Verify charge arc, endpoint, energy drain, shield retraction/recovery,
   cooldown and fading blue trail.
   Verify the arms tuck in parallel and the compact blue-gradient triangular blades
   flare as charge grows, reaching roughly one third of the original ship's visible area
   combined at full charge.
   Blades strike only while dashing; tank shields block them. The original ship
   appearance returns on completion or cancellation. Hold full dash charge for three
   seconds and verify automatic maximum-range activation; shake must not move the
   ship collision or aiming origin.
   In wave mode, right-click during primary fire to verify immediate repulsion,
   stun, yellow sparks, shield/field retraction and eased turn recovery.
   In laser mode, verify the charged
   muzzle ball launches to the preview, attracts enemies for the original
   duration, draws inward-moving pixels and collapses. Launch adds 35% heat and recoil.
   Verify that the gravity charge stops movement, retracts the shield even
   during shield regeneration, and restores movement and an eligible shield on
   launch or cancellation. Hold full charge for five seconds to auto-launch if heat permits.
   At 100% heat, lockout disables the shield; after cooling to zero, verify an extra
   1.5-second shield recovery while weapons and normal movement are available. Wave pulse should not stop the player's movement or drop the player's shield.
   Cancel a partial or full charge by clicking right-click again before releasing
   left-click. Verify that visuals and shield reset, no energy or cooldown is spent,
   and holding left-click
   while re-entering alternate mode does not restart the charge. Verify that
   left-click routes to the selected attack and pause/focus loss returns to primary.
   Check each mode's cooldown ring refills, preserves progress when switching
   modes, and vanishes at readiness.
7. Scroll both ways and use 1/2/3, including with modes locked. Verify that
   switching wraps, skips locked modes and is blocked while firing or dashing.
   Click HUD buttons to confirm they do not start firing.
8. Check enemy bullets, mines, tank shield blocking and predictive projectile
   evasion after moving and firing with the new controls.
9. Spawn Speed enemies with existing game test mode and confirm their final
   randomized movement speeds are 50% higher than before.
