# Mode-specific secondary abilities

A right-click toggles the currently equipped weapon between primary and alternate
mode. Releasing right-click does not change the selection, and using an ability
does not exit alternate mode. Press Space in alternate mode to activate its
secondary ability. Release Space to fire charged abilities; click right-click
again before releasing Space to cancel and return to primary mode.
The gameplay pointer is a 27-pixel blue-white crosshair with a bright
center and dark contrasting outline. Four blue pixel markers in its diagonal
gaps identify alternate mode, even while idle or cooling down; the aim point
and size remain identical. Normal menu and paused-game pointers are restored.
Charged abilities draw a blue circular charge meter around the
crosshair and a dashed line to the projected endpoint. The gravity anchor
also previews its field radius. On release, the same ring becomes a muted
slate-blue cooldown indicator, refilling from empty until the selected
ability is ready. Wave repulsion uses the same recovery ring on activation.
Switching modes selects that mode's actual independent cooldown rather than
resetting progress. No additional permanent health-style bar is introduced.

| Mode | Secondary | Input | Charge | Independent cooldown |
|---|---|---|---|---|
| 1 — Default | Dash | Hold/release Space or tap | 0.8 s to full | 3 s |
| 2 — Wave | Repulsion pulse | Press Space | Immediate | 8 s |
| 3 — Laser | Gravity anchor | Hold/release Space or tap | 0.8 s to full | 12 s |

Primary firing and alternate mode are mutually exclusive. Right-click interrupts a
primary charge; after toggling back, a fresh left-click is required to fire again.
A cancelled secondary requires a fresh Space press in alternate mode. Right-click
alone never fires an ability. The alternate selection follows the equipped weapon
when it changes. Weapon switching
is blocked while charging, dashing or undergoing the existing primary-fire and
shield-animation restrictions. A tap before the next physics tick still uses
the minimum range. Full charge caps the distance without auto-releasing.
While charging dash or gravity anchor, movement and residual drift stop
immediately; aiming remains available. Moving resumes after cancellation or
anchor launch, or follows the committed dash on dash release. The instant wave
pulse and idle alternate mode do not restrict movement.
Toggling back to primary mode before releasing Space, pausing or losing window
focus cancels unfinished charges without spending energy or starting cooldown.
Pause and focus loss also return to primary mode. No held input triggers
automatically on return.

## Default dash

- Range: 90–300 px, linearly interpolated by charge.
- Speed: 600 px/s. Full charge preserves the original 0.5 s dash.
- Cost: 2 energy on release.
- Shield retracts during charge and dash; it returns on completion or
  cancellation if configured and not otherwise disabled.
- Travel direction is fixed on release; the ship can continue to aim.
- Existing health/damage and playfield bounds remain. No invulnerability.
- Blade artwork, blade collision and melee damage are deliberately deferred.

## Wave repulsion pulse (initial tuning)

- Radius: 160 px around the player at activation.
- Outward impulse: 420 px/s, decaying at 1400 px/s².
- Independent cooldown: 8 s; no additional energy cost or damage.
- The pulse applies once and leaves a short fading ring.

## Laser gravity anchor

- Throw range: 80–500 px, linearly interpolated by charge.
- Nominal throw timing: center-to-target distance divided by 850 px/s.
  The visible ball launches from the muzzle, rapidly accelerates for the first
  15% of flight, then decelerates to a stop at the exact previewed point.
  Range and travel duration remain unchanged.
- Attraction radius: 150 px; field duration: 4 s after landing.
- Pull speed: up to 340 px/s, reduced near the center.
- Cooldown: 12 s from launch; at most one active or travelling anchor.
- No additional energy cost or direct damage.
- Tank, railgun and mine ships receive 45% of the normal displacement;
  railguns entering the arena are unaffected until they arrive.
- The field is independent of weapon selection once deployed.
- Charge affects placement, not attraction strength, radius or duration.
- Shield retracts during gravity charge and cannot reactivate through idle
  laser logic or regeneration. Launch/cancellation restores it when configured,
  nonempty and not blocked by existing laser overheat lockout.
- The laser's charge time, turning caps, heat, lockout and cooling rate
  remain unchanged.

### Gravity visuals

- Charging animates a small pixelated energy ball just ahead of the muzzle.
  The ball grows with charge and keeps animating even at full charge.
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
```

Automated tests exercise the input map, actual viewport dispatch, HUD
isolation, charge caps, tap range, predicted travel, complete movement lock
and recovery during charged abilities, shield suppression and recovery,
alternate cursor markers, cooldown refill, cancellation, matching muzzle/flight
visual state, eased flight timing, inward and fading pulse math, attraction
expiration before the visual collapse, enemy pull/repulsion resistance and
unchanged heat.

Manual playtest: check primary/alternate crosshair visibility on the arena
background, ring alignment at different resolutions, charge/cooldown contrast, visible
muzzle animation, launch acceleration and final landing, inward ring/pixel
readability, collapse, shield animation and provisional tuning.
