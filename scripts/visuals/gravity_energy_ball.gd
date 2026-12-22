extends Node2D

# Both blue values occur in the authored laser-mode ship sprites.
const ENERGY_BLUE: Color = Color8(0, 115, 255)
const LIGHT_BLUE: Color = Color8(73, 155, 255)
const DEEP_BLUE: Color = Color8(8, 35, 80)
const CORE_BLUE: Color = Color8(159, 207, 255)
const VOID_COLOR: Color = Color8(5, 13, 31)
const PIXEL_SIZE: float = 3.0
const PULSE_PERIOD: float = 0.96
const PARTICLE_COUNT: int = 32

enum Phase {CHARGING, FLIGHT, FIELD, COLLAPSING}
var phase: Phase = Phase.CHARGING
var progress: float = 0.0
var elapsed: float = 0.0
var charge: float = 0.0
var field_radius: float = 0.0
var charge_shake: Vector2 = Vector2.ZERO

## Show a growing, animated energy ball; charge is cosmetic and clamped to [0, 1].
## animation_time continues increasing even when charge is held at maximum.
func show_charge(fraction: float, animation_time: float) -> void:
	phase = Phase.CHARGING
	charge = clampf(fraction, 0.0, 1.0)
	elapsed = maxf(animation_time, 0.0)
	progress = charge
	show()
	queue_redraw()

## Render the released ball with the same charged appearance and a continuing animation clock.
func show_flight(fraction: float, animation_time: float, charge_fraction: float) -> void:
	phase = Phase.FLIGHT
	progress = clampf(fraction, 0.0, 1.0)
	elapsed = maxf(animation_time, 0.0)
	charge = clampf(charge_fraction, 0.0, 1.0)
	show()
	queue_redraw()

## Render the active field; radius is the mechanical attraction radius in world pixels.
func show_field(active_seconds: float, attraction_radius: float) -> void:
	phase = Phase.FIELD
	elapsed = maxf(active_seconds, 0.0)
	field_radius = maxf(attraction_radius, 0.0)
	show()
	queue_redraw()

## Animate a purely visual final implosion; no active attraction is represented during it.
func show_collapse(fraction: float, animation_time: float, attraction_radius: float) -> void:
	phase = Phase.COLLAPSING
	progress = clampf(fraction, 0.0, 1.0)
	elapsed = maxf(animation_time, 0.0)
	field_radius = maxf(attraction_radius, 0.0)
	show()
	queue_redraw()

## Return the inward radius of a contracting pulse or pixel; motion accelerates toward its core.
## Fractions outside [0, 1] are clamped and inner radius is never crossed.
static func inward_radius(outer_radius: float, inner_radius: float, fraction: float) -> float:
	return lerpf(outer_radius, inner_radius, pow(clampf(fraction, 0.0, 1.0), 1.4))

## Return decreasing alpha with no fade-in; the pixel disappears when reaching the center.
static func inward_alpha(fraction: float) -> float:
	return 1.0 - clampf(fraction, 0.0, 1.0)

## Draw one screen-aligned pixel square at an explicitly snapped local position.
func _pixel(center: Vector2, color: Color, size: float = PIXEL_SIZE) -> void:
	var snapped_point: Vector2 = center.snapped(Vector2.ONE * PIXEL_SIZE)
	draw_rect(Rect2(snapped_point - Vector2.ONE * size * 0.5, Vector2.ONE * size), color)

## Draw broken, stepped rings using square pixels; no smooth circle or filled glow layer.
## Sparse sections and rotation make separate inward-moving pulses distinguishable.
func _pixel_ring(radius: float, alpha: float, offset: float, sparse: bool = false) -> void:
	if radius <= 0.0 or alpha <= 0.0:
		return
	var samples: int = maxi(12, ceili(TAU * radius / 5.5))
	for index: int in samples:
		var angle: float = TAU * float(index) / float(samples) + offset
		var sector: int = floori(fposmod(angle, TAU) / (TAU / 12.0))
		if sparse and index % 3 != 0:
			continue
		if not sparse and sector % 4 == 3:
			continue
		var color: Color = LIGHT_BLUE if sector % 3 == 0 else ENERGY_BLUE
		_pixel(Vector2.from_angle(angle) * radius, Color(color, alpha), 2.5)

