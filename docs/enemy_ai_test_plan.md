# Enemy AI Rework – Design and Test Plan

This feature branch starts from current `main`; it does not depend on older refactor branches.

## Behavior table

| Enemy | Movement/decision behavior |
|---|---|
| Basic | Pursues player; avoids stacking with nearby ships |
| Speed | Steers toward predicted interception normally; when at least five are visible, divides into two balanced flanks, stages at opposite vertical screen edges, then converges toward the player for a synchronized pincer; staging ignores tank cover, expires after five seconds, and within 150 px ships pursue directly |
| Support | Prioritizes damaged allies (including other supports) inside 420 px search radius, follows them from a safer side; otherwise orbits at 290–425 px |
| Tank | Pursues while screening a support; escorts an assigned ORB on its player-facing side. Fires two parallel purple Ion Blaster shots simultaneously from its cockpit antennas every eight seconds. |
| Railgun | Enters the arena, maintains a 650 px minimum range, retreats within bounds, separates from other SPEARs (240 px desired spacing), leads shots |
| Mine ship | Patrols the arena independently of the player, selecting cells away from other ORBs and active mines; drops mines behind its heading at randomized 12–30 second intervals |

All enemy ships now use the player's velocity interpolation (response 1.5/s):
they build thrust gradually, retain drift when desired velocity is zero, and
blend velocity through directional changes. Role-specific speed limits, target
selection, attacks, and railgun screen constraints are unchanged. Stun still
immediately cancels self-propelled movement; external forces remain separate.

## Shared rules

- **Projectile-based dodging:** Enemies dodge only when a real player projectile is predicted to intersect their collision width in the next 0.7 seconds. Prediction uses the projectile's actual trajectory/velocity, the enemy's current movement, and rotated/scaled hitbox widths (including wide waves and the large laser). No dodge happens merely because the player aims or holds Fire; once no dangerous projectile remains, ordinary steering resumes.
- The `ProjectileThreatManager` runs one centralized check each physics tick and supplies evasion vectors to enemies. Enemies ignore projectiles that have already hit them, are being deleted, are moving away, or will pass harmlessly outside their hitboxes. Existing role-based movement, tank cover, and Speed pincer behavior remain in place.
- Tanks only evade actual **large laser projectiles** (`Modecontrol.MODE2`, mode 3 in the UI). Default and wave projectiles do not trigger tank evasion because their active shields absorb them harmlessly, even if the player is now holding another weapon.
- Default bullets are completely consumed by active tank shields; wave strips overlapping the shield disappear while the remaining crest continues. All shield-vs-hull projectile handling shares a single entry point, including a supplementary swept-hit ray for high-speed bullets.

- A shared `EnemySquadManager` assigns tank/support pairs every 0.25 seconds. It pairs each support or ORB with **at most one tank**, and each tank with **at most one protected ally**, favoring nearby combinations and preserving existing assignments when sensible. Its prior-partner lookup checks object validity before retrieving the ID so dead supports never cause a "Trying to cast a freed object" error.
- **Speed pincer trigger:** When **5 or more live Speed ships are visible** in the viewport, the manager assigns them stable, balanced top/bottom roles (typically 3+2 for five ships). Off-screen ships do not count. With fewer than five visible, ships return to ordinary player-interception logic.
- **Pincer staging:** Each group moves toward its assigned top/bottom screen edge, with horizontal lanes to avoid stacking. They do not teleport. The group positions are computed from current viewport size and player position, respecting avoidance and turning, but without letting tank cover override staging.
- **Pincer launch:** When at least half of each group is near its staging edge, or five seconds have elapsed, both groups enter an attack phase together, switching to their existing predicted-intercept movement for 3.75 seconds. After a 1.5-second regrouping break, they may stage another pincer if five or more Speed enemies remain visible. If their count drops below five, the formation cancels.
- Defending a support alters the tank's chase direction rather than making it stop pursuing or reverse course. An ORB escort instead follows the point between the ORB and the player. Tanks without a partner chase the player.
- Ships use smooth, delta-time-independent angular steering instead of `look_at()` snapping. Turn responsiveness rises as ships approach the player; actual turn amount is proportional to angular error. Razor Wings and ORBs face their current movement direction so patrol/intercept paths look natural.

