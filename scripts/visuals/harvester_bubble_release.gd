extends Node2D

const Pixels = preload("res://scripts/visuals/harvester_pixels.gd")
const GRID: float = 2.5
const SHATTER_SECONDS: float = 0.32
const RETRACT_SECONDS: float = 0.20
const SHARD_COUNT: int = 24

var radius: float = 25.0
var shattered: bool = false
var elapsed: float = 0.0


## Start a standalone, collision-free shield effect at a world point.
## The caller parents it to the combat scene, not to the released pickup.
func begin(world_center: Vector2, shield_radius: float, broken: bool) -> void:
	global_position = world_center
	global_rotation = 0.0
	radius = maxf(shield_radius, GRID)
	shattered = broken
	elapsed = 0.0
	z_index = 2
	queue_redraw()


## Return the selected effect's lifetime in seconds.
func duration() -> float:
	return SHATTER_SECONDS if shattered else RETRACT_SECONDS


## Return the distance of a shard from the center at normalized progress.
## Broken shields expand, while an interrupted or absorbed shield contracts.
func fragment_radius(index: int, progress: float) -> float:
	var fraction: float = clampf(progress, 0.0, 1.0)
	if shattered:
		var travel: float = 14.0 + float(index % 5) * 5.0
		return radius + travel * (1.0 - (1.0 - fraction) * (1.0 - fraction))
	return radius * (1.0 - fraction)


## Advance this cosmetic effect in active scene time and free it at completion.
func _process(delta: float) -> void:
	elapsed = minf(duration(), elapsed + maxf(delta, 0.0))
	if elapsed >= duration():
		queue_free()
	else:
		queue_redraw()


## Draw detached purple fragments that fade from their initial visibility.
## Interrupted captures and successful absorption instead draw a contracting pixel disk.
func _draw() -> void:
	var progress: float = clampf(elapsed / duration(), 0.0, 1.0)
	var alpha: float = 1.0 - progress
	if not shattered:
		var disk_radius: float = floorf(fragment_radius(0, progress) / GRID) * GRID
		if disk_radius >= GRID:
			Pixels.draw_disk(self, Vector2.ZERO, disk_radius, GRID,
				Color(Pixels.SHIELD_LIGHT, 0.20 * alpha),
				Color(Pixels.SHIELD_DARK, 0.85 * alpha))
	for index: int in SHARD_COUNT:
		var angle: float = TAU * float(index) / float(SHARD_COUNT)
		angle += (0.24 if shattered else -0.5) * progress * (-1.0 if index % 2 else 1.0)
		var point: Vector2 = Vector2.from_angle(angle) * fragment_radius(index, progress)
		var size: float = GRID * (1.4 if index % 4 == 0 else 0.9)
		var snapped_point: Vector2 = point.snapped(Vector2.ONE * GRID)
		var color: Color = Pixels.SHIELD_LIGHT if index % 3 == 0 else Pixels.SHIELD_DARK
		draw_rect(Rect2(snapped_point - Vector2.ONE * size * 0.5, Vector2.ONE * size),
			Color(color, alpha * 0.85))
