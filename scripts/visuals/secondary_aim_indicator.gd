extends Node2D

const DEFAULT_COLOR: Color = Color8(73, 155, 255)
const ANCHOR_COLOR: Color = Color8(160, 209, 255)
const COOLDOWN_COLOR: Color = Color8(157, 174, 196)
const CURSOR_SIZE: int = 27
const CURSOR_HOTSPOT: Vector2 = Vector2(13, 13)
const CURSOR_RADIUS: float = 19.0

var charging: bool = false
var cooling_down: bool = false
var fraction: float = 0.0
var origin: Vector2
var cursor: Vector2
var target: Vector2
var field_radius: float = 0.0

## Return the centered transparent cursor bitmap with a bright core and dark contrasting outline.
## The 27-pixel bitmap keeps CURSOR_HOTSPOT; alternate adds four diagonal pixel markers.
static func crosshair_bitmap(alternate: bool = false) -> Image:
	var bitmap: Image = Image.create(CURSOR_SIZE, CURSOR_SIZE, false, Image.FORMAT_RGBA8)
	bitmap.fill(Color.TRANSPARENT)
	var outline: Color = Color8(5, 12, 26, 255)
	var edge: Color = Color8(0, 115, 255)
	var highlight: Color = Color8(204, 233, 255)
	for arm: Rect2i in [
		Rect2i(11, 1, 5, 9), Rect2i(11, 17, 5, 9),
		Rect2i(1, 11, 9, 5), Rect2i(17, 11, 9, 5)
	]:
		bitmap.fill_rect(arm, outline)
		bitmap.fill_rect(arm.grow(-1), edge)
		if arm.size.x < arm.size.y:
			bitmap.fill_rect(Rect2i(arm.position + Vector2i(2, 1), Vector2i(1, 7)), highlight)
		else:
			bitmap.fill_rect(Rect2i(arm.position + Vector2i(1, 2), Vector2i(7, 1)), highlight)
	bitmap.fill_rect(Rect2i(11, 11, 5, 5), outline)
	bitmap.fill_rect(Rect2i(12, 12, 3, 3), highlight)
	if alternate:
		# Diagonal markers fit inside the native cursor and clear the external charge ring.
		for corner: Vector2i in [
			Vector2i(4, 4), Vector2i(18, 4), Vector2i(4, 18), Vector2i(18, 18)
		]:
			var marker: Rect2i = Rect2i(corner, Vector2i(5, 5))
			bitmap.fill_rect(marker, outline)
			bitmap.fill_rect(marker.grow(-1), DEFAULT_COLOR)
			bitmap.set_pixelv(corner + Vector2i(2, 2), highlight)
	return bitmap

## Build a native cursor texture for primary or alternate mode with the same centered aim point.
static func crosshair_texture(alternate: bool = false) -> ImageTexture:
	return ImageTexture.create_from_image(crosshair_bitmap(alternate))

## Keep indicators upright in world space and above the ship without intercepting mouse input.
func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	global_rotation = 0.0
	# Keep the cursor preview readable above battlefield postprocessing and mine art.
	z_index = 102

## Update the charge ring and destination preview in world coordinates.
## radius zero denotes a dash; a positive radius previews the gravity field.
func update_preview(
		ship_position: Vector2, mouse_position: Vector2, landing_position: Vector2,
		progress: float, radius: float
	) -> void:
	origin = ship_position
	cursor = mouse_position
	target = landing_position
	fraction = clampf(progress, 0.0, 1.0)
	field_radius = maxf(radius, 0.0)
	charging = true
	cooling_down = false
	queue_redraw()

## Reuse the charge ring for the selected ability's recovery; no landing preview is drawn.
## remaining/duration are seconds; hide the ring once elapsed or if duration is invalid.
func update_cooldown(mouse_position: Vector2, remaining: float, duration: float) -> void:
	if remaining <= 0.00001 or duration <= 0.0:
		clear_preview()
		return
	cursor = mouse_position
	fraction = clampf(1.0 - remaining / duration, 0.0, 1.0)
	charging = false
	cooling_down = true
	field_radius = 0.0
	queue_redraw()

## Hide both the charge and recovery indicators on readiness, cancellation or death.
func clear_preview() -> void:
	if charging or cooling_down:
		charging = false
		cooling_down = false
		fraction = 0.0
		field_radius = 0.0
		queue_redraw()

## Draw the selected ring with screen-pixel spacing so it clears the native cursor when resized.
## Charge uses bright blue; cooldown uses a distinct muted slate-blue arc.
func _draw_cursor_ring(color: Color) -> void:
	var screen_scale: Vector2 = get_screen_transform().get_scale().abs()
	var pixel_scale: float = maxf(minf(screen_scale.x, screen_scale.y), 0.001)
	var radius: float = CURSOR_RADIUS / pixel_scale
	var center: Vector2 = to_local(cursor)
	draw_arc(center, radius, 0.0, TAU, 48, Color8(5, 12, 26, 230), 5.0 / pixel_scale, true)
	draw_arc(center, radius, 0.0, TAU, 48, Color(color, 0.30), 3.0 / pixel_scale, true)
	if fraction > 0.0:
		draw_arc(
			center, radius, -PI * 0.5, -PI * 0.5 + TAU * fraction,
			48, color, 3.0 / pixel_scale, true
		)

## Render one contextual ring; only charging draws a projected destination and field boundary.
func _draw() -> void:
	if not charging and not cooling_down:
		return
	if cooling_down:
		_draw_cursor_ring(COOLDOWN_COLOR)
		return
	var color: Color = ANCHOR_COLOR if field_radius > 0.0 else DEFAULT_COLOR
	_draw_cursor_ring(color)
	var local_target: Vector2 = to_local(target)
	draw_dashed_line(to_local(origin), local_target, Color(color, 0.5), 1.0, 7.0, true)
	draw_arc(local_target, 9.0, 0.0, TAU, 24, color, 1.0, true)
	if field_radius > 0.0:
		draw_arc(local_target, field_radius, 0.0, TAU, 64, Color(color, 0.28), 1.0, true)
