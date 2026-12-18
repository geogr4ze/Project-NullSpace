# Harvester — sandbox introduction

The Harvester uses the approved narrow Relay silhouette, triangular storage cells,
and two short forward collector prongs. Its hard-edged pixel sprite is authored
in code to allow each cell and prong to animate independently. It is registered
in the Combat Sandbox enemy selector; the 50 campaign rosters are unchanged until
a campaign debut and balance are chosen.

## Initial tuning

- Hull: 90 HP; fixed speed: 23 px/s.
- Score: 30; credits: 45; threat budget: 10.
- Harvesting radius: 750 px. A single existing live energy pickup is claimed at a
  time, frozen inside a 10 HP purple bubble, and drawn toward the coasting-to-rest
  Harvester at 75 px/s. The bubble uses a pixelated tank-shield palette, and
  a stepped purple tether animates toward the Harvester.
- All projectile types can break the bubble. The pickup cannot be collected by the
  player or another Harvester while reserved. Destroying the bubble or stunning,
  destroying, or clearing its owner releases the pickup and resumes its timer.
  Projectile destruction of a bubble starts a three-second owner-wide harvesting
  cooldown immediately. The player can collect the released pickup during it.
- Each successful absorption illuminates one cell. The prongs open when pulling,
  close on absorption, and pulse purple during a 3.5-second laser warning. A growing pixel-art energy ball
  and inward purple particles form near the muzzle while turn response gradually
  decreases to zero.
- With three cells and at least 25% hull, the Harvester charges a straight purple
  beam, expends all three, recoils initially (120 px/s) and continuously
  drifts backward at 24 px/s while firing for five seconds. Heading is locked;
  subtle axial vibration occurs only during firing. The centered muzzle is
  shared by the charging orb, bright pixel beam, and 24 px collision rectangle.
  Dropping below 25% hull immediately cancels the beam without refunding cells.
  Contact immediately breaks an active player shield without hull spillover;
  subsequent unshielded hits deal 5 HP every 0.25 s. First unshielded contact
  deals hull damage immediately, but rapid re-entry cannot bypass the tick interval.
  Contact immediately reduces normal movement speed by 40%, does not stack across
  beams, and recovers over 0.25 s after leaving all beams. Dash speed is unaffected.
- All enemies use the player's live glide acceleration for zero-thrust coasting,
  including stunned movement and the Harvester's stationary attack states.
- Below 25% hull, the Harvester instead keeps its distance and prioritizes
  collection. Three cells are consumed to enhance the highest-threat living
  non-Harvester ally (max HP breaks threat ties). No enhancement stacks.

## Enhancements

All enhanced allies have 1.5x max health and 1.3x actual movement speed.
Current HP percentage is preserved when the max changes. Enhanced allies are
marked by outward-drifting purple pixel particles that stop emitting at expiry.

- Basic/Speed: the common stat changes last fifteen seconds.
- Support: fifteen seconds, 1.5x support-field radius and 5 HP every 0.75 s
  per covered ally. The radius eases up and back over 0.75 s, with healing
  coverage following the visible field. Ordinary support remains 1 HP/s.
- Tank: fifteen seconds, 1.5x shield capacity (restored on activation), and a
  hollow gradient pixel arc, 380 px across and 150 px forward. The ordinary
  shield retracts over 0.75 s before the new arc grows outward from the center
  over 0.75 s; expiry reverses the sequence. The enhanced collider follows the
  arc throughout growth/retraction; the original shield is disabled during
  its swap animation. Stun and shield break still suppress collision immediately.
- Railgunner: two consecutive shots at 1.5x projectile speed, with a 0.6 s
  initial delay and 0.65 s interval, then normal timing and stats resume.
- Mineship: five consecutive mine deployments with a 0.7 s initial delay
  and 0.5 s interval, then normal timing and stats resume.
- Stunning a burst-enhanced ship delays its remaining attacks; timed boosts
  still expire at fifteen seconds. No other enemy behavior is changed.

## Verification

`tests/harvester_test.gd` exercises the real sandbox, claims, player pickup
guard, shield damage, three-cell capacity, laser duration/rotation, threshold and mid-beam interruption, collection cooldown/range/speed,
beam entry damage and shield break, nonstacking mobility recovery, firing recoil/alignment,
enhancement selection, pixel shield geometry, particle lifecycle, nonstacking expiry and special bursts.
Use the Combat Sandbox to tune the Harvester before introducing it to a wave.
