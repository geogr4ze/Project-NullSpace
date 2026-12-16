# Mouse Aim, Weapon Selection and Dash Controls

Player movement is now relative to the ship's current mouse-facing direction.
The ship, weapon muzzle, collision shape, and its shield continue rotating
together, so attacks use the same mouse-aimed heading.

## Key bindings

| Input | Action |
|---|---|
| Move mouse | Aim toward the cursor (slower while charging or firing the laser) |
| W | Move forward in the direction the ship is facing |
| S | Move backward, away from its nose |
| A | Strafe left perpendicular to the ship's nose |
| D | Strafe right perpendicular to the ship's nose |
| Left mouse button | Fire or charge the selected weapon |
| Right mouse button | Dash toward the cursor |
| Scroll down / up | Next / previous unlocked weapon; wraps around |
| 1 / 2 / 3 | Select default / wave / laser directly |

WASD may be combined diagonally, but its input is normalized so diagonals do
not exceed the configured `max_speed`. Existing movement acceleration,
screen-boundary clamping and weapon firing rules remain. Mode changes are
blocked while firing, dashing or playing the shield animation. Scroll skips
locked modes; number keys cannot select a locked mode. HUD clicks do not fire.

One right-click starts a 0.5-second, 600 px/s dash toward the cursor, with
a 3-second cooldown from activation and a cost of 2 energy. All three modes
may dash, including from rest; the travel direction is fixed on activation
while aiming remains independent. Normal movement speed resumes afterward.
The blue particle trail fades in world space. Dashing does not grant
invulnerability or deal damage; melee can be implemented separately later.

Old A/D steering and the Shift slow-turn binding are removed. Mouse aiming
remains immediate with default and wave weapons. Holding Fire while the
large laser is selected now limits angular turn speed: it decreases from
72 degrees/second at the start of charge to 8 degrees/second when firing.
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
forward/back/strafe mapping, rotated movement, normalized diagonal speed,
input bindings, viewport input dispatch, GUI click isolation, multi-notch
scrolling, unlock restrictions, dash direction, energy, duration, cooldown
and normal-speed recovery.

## Manual checks

1. Move the mouse to each side and quadrant of the ship: the nose and muzzle
   should point at the cursor, independent of velocity.
2. Hold W while moving the mouse in a circle: the ship should move in the
   direction it faces. Hold S to reverse, and A or D to strafe without turning.
3. Hold W+A, W+D, S+A and S+D: diagonal movement should not be faster than W.
4. Fire all three weapon modes while moving and strafing: bullets should
   launch toward the cursor using the existing muzzle position.
5. Charge the wave: aiming responds immediately. Charge and fire the laser:
   aiming slows progressively to prevent instant screen-wide sweeps. Test
   smooth recovery after releasing Fire and during overheat.
6. Right-click in each mode from rest and while moving. Change aim during
   the burst: the dash continues along its original direction. Hold right-click
   or click repeatedly: verify no repeated dash until a new click after cooldown.
   Verify energy drain, wall bounds and a subtle fading blue trail.
7. Scroll both ways and use 1/2/3, including with modes locked. Verify that
   switching wraps, skips locked modes and is blocked while firing or dashing.
   Click HUD buttons to confirm they do not start firing.
8. Check enemy bullets, mines, tank shield blocking and predictive projectile
   evasion after moving and firing with the new controls.
9. Spawn Speed enemies with existing game test mode and confirm their final
   randomized movement speeds are 50% higher than before.
