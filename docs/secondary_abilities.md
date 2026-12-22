# Mode-specific secondary abilities

In default and laser modes, right-click toggles the equipped weapon between
primary and alternate mode. Releasing right-click does not exit alternate mode.
Successfully executing dash or gravity anchor returns to primary fire. Hold left-click to charge and release left-click to
execute the alternate; right-click again while holding left-click to cancel.
In wave mode, right-click activates the repulsion/stun pulse immediately without
changing primary firing. Space is not a combat input.
The gameplay pointer is a 27-pixel blue-white crosshair with a bright
center and dark contrasting outline. Four blue pixel markers in its diagonal
gaps identify alternate mode; they disappear on successful activation while
the independent cooldown ring remains visible; the aim point
and size remain identical. Normal menu and paused-game pointers are restored.
Charged abilities draw a blue circular charge meter around the
crosshair and a dashed line to the projected endpoint. The gravity anchor
also previews its field radius. On release, the same ring becomes a muted
slate-blue cooldown indicator, refilling from empty until the selected
ability is ready. Wave repulsion uses the same recovery ring on activation.
Switching modes selects that mode's actual independent cooldown rather than
resetting progress. No additional permanent health-style bar is introduced.

| Mode | Secondary | Input | Charge | Activation cost | Independent cooldown |
|---|---|---|---|---|---|
| 1 — Default | Dash | Toggle, then hold/release left-click or tap | 0.8 s to full; 3 s hold | 2 | 3 s |
| 2 — Wave | Repulsion/stun pulse | Right-click | Immediate | 10 | 8 s |
| 3 — Laser | Gravity anchor | Toggle, then hold/release left-click or tap | 0.8 s to full; 5 s hold | 15 + 35% heat | 12 s |

Primary firing and charged alternate mode are mutually exclusive. Toggling
interrupts an unfinished charge and requires a fresh left-click to attack again.
Switching between default and laser retains alternate selection; entering wave
mode returns to primary selection. The wave pulse can be used while left-click
is held, without interrupting the primary shot. Weapon switching
is blocked while charging, dashing or undergoing the existing primary-fire and
shield-animation restrictions. A tap before the next physics tick still uses
the minimum range. Full charge caps the distance. Dash auto-launches after three seconds at full charge
(3.8 seconds total); gravity anchor auto-launches after five seconds (5.8 seconds total).
Both require the usual activation resources. Pulse and anchor show the existing
low-energy warning when unaffordable. Energy is deducted only on successful
activation; cancelled charges and rejected attacks consume nothing.
While charging dash or gravity anchor, movement and residual drift stop
immediately; aiming remains available. Moving resumes after cancellation or
anchor launch, or follows the committed dash on dash release. The instant wave
pulse and idle alternate mode do not restrict movement.
Toggling back to primary mode before releasing left-click, pausing or losing window
focus cancels unfinished charges without spending energy or starting cooldown.
Pause and focus loss also return to primary mode. No held input triggers
automatically on return.

## Default dash

- Range: 150–500 px, linearly interpolated by charge.
- Speed: 900 px/s. Full-charge travel lasts about 0.56 seconds.
- Cost: 2 energy on successful release or timeout.
- The tucked artwork, glow and charged blades shake progressively during the hold.
  The shake is visual only and resets on activation or cancellation.
- Shield retracts during charge and dash; it returns on completion or
  cancellation if configured and not otherwise disabled.
- Travel direction is fixed on release; the ship can continue to aim.
- Existing health/damage and playfield bounds remain. No invulnerability.
- Dash mobility is always available, regardless of shop flags.
- During charging and committed travel, the default sprite switches to a compact
  form using the original artwork. Both lateral arms tuck inward by three native
  art pixels without rotating; the center and collision polygon stay unchanged.
  Normal artwork returns on cancellation, completion or death.

### Optional energy blades

- Separate equipment unlock: `Shopcontrol.bought_blades` starts false
  and on run reset. Purchase the blades in the Equipment tab.
