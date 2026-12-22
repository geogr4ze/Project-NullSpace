extends Node2D

const Pixels = preload("res://scripts/visuals/harvester_pixels.gd")
const GRID: float = 5.0
const SHOCK_SECONDS: float = 0.22
const PARTICLE_COUNT: int = 36
const VOID_CORE: Color = Color8(14, 5, 25)
const VOID_EDGE: Color = Color8(49, 15, 83)
const VIOLET: Color = Color8(111, 0, 255)
const LAVENDER: Color = Color8(151, 71, 255)
const FLASH: Color = Color8(225, 190, 255)

var blast_radius: float = 0.0
var elapsed: float = 0.0
var fade_fraction: float = 0.0
var fading: bool = false


## Register the readable danger rim above the world lens pass but below screen-space UI.
func _ready() -> void:
	z_as_relative = false
	z_index = 101
	add_to_group("void_explosion_visual")


## Visually counter the screen-sampling offset so the unwarped rim follows the shaken world.
## Only this cosmetic child moves; its mine and collider retain the original position.
func set_render_shake(world_offset: Vector2) -> void:
	global_position = get_parent().global_position - world_offset
	global_rotation = 0.0


## Display the active blast at its current collider radius (local pixels).
## Radius and elapsed time are nonnegative; redraw is cosmetic and world-aligned.
func show_blast(radius: float, seconds: float) -> void:
	blast_radius = maxf(radius, 0.0)
	elapsed = maxf(seconds, 0.0)
	fading = false
	global_rotation = 0.0
	queue_redraw()


## Display only a small, nondamaging residual ember over the existing fade interval.
## Fraction is clamped to [0, 1]; no collision or gameplay state is modified.
func show_fade(fraction: float) -> void:
	fading = true
	fade_fraction = clampf(fraction, 0.0, 1.0)
	blast_radius = 0.0
	global_rotation = 0.0
	queue_redraw()


## Round a nonnegative radius inward to the art grid, keeping the rim close to collision.
static func grid_radius(radius: float) -> float:
	return floorf(maxf(0.0, radius) / GRID) * GRID


## Draw a square, screen-aligned pixel snapped to the effect's local grid.
func _pixel(point: Vector2, color: Color, size: float = GRID) -> void:
	var snapped_point: Vector2 = point.snapped(Vector2.ONE * GRID)
	draw_rect(Rect2(snapped_point - Vector2.ONE * size * 0.5, Vector2.ONE * size), color)


## Draw irregular pixel fragments along a rotating ring within the active blast.
## Sample count is bounded so simultaneous mines do not create unbounded draw work.
func _fractured_ring(radius: float, alpha: float, phase: float, jitter: float) -> void:
	if radius < GRID or alpha <= 0.0:
		return
	var count: int = clampi(ceili(TAU * radius / (GRID * 1.8)), 12, 112)
	for index: int in count:
		var angle: float = TAU * float(index) / float(count) + phase
		if sin(angle * 7.0 - phase * 2.0) < -0.24:
			continue
		var distance: float = radius + jitter * sin(angle * 5.0 + phase)
		var color: Color = LAVENDER if index % 4 == 0 else VIOLET
		_pixel(Vector2.from_angle(angle) * distance, Color(color, alpha))


## Draw square sparks spiralling into the dark core; deterministic phases prevent flickering.
## All samples remain compact as the physical radius contracts.
func _draw_spiral(radius: float) -> void:
	for index: int in PARTICLE_COUNT:
		var age: float = fposmod(elapsed * (1.0 + float(index % 4) * 0.13)
			+ float(index) * 0.618034, 1.0)
		var angle: float = float(index) * 2.399963 + age * 1.9 + elapsed * 0.45
		var distance: float = radius * lerpf(0.92, 0.13, pow(age, 1.35))
		var color: Color = FLASH if index % 7 == 0 else LAVENDER
		var alpha: float = 0.72 * (1.0 - age)
		_pixel(Vector2.from_angle(angle) * distance, Color(color, alpha), GRID * 0.65)


## Draw the stepped danger boundary, dark singularity, initial flash and inward fragments.
## The filled core occupies only a small part of the blast, preserving battlefield visibility.
func _draw() -> void:
	if fading:
		var alpha: float = 1.0 - fade_fraction
		var ember_size: float = lerpf(9.0, 0.0, fade_fraction)
		if ember_size > 0.0:
			_pixel(Vector2.ZERO, Color(LAVENDER, alpha * 0.75), ember_size)
			for index: int in 5:
				var angle: float = float(index) * TAU / 5.0 + fade_fraction * 2.0
				var offset: Vector2 = Vector2.from_angle(angle) * ember_size * 1.7
				_pixel(offset, Color(VIOLET, alpha * 0.55), ember_size * 0.4)
		return
	var rim: float = grid_radius(blast_radius)
	if rim < GRID:
		_pixel(Vector2.ZERO, Color(LAVENDER, 0.55), blast_radius * 2.0)
		return
	# Always show the true danger extent, even during the initial outward shockwave.
	Pixels.draw_disk(self, Vector2.ZERO, rim, GRID, Color.TRANSPARENT, Color(VIOLET, 0.48))
	var shock: float = clampf(elapsed / SHOCK_SECONDS, 0.0, 1.0)
	var pulse: float = 1.0 - shock
	var collapse: float = smoothstep(1.0, 1.97, elapsed)
	var core: float = grid_radius(blast_radius * lerpf(0.29, 0.38, collapse))
	if core >= GRID:
		var core_color: Color = VOID_CORE.lerp(FLASH, pulse * pulse * 0.8)
		Pixels.draw_disk(self, Vector2.ZERO, core, GRID, Color(core_color, 0.9),
			Color(VOID_EDGE.lerp(LAVENDER, 0.45 + pulse * 0.5), 0.9))
	# Spin increases through collapse, implying space is falling into the singularity.
	var spin: float = elapsed + collapse * collapse * 0.7
	_fractured_ring(blast_radius * 0.78, 0.67, spin * 1.7, blast_radius * 0.025)
	_fractured_ring(blast_radius * 0.47, 0.79, -spin * 2.6, blast_radius * 0.035)
	_draw_spiral(blast_radius)
	if pulse > 0.0:
		var wave_radius: float = grid_radius(blast_radius * lerpf(0.12, 1.0, shock))
		if wave_radius >= GRID:
			Pixels.draw_disk(self, Vector2.ZERO, wave_radius, GRID, Color.TRANSPARENT,
				Color(FLASH, pulse * 0.95))
			_fractured_ring(wave_radius * 0.88, pulse * 0.93, elapsed * 3.0, GRID)
