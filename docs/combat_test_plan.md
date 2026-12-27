# Combat refactor – verification checklist

These gameplay changes are based on the folder-reorganization branch, **not** the original `main` branch. This checklist requires running the project in Godot; only static checks were possible when preparing the change.

## Movement (run at 30, 60, and 120+ rendered FPS)
- Hold W/S to move forward/backward and A/D to strafe relative to the cursor. The player should have the same travel speed at different frame rates.
- Click right-click to toggle alternate mode, then hold/release left-click in default mode: a 150–500 px cursor-directed dash, costing 2 energy, with a 3-second cooldown. After 0.8 seconds of charge, hold for three more seconds to auto-dash.
- Verify the player traverses the projected distance, retracts the shield while charging/dashing, and remains within the viewport.
- Verify wave repulsion/stun and laser gravity anchor are mode-specific, non-damaging secondaries (see [secondary abilities](secondary_abilities.md)).

## Shooting (left click; wheel or 1, 2, 3 select modes)
- Default weapon: one shot per click (0.5 s minimum stock interval). Automatic fire allows
  repeat shots with the button held after purchase. Energy decreases once per projectile.
- At the gun's range limit, the shot loses collision immediately and fades into blue pixels.
  Shots already offscreen still clean up immediately.
- Wave weapon: charge-up takes roughly 0.7 seconds, then shoots; releasing Fire resets the charge.
- Laser weapon: 1.25-second charge, heat on successful shots, and cooling at 1 unit/second when not firing (including while overheated or in other modes). Maximum heat locks firing until fully cooled.
- Switching modes after firing must not change a projectile already in flight.
- At different render frame rates, shooting/cooldown behavior should remain consistent because combat updates run in physics ticks.

## Damage and collisions
- Hull hits reduce normal movement to 60% for 0.3 seconds; repeat hits refresh the
  duration instead of stacking the slowdown. Shield damage alone does not reduce thrust.
  An active Harvester beam retains its separate contact penalty; the two 40% penalties
  do not multiply. The committed Dash retains its normal speed.
- SPEAR impacts add a 180 px/s world-space knockback component in the projectile's
  travel direction, decaying at 600 px/s². It adds to existing glide on shield or hull
  contact, and never replaces movement input, aim or a committed dash.
- Player shield recharge delay and five-point regeneration intervals are both 20 seconds
  before upgrades. A broken Tank shield restores after 18 seconds. Existing saved timer
  remainders and Harvester enhancement/stun mechanics retain their original behavior.
- Tanks fire two parallel purple Ion Blaster projectiles simultaneously every eight
  seconds of active, visible, unstunned combat, one from each cockpit antenna.
  Each deals 3 base damage on contact; Hard's normal damage multiplier applies.
  Verify a purple 105 ms Ion Blaster muzzle flash at each antenna, with forward
  sparks, and a combined 54 px/s backward recoil added to existing glide. No warning.
- ORB mines deal 2 hull damage to each enemy whose center enters the active blast,
  including shielded Tanks. Each enemy is damaged only once per explosion. Allied damage
  does not add to the player's damage-dealt statistic, but defeats still clear wave slots
  and award the existing rewards.
- A default projectile affects a given enemy at most once and starts with one hit (additional distinct hits can be purchased); a wave projectile can pierce up to ten.
- The tank shield must **fully absorb** default shots (with one fading blue impact burst) and remove only wave strips overlapping the shield. Surviving wave strips continue piercing, removed strips cannot deal damage, and neither tank health nor shield HP decreases. Only mode 3 laser shots reduce shield HP; hull damage resumes after the shield breaks. Test hits from left, right, angled positions, multiple projectiles in one tick, and during regen.
- Wave/laser projectile collision shapes must use their authored offsets/rotation/scale. Check that the visible effects and collision shapes overlap.
- The tank also checks the swept centerline of fast projectiles between physics ticks, including the outer shield sensor (layer 10) and the hull (layer 2), in addition to body-entered events. Test high laser speed and default hits while the tank is moving. Wave uses swept strip collision derived from its visible crest; test partial and full absorption, angles, and enemies behind the gap.
- Multiple bullets hitting an enemy on the same physics tick must not award money/score/kill count more than once.
- Enemies stop at zero HP. Player shield and HP do not become negative. Player death pauses the scene exactly once.
- Active shields absorb railgun shots, even if broken. A surviving shield produces a strong violet
  pixel fan, brief flash, expanding ripple, and capped world-only shake; a break intensifies it.
  Without an active shield, the railgun continues through the hull, damaging once and emitting
  directional violet/metallic debris on the exit side. Check off-center and repeated contacts.
