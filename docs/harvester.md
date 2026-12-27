# Harvester — campaign introduction

The Harvester uses the approved narrow Relay silhouette, triangular storage cells,
and two short forward collector prongs. Its hard-edged pixel sprite is authored
in code to allow each cell and prong to animate independently. It is registered
in the Combat Sandbox enemy selector and appears in the campaign from wave 30.
Later waves contain up to three Harvesters; each replaces 10 threat points of
ordinary ships without altering the existing difficulty curve or reinforcement cap.
See [wave_campaign.md](wave_campaign.md) for exact rosters.

## Initial tuning

- Hull: 200 HP; fixed speed: 23 px/s.
- Score: 30; credits: 45; threat budget: 10.
- Screen entry: steer into a 64 px inset of the visible playfield at the normal
  movement speed before beginning a capture, laser charge or enhancement.
  If displaced outside during uncommitted alignment or charging, return to seeking
  without consuming cells. Committed pulls and active beams finish normally.
- Harvesting radius: 1,000 px. The Harvester tracks one unreserved live pickup while
  coasting and turning. The player and other Harvesters can still claim it until
  alignment; moving out of range or losing it cancels the attempt. Within three
  degrees of the target it finishes turning, claims and freezes the pickup in a
  10 HP purple bubble, and draws it in at 75 px/s. The bubble uses a pixelated
  tank-shield palette, and a stepped purple tether animates toward the Harvester.
  The shield assembles around the pickup over 0.20 s; the full-size collider and
  pickup reservation are active immediately. A compact purple HP bar appears
  when the shield is damaged and smoothly follows its actual remaining HP.
- All projectile types can break the bubble. The pickup cannot be collected by the
  player or another Harvester while reserved. Destroying the bubble or stunning,
  destroying, or clearing its owner releases the pickup and resumes its timer.
  Projectile destruction of a bubble starts a three-second owner-wide harvesting
  cooldown immediately. The player can collect the released pickup during it.
  A projectile break scatters fading shield pixels outward over 0.32 s. A stun,
  owner death or successful absorption retracts the shield inward over 0.20 s.
  Both effects are detached, non-colliding visuals; neither delays the pickup's
  availability or consumption.
- Each successful absorption illuminates one cell. The prongs open when pulling,
  close on absorption, and pulse purple during a 3.5-second laser warning. A growing pixel-art energy ball
  and inward purple particles form near the muzzle while turn response gradually
  decreases to zero.
- With three cells and at least 50% hull, the Harvester charges a straight purple
  beam, expends all three, recoils initially (120 px/s) and fires for five seconds.
  No continuous recoil thrust is applied. Heading is locked; subtle axial
  vibration occurs only during firing. The centered muzzle is
  shared by the charging orb, bright pixel beam, and 24 px collision rectangle.
  Dropping below 50% hull immediately cancels the beam without refunding cells.
  Contact immediately breaks an active player shield without hull spillover;
  subsequent unshielded hits deal 5 HP every 0.25 s. First unshielded contact
  deals hull damage immediately, but rapid re-entry cannot bypass the tick interval.
  Contact immediately reduces normal movement speed by 40%, does not stack across
  beams, and recovers over 0.25 s after leaving all beams. Dash speed is unaffected.
- All enemies use the player's live glide acceleration for zero-thrust coasting,
  including stunned movement and the Harvester's stationary attack states.
- Below 50% hull, the Harvester retreats within 350 px, coasts and prioritizes
  harvesting at 350–500 px, and approaches beyond 500 px. It stays within a
  64 px inset of the visible playfield (smaller for tiny viewports), choosing
  lateral retreat routes near edges. Offscreen phase transitions steer back
  without teleportation. Fresh pulls begin in-range when possible, but committed
  alignment/collection and full-cell enhancements still complete normally.
  Three cells are consumed to enhance a living, unenhanced
  non-Harvester ally. Priority is threat value times missing hull fraction;
  ties favor higher threat then maximum HP. If all allies are healthy,
  this picks the strongest. No enhancement stacks.

## Enhancements

All enhanced allies have 1.5x max health and 1.3x actual movement speed.
Activation restores hull health to the new increased maximum. Expiry preserves
the current HP percentage when the original maximum is restored. Enhanced allies are
marked by outward-drifting purple pixel particles that stop emitting at expiry.

- Basic/Speed: the common stat changes last fifteen seconds.
- Support: fifteen seconds, 1.5x support-field radius and 5 HP every 0.75 s
  per covered ally. The radius eases up and back over 0.75 s, with healing
  coverage following the visible field. Ordinary support remains 1 HP/s.
- Tank: fifteen seconds, 1.5x shield capacity (restored on activation), and a
  hollow gradient pixel arc, 380 px across and 150 px forward. The ordinary
  shield retracts over 0.75 s before the new arc sweeps from its final-radius
  forward midpoint toward both outer ends over 0.75 s; expiry reverses the
  sequence. Pixel rows retain their final size and positions throughout, with
  matching collision geometry and an original dark-purple/lavender inward fade.
  The original shield is disabled during its swap animation. The enhanced arc is indestructible during the boost;
  stun still suppresses collision immediately, and attacks through the exposed
  opening can damage hull HP. On expiry the original shield is breakable again.
- Railgunner: three consecutive shots at 1.5x projectile speed, with a 0.6 s
  initial delay and 0.65 s interval, then normal timing and stats resume.
- Mineship: five consecutive mine deployments with a 0.7 s initial delay
  and 0.5 s interval, then normal timing and stats resume.
- Stunning a burst-enhanced ship delays its remaining attacks; timed boosts
  still expire at fifteen seconds. No other enemy behavior is changed.

## Shared laser visuals

The Harvester and player Mode 3 continuous laser reuse the same forward-streaming
3 px particles with their respective purple and blue palettes. The player's
original muzzle, beam layers, damage and projectile collision shapes are unchanged.

## Projectile avoidance performance

A per-physics-pass geometry snapshot and conservative spatial grid reject shots
that cannot approach enemies within the original 0.70 s prediction horizon.
Remaining candidates use the original projected widths and dodge response.
No weapon hitboxes, collision rules, prediction horizon or enemy speed are changed.
The crowd regression compares all selected dodges against an exhaustive reference,
including a scene with 250 enemies and 45 default projectiles. Diagnostic timings
are measured locally, not asserted as a fixed frame-rate requirement.

## Verification

`tests/harvester_test.gd` exercises the real sandbox, claims, player pickup
guard, shield damage, three-cell capacity, laser duration/rotation, threshold and mid-beam interruption, collection cooldown/range/speed,
beam entry damage and shield break, nonstacking mobility recovery, firing recoil/alignment,
pre-claim alignment and race handling, threat-weighted enhancement selection, full healing,
unbreakable shield geometry and counterplay, particle lifecycle, nonstacking expiry
and actual three-shot railgun/five-mine bursts. The laser visual suite also checks
the shared blue particle overlay and unchanged projectile collision.
Screen-entry tests exercise a nearby unclaimed pickup and a loaded ship at the
right-edge entry, and three concurrent claims verify independence and recovery.
Campaign integration checks the exact Harvester roster, actual ship creation,
wave completion and final victory. Use the Combat Sandbox and live campaign
playtests to tune the resource-denial balance.