## Animate repeat pulses from the exact field boundary inward and fade as they converge.
## During visual collapse all remaining pulses shrink together and the boundary is hidden.
func _draw_field(fade: float, shrink: float, boundary: bool) -> void:
	if boundary:
		_pixel_ring(field_radius, 0.23, 0.0, true)
	for index: int in 3:
		var time_since_pulse: float = elapsed - float(index) * PULSE_PERIOD / 3.0
		if time_since_pulse < 0.0:
			continue
		var pulse: float = fposmod(time_since_pulse / PULSE_PERIOD, 1.0)
		var radius: float = inward_radius(field_radius, 8.0, pulse) * shrink
		_pixel_ring(radius, 0.62 * inward_alpha(pulse) * fade, elapsed * 0.24)
	_draw_inward_pixels(field_radius * shrink, 8.0 * shrink, fade, PARTICLE_COUNT)

## Draw independently staggered inward-moving square particles with slight tangential swirl.
## Deterministic phase offsets keep motion smooth and avoid per-frame random flicker.
func _draw_inward_pixels(outer: float, inner: float, fade: float, count: int) -> void:
	for index: int in count:
		var offset: float = float(index) * 0.61803398875
		var age: float = fposmod(elapsed * (0.9 + float(index % 4) * 0.13) + offset, 1.0)
		var angle: float = float(index) * 2.399963 + age * 0.9
		var radius: float = inward_radius(outer, inner, age)
		var alpha: float = 0.76 * inward_alpha(age) * fade
		var color: Color = LIGHT_BLUE if index % 5 == 0 else ENERGY_BLUE
		_pixel(Vector2.from_angle(angle) * radius, Color(color, alpha), 2.0 + index % 2)

## Paint an irregular, animated pixel shell around a bright charging or dark collapsing core.
## radius is in grid cells; alpha fades the whole ball and zero radius emits no pixels.
func _draw_core(radius: float, alpha: float, singularity: bool) -> void:
	if radius <= 0.0 or alpha <= 0.0:
		return
	var extent: int = ceili(radius + 0.4)
	for y: int in range(-extent, extent + 1):
		for x: int in range(-extent, extent + 1):
			var cell: Vector2 = Vector2(x, y)
			var distance: float = cell.length()
			var angle: float = cell.angle()
			var edge: float = radius + 0.28 * sin(angle * 5.0 + elapsed * 9.0)
			if distance > edge:
				continue
			var color: Color = ENERGY_BLUE
			if distance > edge - 0.85:
				color = DEEP_BLUE
			elif singularity and distance < radius * 0.40:
				color = VOID_COLOR
			elif sin(angle * 3.0 - elapsed * 11.0 + distance * 0.8) > 0.45:
				color = LIGHT_BLUE
			elif not singularity and distance < radius * 0.36:
				color = CORE_BLUE
			elif distance < radius * 0.62:
				color = DEEP_BLUE if singularity else LIGHT_BLUE
			_pixel(cell * PIXEL_SIZE, Color(color, alpha))

## Draw the same animated ball during charge, flight, active attraction and visual implosion.
func _draw() -> void:
	match phase:
		Phase.CHARGING:
			draw_set_transform(charge_shake)
			var radius: float = lerpf(2.4, 5.0, charge)
			_draw_inward_pixels(radius * PIXEL_SIZE + 12.0, 4.0, 0.7, 12)
			_draw_core(radius, 0.82 + charge * 0.18, false)
		Phase.FLIGHT:
			_draw_core(lerpf(2.4, 5.0, charge), 1.0, false)
		Phase.FIELD:
			_draw_field(1.0, 1.0, true)
			_draw_core(5.0 + sin(elapsed * 10.0) * 0.25, 1.0, true)
		Phase.COLLAPSING:
			var fade: float = inward_alpha(progress)
			_draw_field(fade, fade, false)
			_draw_core(5.0 * fade * fade, fade, true)
			if fade < 0.4 and fade > 0.0:
				# The final bright pixel makes the last implosion read as a point.
				_pixel(Vector2.ZERO, Color(CORE_BLUE, fade), maxf(1.0, PIXEL_SIZE * fade))