- The `enemy_ai` group contains spawned enemies. Each enemy considers other ships on a staggered ~0.20–0.26 second decision interval rather than checking all others at 60 FPS.
- **Tank cover is positional, not attraction.** For an eligible tank, its center must be closer to the player than the enemy is, it must lie ahead along the player-to-enemy direction, and the enemy must be within 130 px laterally behind it.
- Only living, on-screen tanks with remaining shield HP can provide cover. If the tank dies, loses its shield, moves behind the enemy, or no longer aligns with the player, cover is dropped **immediately**.
- Ships use one of five stable formation lanes, 135 px behind their tank. A 0.5-second commitment prevents switching between valid tanks too rapidly, and a 0.5-second reacquisition delay prevents oscillation after cover is lost. **Neither delay overrides the closer-to-player rule**.
- Small repulsion keeps enemies from occupying exactly the same position. Enemy spacing is sampled only when their AI decision updates.
- If no valid tank is in front, each enemy immediately uses its own role's movement logic.

## Shared hull visibility

- All seven enemy types may move partly beyond the screen after entry. Side limits
  use conservative opaque-pixel area margins for all hull frames and headings.
  Beveled corners ensure clipping on two edges cannot remove over half of the hull.
- Keep the usual movement targets, acceleration, gravity/repulsion and stun coast.
  Only blocked outward velocity is removed. Offscreen reinforcement entry and
  recovery after resize remain continuous. Extremely small viewports may not have
  enough space for the minimum area; the safety bevel is capped to fit.
- `tests/check_enemy_hull_visibility.py` verifies the side and corner limits from the
  sprite pixel geometry and Harvester artwork, including angular and shake padding.
  Run it after changing hull art, scale, or vibration. The runtime only uses the
  verified constants and simple geometric clamps.

## Railgunner firing polish

- Entry/ordinary movement cap: 88 px/s (previously 110); retreat and dodge cap: 152 px/s
  (previously 190). Target selection, warning timing and firing cadence are unchanged.
- The ship smoothly turns toward the existing predicted firing target, including while strafing.
  Shots always leave along the current visible barrel; there is no instantaneous aiming snap.
  Rapid player direction changes may evade the shot before the hull finishes turning.
- An upright warning glyph is centered in front of the actual barrel. Aligned
  dashes lead from the muzzle to 200 px, omitting any that would overlap the glyph.
- Each successful shot starts a separate 150 px/s backward kick along the actual projectile's
  world-space direction. Normal steering is suppressed for 0.12 s, then smoothly restored over
  0.18 s. The kick decays using the player's glide response, including during stun. Enhanced
  shots reset the kick to their own firing direction rather than stacking residual recoil.
  Normal movement stays within a steering box expanded up to 20 px per side.
  Only recoil can push farther out, within the shared minimum-half-visible hull bounds;
  a physical-edge collision ends the kick without redirecting it. The ship then glides back into its
  steering box, prioritizing reentry over dodge and separation. Compact viewports reserve
  part of the available margin for recoil. Aim never snaps.
- A stepped violet muzzle flash and ten outward square sparks fade over 0.15 seconds.
  The flash originates at the muzzle and matches the projectile's actual firing direction.
- The original projectile sprite and collision capsule remain unchanged; a restrained purple glow
  pulses behind it and a 0.14-second pixel wake fades in world space. When the projectile hits,
  the remaining wake fades independently. Speed and damage are unchanged.
- Stunned, dead and not-yet-entered Railgunners produce neither shots, flash nor recoil.

Run the dedicated integration coverage:

```sh
godot --headless --path . res://tests/test_runner.tscn -- res://tests/railgunner_effects_test.gd
```

