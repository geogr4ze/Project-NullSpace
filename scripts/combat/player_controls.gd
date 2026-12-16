extends RefCounted

const GLIDE_ACCELERATION: float = 1.5

# The player's sprite and muzzle point along local UP (negative y), whereas
# Vector2.angle() measures from RIGHT. The quarter-turn matches those axes.
## Return cursor-facing rotation from ship and cursor world positions; preserve current rotation when they nearly coincide.
static func aim_rotation(
		ship_position: Vector2,
		cursor_position: Vector2,
		current_rotation: float
	) -> float:
	var to_cursor: Vector2 = cursor_position - ship_position
	if to_cursor.length_squared() < 0.0001:
		return current_rotation
	return to_cursor.angle() + PI * 0.5

# Input vector: W = (0,-1), S = (0,1), A = (-1,0), D = (1,0).
# Rotate that vector into ship-facing world space. Normalize first so
# pressing two movement keys never exceeds the normal maximum speed.
## Limit local movement input to unit length and rotate it into world space using ship heading.
static func relative_move_direction(
		input_vector: Vector2,
		ship_rotation: float
	) -> Vector2:
	return input_vector.limit_length(1.0).rotated(ship_rotation)

# The laser should not sweep freely across the playfield. Turning is
# progressively constrained during charge and tightly capped while firing.
const LASER_CHARGE_TURN_RADIANS: float = PI * 72.0 / 180.0
const LASER_FIRE_TURN_RADIANS: float = PI * 8.0 / 180.0
# Smoothly accelerate to normal mouse tracking after releasing the laser.
const LASER_RELEASE_RAMP_SECONDS: float = 0.42
const LASER_RELEASE_FAST_RADIANS: float = PI * 540.0 / 180.0

## Return the allowed laser turn speed in radians per second for a clamped charge fraction.
static func laser_turn_rate(charge_fraction: float) -> float:
	return lerpf(
		LASER_CHARGE_TURN_RADIANS,
		LASER_FIRE_TURN_RADIANS,
		clampf(charge_fraction, 0.0, 1.0)
	)

# Move toward the shortest-angle cursor heading, but no further than the
# allowed angular rate this physics tick. Handles angles crossing +/- PI.
## Return the eased angular speed limit as elapsed release time increases.
static func laser_release_turn_rate(seconds_since_release: float) -> float:
	var progress: float = clampf(
		seconds_since_release / LASER_RELEASE_RAMP_SECONDS, 0.0, 1.0
	)
	# Smoothstep avoids a sudden change in angular acceleration.
	var eased: float = progress * progress * (3.0 - 2.0 * progress)
	return lerpf(LASER_FIRE_TURN_RADIANS, LASER_RELEASE_FAST_RADIANS, eased)


## Move along the shortest angular path toward the target by at most rate times delta; returns radians.
static func capped_aim_rotation(
		current_angle: float,
		target_angle: float,
		max_radians_per_second: float,
		delta: float
	) -> float:
	var max_step: float = maxf(max_radians_per_second, 0.0) * maxf(delta, 0.0)
	var difference: float = wrapf(target_angle - current_angle, -PI, PI)
	return current_angle + clampf(difference, -max_step, max_step)


## Return the unlocked mode one step in the requested direction, wrapping at either end.
## available_modes must be ordered; step is +1 or -1. Empty lists preserve current_mode.
static func cycle_mode(available_modes: Array[int], current_mode: int, step: int) -> int:
	if available_modes.is_empty():
		return current_mode
	var index: int = available_modes.find(current_mode)
	if index == -1:
		return available_modes[0] if step > 0 else available_modes[-1]
	return available_modes[posmod(index + step, available_modes.size())]


## Blend current velocity toward the requested velocity using the ship's acceleration and delta.
## Zero target retains decaying momentum; nonnegative acceleration and delta are expected.
## Returns the new world-space velocity without moving either ship.
static func glide_velocity(
		current: Vector2, target: Vector2, acceleration: float, delta: float
	) -> Vector2:
	return current.lerp(target, clampf(acceleration * delta, 0.0, 1.0))
