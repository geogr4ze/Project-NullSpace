extends Node2D
# Draw each pixel in world space with an explicit age-based opacity.
# This avoids renderer-dependent particle color interpolation and preserves
# the original blue, square pixels and random full-width emission.
class Pixel:
	var world_position: Vector2
	var velocity: Vector2
	var age: float = 0.0
	var size: float

@export var amount: int = 78
@export var lifetime: float = 0.46
@export var emission_rect_extents: Vector2 = Vector2(92.0, 26.0)
const PIXEL_BLUE: Color = Color8(0, 115, 255)
const START_ALPHA: float = 0.94
@export var pixel_tint: Color = PIXEL_BLUE

var emitting: bool = false
var free_after_burst: bool = false
var blocked_ranges: Array[Vector2] = []
var pixels: Array[Pixel] = []
var _previous_origin: Vector2
var _emission_clock: float = 0.0

## Disable processing until trail emission explicitly begins.
func _ready() -> void:
	set_process(false)

## Reset existing particles and timing, seed the wake at the current position and enable updates and redraws.
func start_emitting() -> void:
	pixels.clear()
	blocked_ranges.clear()
	_emission_clock = 0.0
	_previous_origin = global_position
	emitting = true
	# A few fully visible pixels immediately, rather than an empty wake.
	for i: int in Settingscontrol.particle_count(4):
		_spawn_pixel(_previous_origin, 0.0)
	set_process(true)
	queue_redraw()

## Return the configured palette tint with opacity decreasing linearly to zero; age is in seconds.
func pixel_color(age: float) -> Color:
	# Calculate opacity directly; no imported Gradient resource can reverse
	# the fade or reorder the color stops. Preserve the configured RGB tint.
	var progress: float = clampf(age / lifetime, 0.0, 1.0)
	var alpha: float = START_ALPHA * (1.0 - progress)
	return Color(pixel_tint.r, pixel_tint.g, pixel_tint.b, alpha)

## Advance and redraw pixels; detached one-shot impacts free themselves when the burst fades.
func _process(delta: float) -> void:
	advance(delta)
	queue_redraw()
	if free_after_burst and pixels.is_empty():
		queue_free()

## Age and move particles, remove expired ones, and update emission along projectile motion; ignore nonpositive elapsed time.
func advance(delta: float) -> void:
	if delta <= 0.0:
		return
	for i: int in range(pixels.size() - 1, -1, -1):
		var pixel: Pixel = pixels[i]
		pixel.age += delta
		pixel.world_position += pixel.velocity * delta
		if pixel.age >= lifetime:
			pixels.remove_at(i)
	var origin: Vector2 = global_position
	var density: int = Settingscontrol.particle_count(amount)
	if emitting and density > 0:
		var interval: float = lifetime / float(density)
		_emission_clock += delta
		while _emission_clock >= interval:
			_emission_clock -= interval
			var age: float = _emission_clock
			if age < lifetime:
				var fraction: float = clampf(1.0 - age / delta, 0.0, 1.0)
				_spawn_pixel(_previous_origin.lerp(origin, fraction), age)
	_previous_origin = origin

## Create a particle with randomized offset across the emission region, velocity and supplied age; store position in world space.
func _spawn_pixel(origin: Vector2, age: float) -> void:
	var pixel: Pixel = Pixel.new()
	var source_x: float = randf_range(-emission_rect_extents.x, emission_rect_extents.x)
	for blocked: Vector2 in blocked_ranges:
		if source_x >= blocked.x and source_x <= blocked.y:
			return
	var offset: Vector2 = Vector2(
		source_x, randf_range(-emission_rect_extents.y, emission_rect_extents.y)
	).rotated(global_rotation)
	pixel.velocity = Vector2.DOWN.rotated(
		global_rotation + deg_to_rad(randf_range(-25.0, 25.0))
	) * randf_range(8.0, 26.0)
	pixel.world_position = origin + offset + pixel.velocity * age
	pixel.age = age
	pixel.size = 3.0 * randf_range(0.95, 1.45)
	pixels.append(pixel)

## Emit five fading blue pixels at the impact world position; enable processing for one-shot bursts.
func burst(impact: Vector2) -> void:
	for index: int in Settingscontrol.particle_count(5):
		var pixel: Pixel = Pixel.new()
		pixel.world_position = impact + Vector2(randf_range(-3, 3), randf_range(-3, 3))
		pixel.velocity = Vector2.from_angle(randf() * TAU) * randf_range(24.0, 70.0)
		pixel.size = randf_range(2.5, 4.0)
		pixels.append(pixel)
	set_process(true)
	queue_redraw()


## Emit a bounded fan of fading pixels from a surface, scattering mostly along its tangent.
## Impact and the unit outward normal are world-space; no continuing wake is emitted.
func surface_burst(impact: Vector2, normal: Vector2) -> void:
	var tangent: Vector2 = normal.rotated(PI * 0.5)
	for index: int in Settingscontrol.particle_count(12):
		var pixel: Pixel = Pixel.new()
		pixel.world_position = impact + tangent * randf_range(-9.0, 9.0)
		pixel.velocity = tangent * randf_range(-110.0, 110.0) + normal * randf_range(20.0, 75.0)
		pixel.size = randf_range(3.0, 5.0)
		pixels.append(pixel)
	set_process(true)
	queue_redraw()

## Draw all active pixels in local coordinates using size and age-dependent opacity.
func _draw() -> void:
	for pixel: Pixel in pixels:
		var center: Vector2 = to_local(pixel.world_position)
		var size: Vector2 = Vector2.ONE * pixel.size
		draw_rect(Rect2(center - size * 0.5, size), pixel_color(pixel.age))