Manually check the effect during actual shots and at different display frame rates.

## Mine void explosions

- Armed mines keep their original 10 HP, glow, collision, contact detonation,
  and projectile damage response. Only armed mines are pulled by a deployed
  gravity well; detonated mines do not receive gravity-well force.
- Enemy ships whose centers enter the active blast take two hull damage once per mine. The existing 304.56 px blast radius is marked by a stepped violet danger rim.
  A brief 0.22-second flash and outward shock ring precede a dark singularity,
  spinning fractured purple rings, and inward square particles. The shared
  screen-space lens bends the rendered battlefield radially and tangentially,
  with stepped displacement and restrained channel separation. Lens strength
  increases during collapse while its affected area tracks the shrinking radius.
  The danger outline and cursor preview draw above the lens for readability.
- The shared world pass selects at most eight large/nearby active lenses; all
  additional explosions still draw their original hazard art. It shades only the
  union of selected bounds when there is no shake and is hidden when inactive.
  Overlapping displacement is capped. Detonation applies up to 10 px of
  visual-only shake for 0.24 s, falling off within 600 px of the player.
  Only the strongest shake applies. The HUD and physical canvas transform,
  input positions, ship movement and collision remain unchanged.
- The collision stays full-sized for 1 second, contracts linearly for 0.97 s,
  then disables. One tween drives the collision and visual radius together.
  The remaining ember fades over 0.4 s before the mine is freed. The original
  player one-hit limit, damage, body momentum, and total lifetime are unchanged.
- The integration test checks real rigid-body movement during the field,
  exclusion of outside/detonated mines, actual player hits, and matching
  collision and visual radius through the original timing. The void lens test
  checks the single shared pass, screen-radius data, proximity/age shake,
  HUD and input isolation, overlapping lens cap, and cleanup. Review the actual
  screen-warp appearance and performance in a rendered gameplay session.

```sh
godot --headless --path . res://tests/test_runner.tscn -- res://tests/mine_effects_test.gd
godot --headless --path . res://tests/test_runner.tscn -- res://tests/void_lens_test.gd
```

## Automated geometry tests

Run in Godot from the repository root:

```sh
godot --headless --path . --script res://tests/enemy_tactics_test.gd
```

The test script checks front/back position, closer-than-tank rejection, lateral rejection, zero-distance guards, stable formation lanes, pursuit prediction, ranged approach/retreat geometry, smooth frame-rate-independent rotation, and tank pursuit while defending.

Run the tank/support and Speed-pincer assignment tests as well, including the freed-support reference regression:

```sh
godot --headless --path . --script res://tests/enemy_squad_manager_test.gd
```

## In-game checks

- Hold Fire without a projectile being launched (for example, while charging): enemies should not dodge. Fire a projectile that is travelling directly toward an enemy, then release Fire or rotate away: the enemy should still try to dodge the approaching projectile.
- Fire a shot deliberately away from an enemy or let it pass safely to one side: that enemy should not dodge. Test directly approaching and diagonal shots, and a moving target that is already clearing the projectile path.
- Test the large wave projectile: its broad hitbox should lead to dodging at greater sideways offsets than a default bullet. Confirm laser bullets are evaluated from their actual trajectory and shape.
- Test a tank while firing each weapon: default and wave projectiles should not trigger evasive movement; only an incoming large laser should. Switch weapon modes while either shot is in flight to verify behavior follows each bullet's captured mode, not the selected weapon. Other enemy types should evade any incoming projectile predicted to collide.
- Fire a basic bullet and a charged wave at an active tank shield from multiple angles: the default bullet disappears; only the contacted wave sections disappear. Neither damages the shield or tank. Check surviving sections damage enemies outside the gap only. Confirm the tank shield only loses HP from the large laser. Test a fast-moving or rotating tank.
- Speed enemies should move noticeably faster (+12.5% to base speed) while still turning smoothly and preserving their intercept behavior.
- Spawn **four** Speed enemies on-screen: they should pursue independently. Spawn a **fifth**: the two balanced wings should begin staging at the top/bottom edges, with ships spreading into separate lanes. After both wings have enough ships positioned, they should attack the player's position from above and below. Check moving player, different resolutions, and player dodging.
- Kill Speed enemies during staging or attack until only four are visible: the pincer must cancel and remaining ships should return to normal interception. Try repeatedly adding new Speed ships to ensure flank roles remain balanced and stable.
- Spawn two tanks defending a support, destroy the support, and let the squad manager run for several seconds: the previous-partner reference must be checked safely, and surviving tanks must resume chasing the player without a freed-object cast error.

