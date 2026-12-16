# Mode-specific secondary abilities

The right mouse button activates the currently selected weapon's secondary
ability. The gameplay pointer is a compact blue-white pixel crosshair; normal
menu and paused-game pointers are restored. Charged abilities draw a circular
charge meter around the crosshair and a dashed line to the projected endpoint.
The gravity anchor also previews its field radius. No additional permanent
health-style bar is introduced.

| Mode | Secondary | Input | Charge | Independent cooldown |
|---|---|---|---|---|
| 1 — Default | Dash | Hold/release or tap | 0.8 s to full | 3 s |
| 2 — Wave | Repulsion pulse | Press | Immediate | 8 s |
| 3 — Laser | Gravity anchor | Hold/release or tap | 0.8 s to full | 12 s |

Primary firing and secondary charging are mutually exclusive. Weapon switching
is blocked while charging, dashing or undergoing the existing primary-fire and
shield-animation restrictions. A tap before the next physics tick still uses
the minimum range. Full charge caps the distance without auto-releasing.
Pausing or losing window focus cancels unfinished charges without spending
energy or starting cooldown; no held input triggers automatically on return.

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
- Throw speed: 850 px/s, stopping at the previewed point.
- Attraction radius: 150 px; field duration: 4 s after landing.
- Pull speed: up to 340 px/s, reduced near the center.
- Cooldown: 12 s from launch; at most one active or travelling anchor.
- No additional energy cost or direct damage.
- Tank, railgun and mine ships receive 45% of the normal displacement;
  railguns entering the arena are unaffected until they arrive.
- The field is independent of weapon selection once deployed.
- Charge affects placement, not attraction strength, radius or duration.
- The laser's charge time, turning caps, heat, lockout and cooling rate
  remain unchanged.

## Verification

From the repository root, run each test using the shared runner:

```sh
godot --headless --path . res://tests/test_runner.tscn -- res://tests/player_controls_test.gd
```

Automated tests exercise the input map, actual viewport dispatch, HUD
isolation, charge caps, tap range, predicted travel, shield suppression,
cooldown, cancellation, enemy pull/repulsion resistance and unchanged heat.

Manual playtest: check crosshair visibility on the arena background, meter
alignment with the cursor at different resolutions, destination accuracy,
shield animation, field and pulse readability, and the provisional tuning.
