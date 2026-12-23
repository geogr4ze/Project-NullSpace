extends Control

const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const HealthBarMotion = preload("res://scripts/visuals/health_bar_motion.gd")
const WIDTH: float = 840.0
const TYPE_SPEED: float = 110.0
const READ_SECONDS: float = 0.5

var frame: Control
var content: Control
var clip: Control
var scan_line: ColorRect
var gauge: Control
var percentage: Label
var labels: Array[Label] = []
var targets: Array[String] = []
var typed: Array[int] = []
var logical_size: Vector2
var fraction: float = 0.0
var target_fraction: float = 0.0
var reveal_fraction: float = 0.0
var typing_credit: float = 0.0
var cursor_time: float = 0.0
var read_time: float = 0.0
var resources_ready: bool = false
var campaign: bool = false
var new_campaign: bool = false
var transition: Tween

## Construct the centered, input-transparent hologram and its HUD-style progress gauge.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 3
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	content = Control.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hologram: Dictionary = Hologram.attach(frame, content)
	clip = hologram.clip
	scan_line = hologram.line
	labels.append(_make_label(34, UITheme.BLUE))
	gauge = Control.new()
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gauge.draw.connect(_draw_gauge)
	content.add_child(gauge)
	percentage = _make_label(25, Color.WHITE)
	var bold_font: FontVariation = FontVariation.new()
	bold_font.base_font = UITheme.FONT
	bold_font.variation_opentype = {
		TextServerManager.get_primary_interface().name_to_tag("wght"): 700
	}
	percentage.add_theme_font_override("font", bold_font)
	labels.append(_make_label(23, UITheme.TEXT))
	labels.append(_make_label(21, UITheme.MUTED))
	labels.append(_make_label(22, UITheme.TEXT))
	get_viewport().size_changed.connect(_layout)
	hide()
	set_process(false)

## Create a centered text line with an outline that stays readable over shared space art.
func _make_label(font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_override("font", UITheme.FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", UITheme.INK)
	label.add_theme_constant_override("outline_size", 3)
	content.add_child(label)
	return label

## Reset visual progress and typewriter state for a campaign or sandbox load.
## Campaign metadata describe the already selected and validated save, not speculative I/O.
func begin(is_campaign: bool, slot: int, wave: int, is_new: bool, quote: String) -> void:
	campaign = is_campaign
	new_campaign = is_new
	logical_size = Vector2(WIDTH, 295.0 if campaign else 208.0)
	targets.assign(["Preparing ship...", "", "", quote])
	if campaign:
		targets[1] = "Save slot %02d  •  %sWave %d" % [
			slot, "New campaign  •  " if is_new else "", wave]
		targets[2] = "Loading campaign scene and resources"
	typed.assign([0, 0, 0, 0])
	for label: Label in labels:
		label.text = ""
	labels[1].visible = campaign
	labels[2].visible = campaign
	fraction = 0.0
	target_fraction = 0.0
	typing_credit = 0.0
	cursor_time = 0.0
	read_time = 0.0
	resources_ready = false
	percentage.text = "0%"
	show()
	_layout()
	_set_reveal(0.0)
	transition = Hologram.animate(self, _set_reveal, 0.0, 1.0)
	set_process(true)

## Fit the complete block around the viewport center; reserve stable text and gauge positions.
func _layout() -> void:
	if logical_size == Vector2.ZERO:
		return
	Hologram.center(frame, get_viewport_rect().size, logical_size)
	content.size = logical_size
	_place(labels[0], 0.0, 50.0)
	_place(gauge, 62.0, 54.0)
	_place(percentage, 62.0, 54.0)
	if campaign:
		_place(labels[1], 128.0, 34.0)
		_place(labels[2], 166.0, 34.0)
	_place(labels[3], 211.0 if campaign else 124.0, 84.0)
	_set_reveal(reveal_fraction)
	gauge.queue_redraw()

## Place a full-width centered element in the logical layout, with fixed horizontal padding.
func _place(control: Control, top: float, height: float) -> void:
	control.position = Vector2(12.0, top)
	control.size = Vector2(WIDTH - 24.0, height)

## Apply the shared scanning reveal using the current display-scaled border.
func _set_reveal(value: float) -> void:
	reveal_fraction = value
	var border: int = PixelAlignment.border_width(
		get_viewport().get_final_transform() * frame.get_global_transform_with_canvas())
	Hologram.apply_clip(clip, content, scan_line, logical_size, value, border)

## Retarget the visual fraction with actual ResourceLoader progress; never move backward.
func set_progress(progress: float) -> void:
	target_fraction = maxf(target_fraction, clampf(progress, 0.0, 1.0))

## Mark successful resource loading and replace the campaign operation with its real next step.
func mark_ready() -> void:
	resources_ready = true
	set_progress(1.0)
	if campaign:
		targets[2] = ("Resources ready — preparing new campaign" if new_campaign
			else "Resources ready — preparing saved ship")
		typed[2] = 0

## Advance the smooth HUD-style bar and type text in order, with a single blinking cursor.
## Resource loading remains asynchronous; a short read interval begins only after full text.
func _process(delta: float) -> void:
	fraction = HealthBarMotion.advance(fraction, target_fraction, 1.0, delta)
	percentage.text = "%d%%" % floori(fraction * 100.0)
	gauge.queue_redraw()
	cursor_time += delta
	typing_credit += delta * TYPE_SPEED
	var active: int = -1
	for index: int in targets.size():
		if targets[index].is_empty():
			continue
		var count: int = mini(floori(typing_credit), targets[index].length() - typed[index])
		typed[index] += count
		typing_credit -= count
		if typed[index] < targets[index].length():
			active = index
			break
	if active == -1:
		typing_credit = 0.0
		if resources_ready and fraction == 1.0:
			read_time += delta
		active = targets.size() - 1
	for index: int in labels.size():
		var cursor: String = "_" if index == active and fmod(cursor_time, 0.8) < 0.45 else ""
		labels[index].text = targets[index].left(typed[index]) + cursor

## Draw a pixel-aligned square frame, dark track and smoothly animated blue fill.
## No proximity fading is applied on the loading screen.
func _draw_gauge() -> void:
	var transform: Transform2D = (
		get_viewport().get_final_transform() * gauge.get_global_transform_with_canvas())
	var border: int = PixelAlignment.border_width(transform)
	var bounds: Rect2 = PixelAlignment.snap_rect(Rect2(Vector2.ZERO, gauge.size), transform)
	gauge.draw_rect(bounds, UITheme.INK)
	gauge.draw_rect(bounds.grow(-1.0), UITheme.FRAME)
	var track: Rect2 = bounds.grow(-border)
	gauge.draw_rect(track, Color("#343943"))
	var fill: Rect2 = Rect2(track.position, Vector2(track.size.x * fraction, track.size.y))
	if fill.size.x > 0.0:
		gauge.draw_rect(fill, UITheme.BLUE.darkened(0.28))
		gauge.draw_rect(Rect2(fill.position, Vector2(fill.size.x, 4.0)), UITheme.BLUE)

## Return whether actual loading and the bounded text presentation have both completed.
func ready_to_enter() -> bool:
	return resources_ready and read_time >= READ_SECONDS

## Retract the hologram before entering the loaded scene, without changing gameplay state.
func retract() -> void:
	if transition != null and transition.is_valid():
		transition.kill()
	transition = Hologram.animate(self, _set_reveal, reveal_fraction, 0.0)
	await transition.finished
	dismiss()

## Hide immediately on failure or after retraction; stop presentation updates.
func dismiss() -> void:
	if transition != null and transition.is_valid():
		transition.kill()
	hide()
	set_process(false)
