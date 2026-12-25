extends Node2D

const PIXEL: float = 3.0
# Sampled from the existing player/dash laser palette.
const BLUE_LIGHT: Color = Color8(73, 155, 255)
const BLUE_CORE: Color = Color8(156, 200, 255)

@export var beam_length: float = 2200.0
@export var beam_width: float = 24.0
var elapsed: float = 0.0

## Advance only while the parent's beam is visible; delta is nonnegative elapsed time.
func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	elapsed += delta
	queue_redraw()


## Draw a purely cosmetic blue particle layer pointing along local +X.
## In the player scene the layer rotates -90 degrees to follow the existing muzzle.
func _draw() -> void:
	draw_stream(self, Vector2.ZERO, beam_length, beam_width, elapsed, BLUE_LIGHT, BLUE_CORE)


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
	light: Color, bright: Color
) -> void:
	for index: int in Settingscontrol.particle_count(maxi(1, roundi(length / 15.0))):
		var rect: Rect2 = particle_rect(index, length, width, time)
		rect.position += start
		var opacity: float = 0.55 + 0.4 * absf(sin(time * 21.0 + float(index)))
		var tone: Color = bright if index % 3 == 0 else light
		canvas.draw_rect(rect, Color(tone, opacity))
