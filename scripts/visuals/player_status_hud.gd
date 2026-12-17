extends Node2D

const PlayerShip = preload("res://scripts/player.gd")
const FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")
const TRANSITION_SECONDS: float = 0.30
const COUNTER_SHIFT: float = 21.0
const MIN_OPACITY: float = 0.36
const NEAR_DISTANCE: float = 120.0
const FAR_DISTANCE: float = 240.0
const GREEN := Color("#57c77b")
const BLUE := Color("#499bff")
const HEAT := Color("#f0ac62")
const INK := Color("#101318")
const FRAME := Color("#747b86")
const TRACK := Color("#343943")
const TEXT := Color("#e9edf3")
const ICONS: Array[String] = [
	"0110110/1111111/1111111/0111110/0011100/0001000",
	"1111111/1000001/1000001/0100010/0010100/0001000",
	"0011000/0011000/0011000/0011000/0111100/0111100",
	"0001100/0011000/0111100/0011000/0110000/0100000",
	"0011100/0100010/1011101/1010101/0100010/0011100",
	"0111110/1111111/1101011/0011100/0001000/0011100"
]
const COUNTER_COLORS: Array[Color] = [BLUE, Color("#e2bc67"), TEXT]
const BAR_POSITIONS: Array[Vector2] = [Vector2(30, 10), Vector2(30, 32), Vector2(30, 51)]
const BAR_SIZES: Array[Vector2] = [Vector2(174, 19), Vector2(146, 15), Vector2(126, 15)]

var player: PlayerShip
var counters: Array[Label] = []
var wave_label: Label
var tabs: Array[Control] = []
var transition: float = 0.0
var row_opacity: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]

## Set HUD data sources, preserving label nodes and click-through behavior.
## Must be called with the live player, energy/money/score labels, wave message and action tabs.
func configure(
		ship: PlayerShip, labels: Array[Label], wave: Label, controls: Array[Control]
	) -> void:
	player = ship
	counters = labels
	wave_label = wave
	tabs = controls
	transition = 1.0 if Modecontrol.mode == Modecontrol.MODE2 else 0.0
	for label: Label in counters:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.add_theme_font_size_override("font_size", 16)
	wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layout_counters()

## Advance or reverse the same timeline on mode changes, then update each row's opacity.
## Coordinates are viewport-local so player movement near the corner does not obscure combat.
func _process(delta: float) -> void:
	if not is_instance_valid(player):
		return
	var target: float = 1.0 if Modecontrol.mode == Modecontrol.MODE2 else 0.0
	transition = move_toward(transition, target, delta / TRANSITION_SECONDS)
	_layout_counters()
	var ship_position: Vector2 = player.get_global_transform_with_canvas().origin
	for index: int in 3:
		var area := Rect2(Vector2(8, BAR_POSITIONS[index].y), Vector2(22 + BAR_SIZES[index].x, 19))
		row_opacity[index] = _ease_opacity(row_opacity[index], area, ship_position, delta)
	for index: int in counters.size():
		var label: Label = counters[index]
		var area := Rect2(Vector2(8, label.position.y), Vector2(label.size.x + 22, label.size.y))
		row_opacity[index + 3] = _ease_opacity(
			row_opacity[index + 3], area, ship_position, delta
		)
		label.modulate.a = row_opacity[index + 3]
	wave_label.self_modulate.a = _ease_opacity(
		wave_label.self_modulate.a, wave_label.get_global_rect(), ship_position, delta
	)
	for tab: Control in tabs:
		var bounds: Rect2 = tab.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, tab.size)
		tab.modulate.a = _ease_opacity(tab.modulate.a, bounds.abs(), ship_position, delta)
	queue_redraw()

## Place the three counters below the bars; start sliding before the heat bar unfolds.
func _layout_counters() -> void:
	var offset: float = COUNTER_SHIFT * smoothstep(0.0, 0.60, transition)
	for index: int in counters.size():
		var label: Label = counters[index]
		label.position = Vector2(30, 49 + index * 21 + offset)
		label.size = label.get_combined_minimum_size()

## Return eased opacity based on distance from the closest edge of the HUD element.
## A floor retains readability when the player overlaps it.
static func proximity_opacity(area: Rect2, ship_position: Vector2) -> float:
	var closest: Vector2 = ship_position.clamp(area.position, area.end)
	return lerpf(MIN_OPACITY, 1.0, smoothstep(
		NEAR_DISTANCE, FAR_DISTANCE, closest.distance_to(ship_position)
	))

