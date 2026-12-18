# Harvester — sandbox introduction

The Harvester uses the approved narrow Relay silhouette, triangular storage cells,
and two short forward collector prongs. Its hard-edged pixel sprite is authored
in code to allow each cell and prong to animate independently. It is registered
in the Combat Sandbox enemy selector; the 50 campaign rosters are unchanged until
a campaign debut and balance are chosen.

## Initial tuning

- Hull: 60 HP; speed: 27 px/s (slightly above the support ship's range).
- Score: 30; credits: 45; threat budget: 10.
- Harvesting radius: 500 px. A single existing live energy pickup is claimed at a
  time, frozen inside a 10 HP purple bubble, and drawn toward the stationary
  Harvester at 105 px/s. The tether shows its source and direction.
- All projectile types can break the bubble. The pickup cannot be collected by the
  player or another Harvester while reserved. Destroying the bubble or stunning,
  destroying, or clearing its owner releases the pickup and resumes its timer.
- Each successful absorption illuminates one cell. The prongs open when pulling,
  close on absorption, and pulse purple during a 1.5-second laser warning.
- With three cells and at least 25% hull, the Harvester charges a straight purple
  beam, expends all three, recoils once (120 px/s) and fires for five seconds.
  Heading is locked while firing. The 24 px beam collision matches its footprint;
  it deals 2 HP per 0.25 seconds through normal shield/hull damage handling.
- Below 25% hull, the Harvester instead keeps its distance and prioritizes
  collection. Three cells are consumed to enhance the highest-threat living
  non-Harvester ally (max HP breaks threat ties). No enhancement stacks.

## Enhancements

All enhanced allies have 1.5x max health and 1.3x actual movement speed.
Current HP percentage is preserved when the max changes. Enhanced allies are
marked by a violet ring.

- Basic/Speed: the common stat changes last ten seconds.
- Support: ten seconds, 1.5x support-field radius and healing rate.
- Tank: ten seconds, 1.5x shield capacity (restored on activation), and a
  145 px forward semicircle matching its collision polygon; rear hull exposed.
  Stun still retracts the shield and the usual recovery delay applies.
- Railgunner: two consecutive shots at 1.5x projectile speed, with a 0.6 s
  initial delay and 0.65 s interval, then normal timing and stats resume.
- Mineship: five consecutive mine deployments with a 0.7 s initial delay
  and 0.5 s interval, then normal timing and stats resume.
- Stunning a burst-enhanced ship delays its remaining attacks; timed boosts
  still expire at ten seconds. No other enemy behavior is changed.

## Verification

`tests/harvester_test.gd` exercises the real sandbox, claims, player pickup
guard, shield damage, three-cell capacity, laser duration/rotation, threshold,
enhancement selection, shield geometry, nonstacking expiry and special bursts.
Use the Combat Sandbox to tune the Harvester before introducing it to a wave.
