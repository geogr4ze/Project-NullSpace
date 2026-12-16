extends Node2D

const DEFAULT_COLOR: Color = Color8(0, 115, 255)
const ANCHOR_COLOR: Color = Color8(96, 165, 250)
const CURSOR_RADIUS: float = 15.0

var charging: bool = false
var fraction: float = 0.0
var origin: Vector2
var cursor: Vector2
var target: Vector2
var field_radius: float = 0.0

## Create a sharp, transparent 21-pixel crosshair texture with a centered aim point.
static func crosshair_texture() -> ImageTexture:
	var bitmap: Image = Image.create(21, 21, false, Image.FORMAT_RGBA8)
	bitmap.fill(Color.TRANSPARENT)
	var outline: Color = Color8(8, 25, 54, 230)
	var highlight: Color = Color8(160, 209, 255)
	for arm: Rect2i in [
		Rect2i(9, 1, 3, 7), Rect2i(9, 13, 3, 7),
		Rect2i(1, 9, 7, 3), Rect2i(13, 9, 7, 3)
	]:
		bitmap.fill_rect(arm, outline)
		if arm.size.x < arm.size.y:
			bitmap.fill_rect(Rect2i(arm.position + Vector2i(1, 1), Vector2i(1, 5)), highlight)
		else:
			bitmap.fill_rect(Rect2i(arm.position + Vector2i(1, 1), Vector2i(5, 1)), highlight)
	bitmap.set_pixel(10, 10, highlight)
	return ImageTexture.create_from_image(bitmap)

## Keep indicators upright in world space and above the ship without intercepting mouse input.
func _ready() -> void:
	top_level = true
	global_position = Vector2.ZERO
	global_rotation = 0.0
	z_index = 10

## Update the transient charge ring and destination preview in world coordinates.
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
	queue_redraw()

## Hide all charge visuals on release, cancellation or death.
func clear_preview() -> void:
	if charging:
		charging = false
		queue_redraw()

## Draw an incomplete arc around the crosshair and the projected endpoint only while charging.
func _draw() -> void:
	if not charging:
		return
	var color: Color = ANCHOR_COLOR if field_radius > 0.0 else DEFAULT_COLOR
	var local_cursor: Vector2 = to_local(cursor)
	var local_target: Vector2 = to_local(target)
	draw_arc(local_cursor, CURSOR_RADIUS, 0.0, TAU, 40, Color(color, 0.25), 2.0, true)
	if fraction > 0.0:
		draw_arc(
			local_cursor, CURSOR_RADIUS, -PI * 0.5, -PI * 0.5 + TAU * fraction,
			40, color, 2.0, true
		)
	draw_dashed_line(to_local(origin), local_target, Color(color, 0.5), 1.0, 7.0, true)
	draw_arc(local_target, 9.0, 0.0, TAU, 24, color, 1.0, true)
	if field_radius > 0.0:
		draw_arc(local_target, field_radius, 0.0, TAU, 64, Color(color, 0.28), 1.0, true)