- Two stepped blue triangular blades follow the angled nose of the tucked ship
  and flare outward toward its sides. Charge increases both forward length
  and lateral reach, creating a compact arrowhead silhouette. Both blades
  together cover about one third of the visible original ship area at full
  charge. The stepped gradient uses the authored player/laser blues, from
  a muted dark root to a bright cutting edge, with no additional glow.
- Only actual dash travel strikes enemies; swept collision follows the current
  ship-facing blade geometry and covers fast travel between physics ticks.
- Each enemy can take 6 base damage once per dash; blade damage is upgradeable. Active tank shields fully block
  blade damage without losing shield HP; a stunned tank's exposed hull can
  be hit. Normal contact damage and player vulnerability remain unchanged.
  The existing enemy hit effects and kill rewards apply.
- Blades disappear after cancellation, dash completion or death. Without the
  upgrade the dash has identical range, speed, cost and cooldown but no blade
  art or attack.

## Wave repulsion and stun pulse (initial tuning)

- Radius: 325 px around the player at activation.
- Outward impulse: 550 px/s, decaying at 1400 px/s².
- Independent cooldown: 8 s; 10 energy per successful activation, no direct damage.
- A single right-click applies the pulse; the expanding blue ring reaches
  325 px before fading. Living enemies within range are stunned for
  `1 + 2 * (1 - distance / 325)^2` seconds, measuring distance before knockback.
  Base duration falls quadratically from 3 s at the center to 1 s at the edge
  (1.5 s at 162.5 px). Multiply by hull size: Basic 0.75×, Speed/Support 1×,
  Mineship 1.5×, Tank/Railgun 2×. Heavy-enemy knockback resistance is unchanged, including the
  existing displacement immunity of entering railguns.
- Stun disables thrust, aiming, dodge, contact attacks, healing, railgun
  shots and mine deployment. Existing velocity is preserved and decays
  using the player's 1.5/s glide response until recovery or near-rest.
  External displacement (pulse knockback and gravity) still applies.
- Tank shields retract using the existing animation, with immediate defense
  and collision suppression. Stored shield HP is preserved; broken shields
  still require their original regeneration. Shields remain down for two seconds
  after stun ends, restarting the delay after another stun. Attacks can hit exposed hulls.
- Railgun and mine attack timers pause. A pending mine windup is cancelled
  and cannot deploy late. Existing bullets and mines remain active.
- Yellow pixel sparks use the railgun warning colour and fade toward gold in
  world space. Emission ends on recovery; no new glow.
- Recovery ramps turning responsiveness in over 0.55 s using smoothstep,
  then retains the normal exponential, shortest-angle aim smoothing.
  Speed ships retain their normal flight-facing behavior.

### Support field activation

- The original support detection radius (approximately 324 px) remains unchanged.
  Any living ally whose center is inside that radius and below maximum hull HP,
  including another support, triggers deployment. Current positions are checked
  directly rather than relying on delayed physics overlaps. The provider cannot heal itself.
- The original artwork expands/retracts with its 0.25 s eased transition.
  Each fully deployed field independently accrues 1 HP/s for every injured ally
  in range. Two, three and four overlapping fields contribute 2, 3 and 4 HP/s.
  Whole HP are awarded as earned, capped at the ally's maximum HP.
- Once no overlapping ally needs healing, the field remains active for 3 s
  before retracting. Renewed demand resets the countdown to 3 s and reverses
  any ongoing retraction smoothly from its current scale.
- Stun immediately retracts the field and stops that provider's healing;
  destruction also removes only that provider's contribution. Leaving range,
  full health or suppression discards that provider's unearned fractional HP.
  Detection continues while retracted; recovery requires actual demand.

## Laser gravity anchor

- Throw range: 80–500 px, linearly interpolated by charge.
- Nominal throw timing: center-to-target distance divided by 850 px/s.
  The visible ball launches from the muzzle, rapidly accelerates for the first
  15% of flight, then decelerates to a stop at the exact previewed point.
  Range and travel duration remain unchanged.