1. Spawn one tank ahead of a basic enemy and line them up with the player. The basic should follow behind the tank, with other basic enemies in different lanes.
2. Move the player around or dash past the basic so the basic is closer than the tank. It should immediately chase the player rather than backtracking to the tank.
3. Put a tank far to one side. Enemies outside the shield lane should ignore it and continue their normal behavior.
4. Spawn two tanks and one nearby support. Exactly one tank should protect that support; the other keeps chasing the player. Add a second support and verify both tanks can take one distinct partner each. Confirm they do not continuously swap assignments.
5. Destroy the covering tank, break its shield with the large laser, or stun it
   with the wave pulse. Dependents should immediately return to normal behavior.
6. Add a wounded tank near a support ship. The support should move into healing
   distance without repeatedly circling the player in melee range. Confirm the
   field expands for any injured in-range ally, including other supports.
   Confirm independent 1 HP/s stacking, maximum HP capping, and a 3 s idle
   delay that resets on renewed demand. Stun or destroy one provider mid-heal:
   only its contribution stops, and stun retracts its field immediately.
   Recovery must evaluate demand again.
7. Move in a straight line across a speed enemy's view: it should lead your movement, physically face its new travel direction, and curve around smoothly. Compare turning at close and far distances and at 30/60/120 FPS.
8. Approach a railgun ship and then retreat. It should back away when close and advance when far.
   Strafe across its view to verify the hull turns toward the predicted target, and observe the
   projectile, muzzle flash and recoil all following its visible barrel without a firing snap.
9. Approach an ORB: it should continue its own patrol and disperse mines across the arena; only one assigned Tank may escort it.
10. Test tank defense: the tank must keep progressing toward the player while biasing toward its assigned support. Test with high enemy counts and at 30/60/120 FPS. Verify no stuttering or new crashes and that damage, waves, projectiles, tank shields, and support auras still work.

11. Observe all six enemy types from rest, during a reversal, and as their AI
    target becomes stationary: velocity should accelerate/decelerate and drift
    like the player. Verify railgun entry/retreat, formation staging, pursuit,
    evasive steering and mine attack slowdown remain effective.

## Limits

The AI is deterministic steering, not a navigation-mesh/pathfinding system. It doesn't route around arbitrary static obstacles and doesn't change projectile damage. The values are initial gameplay tuning parameters; validate visually before merging.

## Health bar and Harvester bubble visuals

- Enemy hull and armed mine HP bars ease toward actual HP on damage and healing
  (roughly 0.2 s to settle), using one continuously retargeted display fraction.
  Existing visibility and fade timers remain intact. Enhancement and expiry change
  maximum and actual HP immediately while retaining the displayed fill fraction.
  Death, mine detonation and all other health-dependent mechanics remain immediate.
- The Harvester's pickup shield is fully protective as its 0.20 s pixel assembly
  plays. Its purple damage-only HP indicator uses the same easing. On break, a
  detached 0.32 s outward shatter plays; interruption and absorption instead
  produce a 0.20 s inward retraction. Gameplay ownership and release cooldown
  are unchanged; the effects cannot block a projectile or pickup.
- Run `tests/health_bubble_visuals_test.gd` through the headless test runner to
  verify display retargeting, healing, enhancement, immediate lethal damage,
  protection during formation, and detached effect lifetime and direction.
