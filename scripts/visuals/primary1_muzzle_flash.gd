extends Node2D

# Keep the effect compact relative to the 60 px ship. Each muzzle owns one
# reusable node, with the original blue palette by default.
const DURATION: float = 0.105
const PIXEL: float = 3.0
const SPARK_COUNT: int = 7
const MIN_LENGTH: float = 18.0
const MAX_LENGTH: float = 27.0
const BLUE: Color = Color8(0, 115, 255)
const CYAN: Color = Color8(116, 209, 255)
const PALE_BLUE: Color = Color8(203, 242, 255)
const PURPLE: Color = Color8(151, 71, 255)
const LAVENDER: Color = Color8(191, 143, 255)
const PALE_PURPLE: Color = Color8(230, 208, 255)

@export var outer_tint: Color = BLUE
@export var middle_tint: Color = CYAN
@export var inner_tint: Color = PALE_BLUE

@onready var muzzle: Marker2D = get_parent() as Marker2D

var elapsed: float = DURATION
var flash_length: float = MIN_LENGTH
var flash_half_width: float = 6.0
var shot_origin: Vector2 = Vector2.ZERO
var spark_velocities: PackedVector2Array = PackedVector2Array()
var random: RandomNumberGenerator = RandomNumberGenerator.new()


## Initialize the cosmetic-only flash; stay hidden without processing until a successful shot.
## Use its own RNG so visual variation cannot perturb projectile spread or enemy behavior.
func _ready() -> void:
	top_level = true
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	random.randomize()
	stop()


## Restart the reusable flash at its parent muzzle's current world position and barrel heading.
## Snapshot the direction and spark velocities; only the flash base follows subsequent movement.
func start() -> void:
	shot_origin = muzzle.global_position
	global_position = shot_origin
	global_rotation = muzzle.global_rotation
	elapsed = 0.0
	flash_length = PIXEL * random.randi_range(int(MIN_LENGTH / PIXEL), int(MAX_LENGTH / PIXEL))
	flash_half_width = PIXEL * random.randi_range(2, 3)
	spark_velocities.clear()
	for index: int in Settingscontrol.particle_count(SPARK_COUNT):
		var angle: float = global_rotation + random.randf_range(-0.6, 0.6)
		var speed: float = random.randf_range(150.0, 320.0)
		spark_velocities.append(Vector2.UP.rotated(angle) * speed)
	show()
	set_process(true)
	queue_redraw()


## Hide the flash immediately and disable processing until another permitted shot.
## Called on visual expiry, mode changes, death and sandbox cleanup; the node is not freed.
func stop() -> void:
	elapsed = DURATION
	spark_velocities.clear()
	hide()
	set_process(false)
	queue_redraw()


## Advance the lifetime in seconds and keep the base at the moving muzzle.
## Prior sparks remain in world space, regardless of movement or rotation of the ship.
func _process(delta: float) -> void:
	elapsed = minf(DURATION, elapsed + maxf(0.0, delta))
	if elapsed >= DURATION:
		stop()
		return
	global_position = muzzle.global_position
	queue_redraw()


## Return the remaining flash opacity, using a fast initial decay and no negative alpha.
func flash_alpha() -> float:
	var remaining: float = 1.0 - clampf(elapsed / DURATION, 0.0, 1.0)
	return remaining * sqrt(remaining)


## Return a spark's world-space center at the current age. Requires a valid active index.
## Sparks do not inherit later changes in muzzle orientation or ship velocity.
func spark_world_position(index: int) -> Vector2:
	return shot_origin + spark_velocities[index] * elapsed


## Draw a stepped directional flash in the configured palette, with glow and square sparks.
## Glow strength follows the glow slider; particle density is sampled when the shot starts.
## The bright flash remains visible at zero glow or particle density.
func _draw() -> void:
	var alpha: float = flash_alpha()
	if alpha <= 0.0:
		return
	var length: float = maxf(2.0 * PIXEL, snappedf(flash_length * alpha, PIXEL))
	var width: float = maxf(PIXEL, snappedf(flash_half_width * alpha, PIXEL))
	var mid_width: float = maxf(PIXEL, width - PIXEL)
	var mid_length: float = maxf(2.0 * PIXEL, length - PIXEL)
	var core_length: float = maxf(PIXEL, snappedf(length * 0.5, PIXEL))
	var glow: float = Settingscontrol.factor("glow_intensity") * alpha
	if glow > 0.0:
		draw_rect(Rect2(-12.0, -9.0, 24.0, 12.0), Color(outer_tint, glow * 0.16))
		draw_rect(Rect2(-9.0, -12.0, 18.0, 18.0), Color(middle_tint, glow * 0.13))

	# Three overlapping pixel-aligned steps taper into a white-hot central core.
	draw_rect(Rect2(-width, -6.0, width * 2.0, 9.0), Color(outer_tint, alpha))
	draw_rect(Rect2(-mid_width, -mid_length, mid_width * 2.0, mid_length),
		Color(middle_tint, alpha))
	draw_rect(Rect2(-PIXEL, -length, PIXEL * 2.0, length), Color(inner_tint, alpha))
	draw_rect(Rect2(-PIXEL, -core_length, PIXEL * 2.0, core_length),
		Color(Color.WHITE, alpha))

	var spark_alpha: float = 1.0 - elapsed / DURATION
	for index: int in spark_velocities.size():
		var center: Vector2 = to_local(spark_world_position(index)).snapped(Vector2.ONE * PIXEL)
		var tint: Color = inner_tint if index % 3 == 0 else middle_tint
		draw_rect(Rect2(center - Vector2.ONE * PIXEL * 0.5, Vector2.ONE * PIXEL),
			Color(tint, spark_alpha * 0.85))