- All player shield hits scale their impact intensity by damage; ordinary enemy contact is subtle.
  Tank and Harvester shields also emit impact effects, without changing their protection rules.
  Standard hull shots emit blue/metallic debris and retain their original damage and pierce.
- Destroyed ships immediately stop gameplay, award kills/credits once, and leave a detached
  four- or five-piece wreck using the actual sprite frame (including the procedural Harvester).
  An energy core flash leads into a mini explosion. Jagged fracture masks use native sprite
  pixels with no repeated or lost opaque cells; each piece rotates around its own mass centroid.
  Core-facing force, local inertia and piece mass determine spin and launch speed. A bounded
  cache varies fractures for repeated sprites; fragments inherit last movement momentum and fade
  over 1.2 seconds. Effects do not collide or cause damage.
- Sustained player laser impacts build local blue-white heating, square sparks, and artwork-only
  vibration on hulls; shields create violet ripples and keep the amplified shield-breaking burst.
  Each target uses a single refreshed contact with a bounded spark pool and short decay. Overlap
  contacts use collider geometry to approximate the hit location when no swept point is supplied.
  A lethal laser hit produces a stronger core breakup. Check both shield and hull against the
  unmodified laser beam, damage, heat, energy consumption and movement; inspect in crowded waves.
- Fatal campaign damage stops simulation immediately; only the player destruction presentation
  animates through the pause before the result overlay. Sandbox death does not pause; resetting
  the ship cancels its old wreck and restores the artwork. Test the actual tucked dash sprite.
- Run `tests/combat_impact_test.gd`, `tests/railgunner_effects_test.gd`, and
  `tests/projectile_effects_test.gd`. Verify the flash/core locations and relative intensity
  visually in the sandbox, including crowded battles. Cosmetic impacts and wrecks have bounded
  active counts to avoid unbounded work.
- Check the violet muzzle flash and single backward recoil on each enemy railgun shot.
  At any corner of the expanded movement box, SPEAR recoil may leave the box but must
  retain at least half of its opaque hull area; normal movement must glide back without
  snapping. The same physical hull limit applies to all seven enemies, including Tank
  recoil, gravity, repulsion, stun drift and Harvester movement. Beveled corners prevent
  combined clipping at perpendicular edges; offscreen reinforcements enter continuously.
  Run `python tests/check_enemy_hull_visibility.py` (NumPy and Pillow) to certify the
  margins against every authored frame and rotation, including cosmetic hull shake.
- Mines can be destroyed with projectiles; an explosion damages the player at most once; explosions finish and despawn.
- Check that health bars appear on hits, hold for about five seconds, then fade smoothly.
- Support-area healing must not hang the game when the target is already at full health.
- The support aura's radius and appearance are 1.3× larger, and transparency is increased to alpha 0.2.

## Spawning
- All enemy spawn positions should be on the right of the game screen (x = 1775), y = 0 through 904; no spawns on other sides.
- In wave mode, verify each type spawns the number specified in `data/waves/waveinfo.txt`; selection should never pick an already-exhausted type.
- With `Wavecontrol.test_enable = true` (the existing repository default), wave progression is disabled and test enemies spawn. Set to `false` when testing normal wave progression.
- Check test spawning does not mix enemy type, sprite, collision, HP, or speed.

## Notes
- Starter energy is unchanged. New runs begin with the default gun and dash; finite projectile range, equipment purchases and upgrades are defined in the shop progression catalogue.
- Projectile damage remains 1 per collision target; the new `register_hit(target)` method centralizes pierce tracking.
- CCD ray mode is enabled on player and enemy rigidbody projectiles, but high-speed Area2D intersections still need visual/runtime testing.
- The separately noted incomplete terminal addon in the reorganized branch is outside the combat refactor.