## Interpolate toward proximity opacity without abrupt changes; return the next alpha.
static func _ease_opacity(
		current: float, area: Rect2, ship_position: Vector2, delta: float
	) -> float:
	return lerpf(current, proximity_opacity(area, ship_position), 1.0 - exp(-12.0 * delta))

## Draw the live health, shield and heat bars with compact pixel glyphs and numeric values.
## Heat icon appears after counters start moving; its frame grows horizontally from the left.
func _draw() -> void:
	if not is_instance_valid(player):
		return
	_draw_bar(0, float(player.health) / maxf(player.max_health, 1),
		"%d / %d" % [player.health, player.max_health], GREEN, 1.0, row_opacity[0])
	var shield_points: int = player.shield if player.shield_conf else 0
	_draw_bar(1, float(shield_points) / maxf(player.max_shield, 1),
		"%d / %d" % [shield_points, player.max_shield], BLUE, 1.0, row_opacity[1])
	if transition > 0.0:
		var icon_alpha: float = smoothstep(0.22, 0.65, transition) * row_opacity[2]
		var width_fraction: float = smoothstep(0.36, 1.0, transition)
		var heat_fraction: float = player.laser_heat / maxf(player.maxoverheat, 0.001)
		_draw_icon(2, Vector2(10, BAR_POSITIONS[2].y + 1), HEAT, icon_alpha)
		_draw_gauge(2, heat_fraction, "%d%%" % roundi(100 * heat_fraction),
			HEAT, width_fraction, row_opacity[2])
	for index: int in counters.size():
		_draw_icon(index + 3, Vector2(10, counters[index].position.y + 4),
			COUNTER_COLORS[index], row_opacity[index + 3])

## Draw one always-visible status row: its icon plus the framed gauge.
func _draw_bar(index: int, fraction: float, value: String, tint: Color,
		width_fraction: float, opacity: float) -> void:
	_draw_icon(index, Vector2(10, BAR_POSITIONS[index].y + 2), tint, opacity)
	_draw_gauge(index, fraction, value, tint, width_fraction, opacity)

## Draw a gauge whose width animates independently of actual fill; hide text until it fits.
## All geometry is screen-space and has no mouse input surface.
func _draw_gauge(index: int, fraction: float, value: String, tint: Color,
		width_fraction: float, opacity: float) -> void:
	var dimensions := Vector2(BAR_SIZES[index].x * width_fraction, BAR_SIZES[index].y)
	if dimensions.x < 5.0:
		return
	var bounds := Rect2(BAR_POSITIONS[index], dimensions)
	draw_rect(bounds, _alpha(INK, opacity))
	draw_rect(bounds.grow(-1.0), _alpha(FRAME, opacity))
	var track: Rect2 = bounds.grow(-2.0)
	draw_rect(track, _alpha(TRACK, opacity))
	var fill := Rect2(track.position, Vector2(track.size.x * clampf(fraction, 0.0, 1.0),
		track.size.y))
	draw_rect(fill, _alpha(tint.darkened(0.28), opacity))
	if fill.size.x > 2.0:
		draw_rect(Rect2(fill.position, Vector2(fill.size.x, 2)), _alpha(tint, opacity))
	var font_size: int = 13 if index == 0 else 11
	var text_width: float = FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size).x
	if text_width + 7.0 <= dimensions.x:
		var baseline := Vector2(bounds.get_center().x - text_width / 2.0,
			bounds.get_center().y + FONT.get_ascent(font_size) / 2.0 - 1.0)
		draw_string(FONT, baseline + Vector2(1, 1), value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, _alpha(INK, opacity))
		draw_string(FONT, baseline, value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, _alpha(TEXT, opacity))

## Draw a tiny icon from a pixel mask using the status colour and local opacity.
func _draw_icon(index: int, origin: Vector2, tint: Color, opacity: float) -> void:
	var rows: PackedStringArray = ICONS[index].split("/")
	for y: int in rows.size():
		for x: int in rows[y].length():
			if rows[y][x] == "1":
				draw_rect(Rect2(origin + Vector2(x * 2, y * 2), Vector2(2, 2)),
					_alpha(tint, opacity))

## Return a copy of a color with its alpha multiplied by the supplied opacity.
static func _alpha(color: Color, opacity: float) -> Color:
	color.a *= opacity
	return color