- Attraction radius: 200 px; field duration: 4 s after landing.
- Pull speed: up to 340 px/s, reduced near the center.
- Cooldown: 12 s from launch; at most one active or travelling anchor.
- Cost: 15 energy per successful launch, without direct damage. Each launch adds
  35% of maximum laser heat and a 135 px/s recoil opposite actual flight direction.
  Insufficient energy denies charging and is checked again on release. Insufficient
  heat capacity or active thermal lockout denies the throw without any energy,
  cooldown or recoil cost. Reaching capacity exactly triggers lockout.
- Tank, railgun and mine ships receive 45% of the normal displacement;
  railguns entering the arena are unaffected until they arrive.
- Deployed, armed mines inside the 200 px field are attracted as rigid bodies.
  Velocity-feedback force (6/s response, up to 340 px/s target speed) accelerates them
  smoothly and brakes near the center. The mine's original contact/projectile
  detonation conditions, HP, and ordinary momentum remain intact. Detonated
  mines and the launch/collapse visual phases receive no attraction.
- The field is independent of weapon selection once deployed.
- Charge affects placement, not attraction strength, radius or duration.
- Shield retracts during gravity charge and cannot reactivate through idle
  laser logic or regeneration. Launch/cancellation restores it when configured,
  nonempty and not blocked by thermal lockout or shield recovery.
- Passive cooling is free, even at zero energy; cooling and primary laser heat
  rates are unchanged. Reaching maximum heat from either attack disables the shield. When heat reaches zero, weapons become
  available immediately, while the shield remains offline for 1.5 more seconds.
  Normal movement is unaffected by lockout; mode switches and regeneration
  cannot bypass the shield delay.

### Gravity visuals

- Charging animates a small pixelated energy ball just ahead of the muzzle.
  The ball grows with charge; ship art and ball shake increasingly during charge
  and the five-second maximum hold. Shake never displaces the muzzle, hitbox or aim.
- On release the same-looking ball and its animation phase carry into flight,
  leaving a square blue particle trail in world space until landing.
- The deployed ball has an unstable pixel shell around a dark core. Three
  repeating broken pixel rings contract inward from the field boundary, with
  independently staggered pixels spiralling inward and fading to zero.
- A faint pixel boundary marks the exact active attraction radius. There is no
  filled smooth circle or additional intense glow.
- Exactly four seconds after arrival, attraction ends. A separate 0.32-second
  purely visual implosion rapidly shrinks and fades the remaining rings and core
  into a single point before removal.
- Cancelled charges hide the muzzle ball and preview without launching.

## Verification

From the repository root, run each test using the shared runner:

```sh
godot --headless --path . res://tests/test_runner.tscn -- res://tests/player_controls_test.gd
godot --headless --path . res://tests/test_runner.tscn -- res://tests/dash_blades_test.gd
godot --headless --path . res://tests/test_runner.tscn -- res://tests/stun_pulse_test.gd
```

Automated tests exercise the input map, actual viewport dispatch, HUD
isolation, charge caps, tap range, predicted travel, complete movement lock
and recovery during charged abilities, shield suppression and recovery,
alternate cursor markers, cooldown refill, cancellation, matching muzzle/flight
visual state, eased flight timing, inward and fading pulse math, attraction
expiration before the visual collapse, enemy pull/repulsion resistance and
activation costs, zero-cost cooling, and thermal lockout. Blade tests also verify
tucked-sprite pixel alignment and restoration, compact arrowhead area and gradient,
resized swept hits, one hit
per enemy per dash, shield blocking, lethal damage and mobility with blades
locked. Stun tests cover all enemy types, preserved knockback and range,
suppressed shield and stale collider handling, attack cancellation and
resumption, yellow spark settings, nonlinear turning, contact attack
suppression, support field demand/transition and healing timer suspension.

Manual playtest: check primary/alternate crosshair visibility on the arena
background, ring alignment at different resolutions, charge/cooldown contrast, visible
muzzle animation, launch acceleration and final landing, inward ring/pixel
readability, collapse, the tucked arm and blade silhouette, shield/field
retraction and recovery, yellow sparks, eased enemy turning and provisional
tuning.
