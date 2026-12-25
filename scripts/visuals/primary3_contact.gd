class_name LaserContact
extends Node2D

const HOLD_SECONDS: float = 0.13
const FADE_SECONDS: float = 0.30
const MAX_SPARKS: int = 20
const GRID: float = 2.5
const BLUE: Color = Color("#0985fa")
const HOT: Color = Color("#d6efff")
const VIOLET: Color = Color("#9d49fa")

class Spark:
	var position: Vector2
	var velocity: Vector2
	var remaining: float
	var duration: float
	var size: float
	var tint: Color

var contact: Vector2
var travel: Vector2 = Vector2.RIGHT
var shield_hit: bool = false
var remaining: float = 0.0
var intensity: float = 0.0
var elapsed: float = 0.0
var emission: float = 0.0
var sparks: Array[Spark] = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

## Set up an initially dormant, visual-only contact; no allocation occurs per laser tick.
func _ready() -> void:
	z_index = 5
	rng.randomize()
	hide()
	set_process(false)


## Refresh the registered hit at a world position; retain heat across continuous contacts.
## The direction is projectile travel, not the outward normal. Change of surface resets heat.
func strike(point: Vector2, direction: Vector2, shield: bool) -> void:
	if shield != shield_hit:
		intensity *= 0.4
	shield_hit = shield
	contact = to_local(point)
	if not direction.is_zero_approx():
		travel = direction.normalized()
	if remaining <= 0.0:
		emission = Settingscontrol.factor("particle_density")
	remaining = HOLD_SECONDS
	intensity = maxf(intensity, 0.25)
	show()
	set_process(true)
	queue_redraw()


## Estimate an incoming contact on a hull collider for ordinary overlap-only callbacks.
## Return the supplied point if the projectile's line misses this collider. This is cosmetic.
static func entry_point(point: Vector2, direction: Vector2, collider: CollisionShape2D) -> Vector2:
	if collider == null or collider.shape == null or direction.is_zero_approx():
		return point
	var local: Vector2 = collider.to_local(point)
	var heading: Vector2 = (collider.to_local(point + direction) - local).normalized()
	var bounds: Rect2 = collider.shape.get_rect()
	if collider.shape is CircleShape2D:
		var radius: float = collider.shape.radius
		var perpendicular: Vector2 = local - heading * local.dot(heading)
		var chord: float = radius * radius - perpendicular.length_squared()
		if chord >= 0.0:
			return collider.to_global(perpendicular - heading * sqrt(chord))
		return point
	var reach: float = bounds.size.length() + local.distance_to(bounds.get_center()) + 1.0
	var start: Vector2 = local - heading * reach
	var finish: Vector2 = local + heading * reach
	var closest: float = INF
	var result: Vector2 = point
	var corners: Array[Vector2] = [bounds.position, Vector2(bounds.end.x, bounds.position.y),
		bounds.end, Vector2(bounds.position.x, bounds.end.y)]
	for index: int in corners.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(start, finish, corners[index],
			corners[(index + 1) % corners.size()])
		if hit != null and start.distance_squared_to(hit) < closest:
			closest = start.distance_squared_to(hit)
			result = collider.to_global(hit)
	return result


## Return a capped two-pixel hull vibration; shield contact never shakes the hull.
## The parent applies this to artwork only, not to collision, aiming, or movement.
func vibration() -> Vector2:
	if shield_hit or intensity <= 0.0:
		return Vector2.ZERO
	var jitter := Vector2(sin(elapsed * 115.0), cos(elapsed * 151.0))
	return jitter * minf(2.0, intensity * 2.0)


## Advance heat, short-lived world-space sparks and fade. Limit emission independently
## of the laser's projectile frequency; dormant contacts do not process or draw.
func _process(delta: float) -> void:
	elapsed += delta
	var live: float = minf(delta, remaining)
	remaining = maxf(0.0, remaining - delta)
	intensity = clampf(intensity + live * 2.2 - (delta - live) / FADE_SECONDS, 0.0, 1.0)
	emission += live * lerpf(12.0, 32.0, intensity) * Settingscontrol.factor("particle_density")
	while emission >= 1.0:
		emission -= 1.0
		if sparks.size() < MAX_SPARKS:
			_emit_spark()
	for index: int in range(sparks.size() - 1, -1, -1):
		var spark: Spark = sparks[index]
		spark.remaining -= delta
		if spark.remaining <= 0.0:
			sparks.remove_at(index)
		else:
			spark.position += spark.velocity * delta
	if remaining <= 0.0 and intensity <= 0.0 and sparks.is_empty():
		hide()
		set_process(false)
	queue_redraw()


## Emit a square blue-white or violet spark back from the energy contact.
func _emit_spark() -> void:
	var spark: Spark = Spark.new()
	spark.position = to_global(contact) + Vector2(rng.randf_range(-4.0, 4.0),
		rng.randf_range(-4.0, 4.0))
	spark.velocity = (-travel).rotated(rng.randf_range(-1.25, 1.25)) 		* rng.randf_range(65.0, 175.0)
	spark.duration = rng.randf_range(0.13, 0.32)
	spark.remaining = spark.duration
	spark.size = GRID * (2.0 if rng.randf() < 0.25 else 1.0)
	spark.tint = (VIOLET if shield_hit else BLUE).lerp(HOT, rng.randf_range(0.25, 0.9))
	sparks.append(spark)


## Draw pixel-snapped contact heating and expanding shield ripples, plus detached sparks.
func _draw() -> void:
	if intensity > 0.0:
		var tint: Color = VIOLET if shield_hit else BLUE
		var center: Vector2 = contact.snapped(Vector2.ONE * GRID)
		var axis: Vector2 = to_local(to_global(contact) - travel) - contact
		if axis.is_zero_approx():
			axis = Vector2.LEFT
		axis = axis.normalized()
		var size: float = GRID * (2.0 + 2.0 * intensity)
		draw_rect(Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size),
			Color(tint, intensity * 0.7))
		draw_rect(Rect2(center - Vector2.ONE * GRID, Vector2.ONE * GRID * 2.0),
			Color(HOT, intensity))
		if shield_hit:
			for band: int in 2:
				var phase: float = fposmod(elapsed * 3.0 + band * 0.5, 1.0)
				var radius: float = lerpf(5.0, 22.0, phase)
				for index: int in range(-4, 5):
					var point: Vector2 = center + axis.rotated(index * 0.24) * radius
					point = point.snapped(Vector2.ONE * GRID)
					draw_rect(Rect2(point - Vector2.ONE * GRID * 0.5, Vector2.ONE * GRID),
						Color(tint.lerp(HOT, 0.35), intensity * (1.0 - phase)))
	for spark: Spark in sparks:
		var point: Vector2 = to_local(spark.position).snapped(Vector2.ONE * GRID)
		var size: Vector2 = Vector2.ONE * spark.size
		draw_rect(Rect2(point - size * 0.5, size),
			Color(spark.tint, spark.remaining / spark.duration))
