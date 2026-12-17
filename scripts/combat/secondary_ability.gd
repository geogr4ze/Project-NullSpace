extends RefCounted

const CHARGE_SECONDS: float = 0.8
const DASH_ENERGY_COST: int = 2
const DASH_MIN_DISTANCE: float = 150.0
const DASH_MAX_DISTANCE: float = 500.0
const DASH_MAX_HOLD_SECONDS: float = 3.0
const ANCHOR_MAX_HOLD_SECONDS: float = 5.0
const ANCHOR_ENERGY_COST: int = 15
const ANCHOR_HEAT_FRACTION: float = 0.35
const ANCHOR_MIN_DISTANCE: float = 80.0
const ANCHOR_MAX_DISTANCE: float = 500.0
const ANCHOR_RADIUS: float = 200.0
const ANCHOR_DURATION: float = 4.0
const ANCHOR_COOLDOWN: float = 12.0
const ANCHOR_THROW_SPEED: float = 850.0
const ANCHOR_PULL_SPEED: float = 340.0
const PULSE_ENERGY_COST: int = 10
const PULSE_RADIUS: float = 325.0
const PULSE_COOLDOWN: float = 8.0
const PULSE_SPEED: float = 550.0
const PULSE_STUN_MIN_SECONDS: float = 1.0
const PULSE_STUN_MAX_SECONDS: float = 3.0

## Return the quadratic stun duration for a distance in pixels, clamped to the pulse range.
## The caller must exclude targets outside the radius; this function has no side effects.
static func pulse_stun_duration(distance: float) -> float:
	var proximity: float = 1.0 - clampf(distance / PULSE_RADIUS, 0.0, 1.0)
	return lerpf(PULSE_STUN_MIN_SECONDS, PULSE_STUN_MAX_SECONDS, proximity * proximity)

## Return a normalized world-space aim vector; a coincident cursor uses ship heading.
static func aim_direction(origin: Vector2, cursor: Vector2, rotation: float) -> Vector2:
	var offset: Vector2 = cursor - origin
	if offset.length_squared() < 0.0001:
		return Vector2.UP.rotated(rotation)
	return offset.normalized()

## Convert elapsed nonnegative charge seconds into a capped fraction in [0, 1].
static func charge_fraction(elapsed: float) -> float:
	return clampf(elapsed / CHARGE_SECONDS, 0.0, 1.0)

## Return the distance for a normalized charge; a tap reaches the minimum distance.
static func charge_distance(fraction: float, minimum: float, maximum: float) -> float:
	return lerpf(minimum, maximum, clampf(fraction, 0.0, 1.0))

## Estimate the landing point in the existing rectangular arena; does not move any nodes.
static func destination(
		origin: Vector2,
		direction: Vector2,
		distance: float,
		arena_size: Vector2
	) -> Vector2:
	return (origin + direction * distance).clamp(Vector2.ZERO, arena_size)
