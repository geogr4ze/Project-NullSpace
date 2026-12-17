extends Node2D

# The exact violet shades used in the authored Railgun bullet and ship.
const DEEP_VIOLET: Color = Color8(111, 0, 255)
const VIOLET: Color = Color8(151, 71, 255)
const LIGHT_VIOLET: Color = Color8(191, 143, 255)
const DURATION: float = 0.15
const PIXEL_SIZE: float = 3.0

var elapsed: float = 0.0
var spark_velocities: Array[Vector2] = []

## A new flash waits for its firing origin and heading before drawing or processing.
func _ready() -> void:
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hide()
	set_process(false)


## Place a single cosmetic flash at the shot's world-space muzzle and exact firing angle.
## Local negative Y points along the projectile velocity; the flash has no collision or damage.
func start_at(origin: Vector2, heading: float) -> void:
	global_position = origin
	global_rotation = heading
	elapsed = 0.0
	spark_velocities.clear()
	for index: int in 10:
		var angle: float = randf_range(-0.85, 0.85)
		spark_velocities.append(Vector2.UP.rotated(angle) * randf_range(70.0, 210.0))
	show()
	set_process(true)
	queue_redraw()


## Advance the flash and sparks in elapsed seconds; free the visual when its brief lifetime ends.
func _process(delta: float) -> void:
	elapsed = minf(DURATION, elapsed + delta)
	if elapsed >= DURATION:
		queue_free()
		return
	queue_redraw()


## Return monotonically falling opacity, starting at full brightness and ending transparent.
func flash_alpha() -> float:
	return 1.0 - clampf(elapsed / DURATION, 0.0, 1.0)


## Draw a stepped directional flash and small outward violet pixels using the authored palette.
func _draw() -> void:
	var alpha: float = flash_alpha()
	if alpha <= 0.0:
		return
	var length: float = snappedf(lerpf(9.0, 36.0, alpha), PIXEL_SIZE)
	draw_rect(Rect2(-9, -12, 18, 12), Color(DEEP_VIOLET, alpha * 0.8))
	draw_rect(Rect2(-6, -length, 12, length), Color(VIOLET, alpha))
	draw_rect(Rect2(-3, -length, 6, length - 3.0), Color(LIGHT_VIOLET, alpha))
	draw_rect(Rect2(-3, -12, 6, 12), Color(Color.WHITE, alpha))
	for index: int in spark_velocities.size():
		var center: Vector2 = (spark_velocities[index] * elapsed).snapped(
			Vector2.ONE * PIXEL_SIZE
		)
		var color: Color = LIGHT_VIOLET if index % 3 == 0 else VIOLET
		draw_rect(Rect2(center - Vector2.ONE * 1.5, Vector2.ONE * PIXEL_SIZE),
			Color(color, alpha))
