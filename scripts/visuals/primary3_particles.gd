extends Node2D

const PIXEL: float = 3.0
# Sampled from the existing player/dash laser palette.
const BLUE_LIGHT: Color = Color8(73, 155, 255)
const BLUE_CORE: Color = Color8(156, 200, 255)

@export var beam_length: float = 2200.0
@export var beam_width: float = 24.0
var elapsed: float = 0.0
@export var fizzle_length: float = 95.0

## Advance only while the parent's beam is visible; delta is nonnegative elapsed time.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	elapsed += delta
	queue_redraw()


## Draw a purely cosmetic blue particle layer pointing along local +X.
## In the player scene the layer rotates -90 degrees to follow the existing muzzle.
func _draw() -> void:
	draw_stream(self, Vector2.ZERO, beam_length, beam_width, elapsed, BLUE_LIGHT, BLUE_CORE,
		fizzle_length)
	draw_fizzle()


## Draw a small sputtering, widening stream of pixels over the tapered endpoint.
## All sparks remain inside the purchased maximum length and fade as they reach it.
func draw_fizzle() -> void:
	var length: float = minf(fizzle_length, beam_length)
	for index: int in Settingscontrol.particle_count(20):
		var progress: float = fposmod(elapsed * (2.0 + float(index % 5) * 0.2)
			+ float(index) * 0.137, 1.0)
		var x: float = beam_length - length + (length - PIXEL) * progress
		var side: float = -1.0 if index % 2 == 0 else 1.0
		var y: float = side * (beam_width * 0.25 + float(index % 6) * PIXEL * progress)
		var spark: Rect2 = Rect2(Vector2(floorf(x / PIXEL) * PIXEL,
			floorf(y / PIXEL) * PIXEL), Vector2.ONE * PIXEL)
		draw_rect(spark, Color(BLUE_CORE if index % 3 == 0 else BLUE_LIGHT,
			(1.0 - progress) * 0.8))


## Return one grid-aligned, forward-streaming particle inside the given +X beam footprint.
## Length and width must be at least one pixel; index is nonnegative and time is in seconds.
static func particle_rect(index: int, length: float, width: float, time: float) -> Rect2:
	var speed: float = 300.0 + float(index % 7) * 55.0
	var travel: float = maxf(length - PIXEL, PIXEL)
	var x: float = minf(fposmod(float(index) * 79.618 + time * speed, travel), length - PIXEL)
	var row: int = posmod(index * 11, 8) - 4
	var y: float = clampf(float(row) * PIXEL, -width * 0.5, width * 0.5 - PIXEL)
	return Rect2(Vector2(floorf(x / PIXEL) * PIXEL, y), Vector2.ONE * PIXEL)


## Draw identical independently streaming particles for either player's or enemy's palette.
## Start is the local muzzle; length/width are positive, at least one pixel. No collision.
static func draw_stream(
	canvas: CanvasItem, start: Vector2, length: float, width: float, time: float,
	light: Color, bright: Color, end_fade: float = 0.0
) -> void:
	for index: int in Settingscontrol.particle_count(maxi(1, roundi(length / 15.0))):
		var rect: Rect2 = particle_rect(index, length, width, time)
		rect.position += start
		var opacity: float = 0.55 + 0.4 * absf(sin(time * 21.0 + float(index)))
		# Keep ordinary stream particles from drawing an abrupt bright end.
		if end_fade > 0.0:
			opacity *= clampf((length - (rect.position.x - start.x)) / end_fade, 0.0, 1.0)
		var tone: Color = bright if index % 3 == 0 else light
		canvas.draw_rect(rect, Color(tone, opacity))
