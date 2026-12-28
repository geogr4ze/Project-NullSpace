extends Node2D

# Original faction pixel artwork. Coordinates are on a 4 px grid; +X is forward.
const PIXEL: float = 4.0
const ORIGIN := Vector2i(-40, -28)
const SIZE := Vector2i(80, 56)
const ARMOR: Array[Rect2i] = [
	Rect2i(-35, -23, 64, 8), Rect2i(-29, -26, 47, 3),
	Rect2i(-38, -19, 71, 8), Rect2i(-25, -11, 16, 6),
	Rect2i(-35, 15, 64, 8), Rect2i(-29, 23, 47, 3),
	Rect2i(-38, 11, 71, 8), Rect2i(-25, 5, 16, 6),
	Rect2i(-39, -5, 12, 10), Rect2i(28, -5, 11, 10)
]
const CORE := Rect2i(-11, -8, 22, 16)
const TRACTOR := Rect2i(16, -6, 12, 12)
const LAUNCHER := Rect2i(-27, -6, 12, 12)
const DARK := Color("#16141d")
const STEEL := Color("#44404c")
const LIGHT := Color("#77717f")
const VIOLET := Color("#6909e8")
const PURPLE := Color("#bd8fff")
const HOT := Color("#f1dfff")

static var hull_texture: ImageTexture
var core_fraction: float = 1.0
var system_fraction: Vector2 = Vector2.ONE
var tractor_active: bool = false
var elapsed: float = 0.0

## Create the shared nearest-filtered pixel hull once; dynamic crystal feedback is drawn separately.
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if hull_texture == null:
		hull_texture = _build_texture()

## Paint an authored grid rectangle into the centered hull image.
static func _paint(image: Image, rect: Rect2i, color: Color) -> void:
	image.fill_rect(Rect2i(rect.position - ORIGIN, rect.size), color)

## Rasterize the original armored capital ship, bright crystal and two independent weapon pods.
## No effects or background are included in the hull texture.
static func _build_texture() -> ImageTexture:
	var image: Image = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for rect: Rect2i in ARMOR:
		_paint(image, rect, DARK)
		_paint(image, rect.grow(-1), STEEL)
	for side: int in [-1, 1]:
		var y: int = -22 if side < 0 else 15
		for x: int in range(-30, 27, 8):
			_paint(image, Rect2i(x, y, 5, 2), LIGHT)
			_paint(image, Rect2i(x, y + 3, 5, 2), VIOLET)
		_paint(image, Rect2i(-33, y + 1, 2, 3), Color("#f5ef42"))
	for rect: Rect2i in [TRACTOR, LAUNCHER]:
		_paint(image, rect, DARK)
		_paint(image, rect.grow(-1), LIGHT)
		_paint(image, rect.grow(-3), VIOLET)
	_paint(image, CORE, DARK)
	_paint(image, CORE.grow(-1), VIOLET)
	_paint(image, Rect2i(-7, -7, 14, 14), PURPLE)
	_paint(image, Rect2i(-3, -6, 6, 12), HOT)
	_paint(image, Rect2i(-9, -2, 18, 4), PURPLE)
	return ImageTexture.create_from_image(image)

## Return the nonanimated authored hull for death readouts and pixel destruction.
func capture_hull() -> Texture2D:
	return hull_texture

## Convert an authored grid rectangle to hull-local world pixels.
static func world_rect(rect: Rect2i) -> Rect2:
	return Rect2(Vector2(rect.position) * PIXEL, Vector2(rect.size) * PIXEL)

## Draw the authored body, crystal fractures, subsystem condition bars and active tractor light.
func _draw() -> void:
	if hull_texture == null:
		return
	draw_texture_rect(hull_texture, Rect2(Vector2(ORIGIN) * PIXEL, Vector2(SIZE) * PIXEL), false)
	var crystal: Rect2 = world_rect(CORE).grow(-8.0)
	draw_rect(crystal, Color(PURPLE, (1.0 - core_fraction) * (0.15 + 0.12 * sin(elapsed * 14.0))))
	if core_fraction < 0.75:
		draw_polyline(PackedVector2Array([Vector2(-24, -24), Vector2(-8, -8),
			Vector2(-12, 4), Vector2(8, 12), Vector2(20, 24)]), DARK, 3.0)
	if core_fraction < 0.4:
		draw_polyline(PackedVector2Array([Vector2(26, -20), Vector2(8, -4),
			Vector2(-3, -8), Vector2(-26, 15)]), HOT, 2.0)
	_draw_system(TRACTOR, system_fraction.x, tractor_active)
	_draw_system(LAUNCHER, system_fraction.y, false)

## Show a compact subsystem status strip and flickering disabled electronics.
func _draw_system(rect: Rect2i, fraction: float, active: bool) -> void:
	var region: Rect2 = world_rect(rect)
	var fill: Color = PURPLE if fraction > 0.0 else Color("#302733")
	draw_rect(Rect2(region.position + Vector2(5, 5), Vector2(region.size.x - 10, 4)), DARK)
	draw_rect(Rect2(region.position + Vector2(5, 5),
		Vector2((region.size.x - 10) * fraction, 4)), fill)
	if active:
		draw_rect(region.grow(-10), Color(PURPLE, 0.25 + 0.15 * sin(elapsed * 10.0)))
	elif fraction <= 0.0 and fposmod(elapsed, 0.24) < 0.08:
		draw_rect(Rect2(region.get_center(), Vector2(4, 4)), HOT)
