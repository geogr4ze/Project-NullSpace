extends RefCounted

# Sampled from the authored tank shield sprite.
const SHIELD_LIGHT: Color = Color8(191, 143, 255)
const SHIELD_DARK: Color = Color8(111, 0, 255)
const CORE_LIGHT: Color = Color8(242, 223, 255)
const PIXEL: float = 3.0

## Return the grid-aligned half-width of a circular row sampled at its center.
## Requires a positive radius/grid size. Rows outside the circle have zero width.
static func row_width(radius: float, row_center: float, grid: float) -> float:
	var half_width: float = sqrt(maxf(0.0, radius * radius - row_center * row_center))
	return floorf(half_width / grid) * grid

## Draw a filled pixel disk with an inner rim. Radius is a positive multiple of grid.
## The outer grid approximates the circular footprint within one pixel.
static func draw_disk(
	canvas: CanvasItem, center: Vector2, radius: float, grid: float,
	fill: Color, rim: Color
) -> void:
	var rows: int = roundi(2.0 * radius / grid)
	for row: int in rows:
		var top: float = -radius + float(row) * grid
		var mid: float = top + grid * 0.5
		var width: float = row_width(radius, mid, grid)
		if width <= 0.0:
			continue
		var inner: float = maxf(0.0, minf(width, minf(
			row_width(radius, mid - grid, grid), row_width(radius, mid + grid, grid)
		)) - grid)
		var origin: Vector2 = center + Vector2(-width, top)
		if inner > 0.0:
			canvas.draw_rect(Rect2(center + Vector2(-inner, top), Vector2(inner * 2.0, grid)), fill)
		canvas.draw_rect(Rect2(origin, Vector2(width - inner, grid)), rim)
		canvas.draw_rect(Rect2(center + Vector2(inner, top), Vector2(width - inner, grid)), rim)

## Draw a square pixel at a snapped local location, with no filtering or antialiasing.
static func draw_pixel(canvas: CanvasItem, center: Vector2, color: Color) -> void:
	var position: Vector2 = center.snapped(Vector2.ONE * PIXEL)
	canvas.draw_rect(Rect2(position - Vector2.ONE * PIXEL * 0.5, Vector2.ONE * PIXEL), color)

## Draw a stepped tether between two world-aligned local endpoints. Bright pulses travel
## along its axis toward the start (collection) or toward the end (enhancement).
static func draw_tether(
	canvas: CanvasItem, start: Vector2, finish: Vector2, elapsed: float,
	alpha: float = 1.0, toward_start: bool = true
) -> void:
	var displacement: Vector2 = finish - start
	var length: float = displacement.length()
	var steps: int = maxi(1, ceili(maxf(absf(displacement.x), absf(displacement.y)) / PIXEL))
	var previous: Vector2 = Vector2.INF
	for index: int in range(steps + 1):
		var fraction: float = float(index) / float(steps)
		var point: Vector2 = start.lerp(finish, fraction).snapped(Vector2.ONE * PIXEL)
		if point == previous:
			continue
		previous = point
		var flow: float = elapsed * (150.0 if toward_start else -150.0)
		var bright: bool = fposmod(fraction * length + flow, 54.0) < 12.0
		var color: Color = Color(SHIELD_LIGHT if bright else SHIELD_DARK,
			alpha * (0.95 if bright else 0.70))
		draw_pixel(canvas, point, color)

## Draw the growing laser charge ball and independent inward-moving purple pixels.
## Fraction is clamped to [0, 1]; the effect is cosmetic and creates no collision.
static func draw_charge(
	canvas: CanvasItem, center: Vector2, fraction: float, elapsed: float
) -> void:
	var charge: float = clampf(fraction, 0.0, 1.0)
	var radius: float = PIXEL * roundf(lerpf(1.0, 5.0, charge))
	var count: int = roundi(lerpf(16.0, 36.0, charge))
	for index: int in count:
		var phase: float = fposmod(elapsed * (0.85 + float(index % 5) * 0.12)
			+ float(index) * 0.618034, 1.0)
		var angle: float = float(index) * 2.399963 + phase * 0.45
		var distance: float = lerpf(radius + 30.0, radius * 0.5, pow(phase, 1.4))
		var color: Color = SHIELD_LIGHT if index % 4 == 0 else SHIELD_DARK
		draw_pixel(canvas, center + Vector2.from_angle(angle) * distance,
			Color(color, (1.0 - phase) * (0.4 + charge * 0.5)))
	draw_disk(canvas, center, radius, PIXEL, SHIELD_LIGHT, SHIELD_DARK)
	var core_radius: float = PIXEL * maxf(1.0, roundf(radius / PIXEL * 0.4))
	draw_disk(canvas, center, core_radius, PIXEL, CORE_LIGHT, SHIELD_LIGHT)
	draw_pixel(canvas, center, CORE_LIGHT)

## Draw a bright, rigid beam with independent forward-streaming pixel particles.
## All particles and layers stay within the provided physical width; elapsed is firing time.
static func draw_beam(
	canvas: CanvasItem, start: Vector2, length: float, width: float, elapsed: float
) -> void:
	var half_width: float = width * 0.5
	canvas.draw_rect(Rect2(start - Vector2(0.0, half_width), Vector2(length, width)),
		Color(SHIELD_DARK, 0.82))
	canvas.draw_rect(Rect2(start - Vector2(0.0, 7.0), Vector2(length, 14.0)),
		Color(SHIELD_LIGHT, 0.95))
	canvas.draw_rect(Rect2(start - Vector2(0.0, 3.0), Vector2(length, 6.0)),
		Color("#fff2ff"))
	# Different speeds, phases and row offsets avoid a uniform scrolling stripe.
	for index: int in maxi(1, roundi(length / 15.0)):
		var speed: float = 300.0 + float(index % 7) * 55.0
		var x: float = fposmod(float(index) * 79.618 + elapsed * speed, length - PIXEL)
		var row: int = posmod(index * 11, 8) - 4
		var y: float = clampf(float(row) * PIXEL, -half_width, half_width - PIXEL)
		var opacity: float = 0.55 + 0.4 * absf(sin(elapsed * 21.0 + float(index)))
		var tone: Color = CORE_LIGHT if index % 3 == 0 else SHIELD_LIGHT
		canvas.draw_rect(Rect2(start + Vector2(floorf(x / PIXEL) * PIXEL, y),
			Vector2(PIXEL, PIXEL)), Color(tone, opacity))
