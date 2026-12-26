extends Node2D

const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")

const PlayerShip = preload("res://scripts/player.gd")
const Glyphs = preload("res://scripts/visuals/hud_glyphs.gd")

signal shop_row_changed(row_y: float)
const FONT = UITheme.FONT
const TRANSITION_SECONDS: float = 0.30
const COUNTER_SHIFT: float = 52.0
const SHIELD_ROW_SHIFT: float = 52.0
const COUNTER_ORIGIN_Y: float = 130.0
const COUNTER_SPACING: float = 41.0
const SHOP_GAP: float = 12.0
const COUNTER_FONT_SIZE: int = 31
const BAR_NUMBER_WEIGHT: int = 700
const FPS_SAMPLE_SECONDS: float = 0.25
const FPS_FONT_SIZE: int = 25
const FPS_GAP: float = 12.0
const BAR_NUMBER_OUTLINE: int = 3
const BAR_NUMBER_COLOR := Color.WHITE
const ICON_ORIGIN_X: float = 20.0
const BAR_ORIGIN_X: float = 59.0
const ICON_SIZE: float = 30.0
const HEARTBEAT_THRESHOLD: float = 0.8
const HEARTBEAT_MIN_BPM: float = 72.0
const HEARTBEAT_MAX_BPM: float = 172.0
const REGEN_SECONDS: float = 0.40
const DAMAGE_HOLD_SECONDS: float = 0.25
const DAMAGE_DRAIN_SECONDS: float = 0.40
const DAMAGE_FLASH_SECONDS: float = 0.18
const OVERHEAT_PULSE_SECONDS: float = 1.0
const STEAM_INTERVAL: float = 0.18
const STEAM_PIXEL_COUNT: int = 4
const STEAM_LIFETIME: float = STEAM_INTERVAL * STEAM_PIXEL_COUNT
const STEAM_RISE: float = 15.0
const BROKEN_SHIELD_ICON: int = Glyphs.Kind.BROKEN_SHIELD
const MIN_OPACITY: float = 0.36
const NEAR_DISTANCE: float = 120.0
const FAR_DISTANCE: float = 240.0
const GREEN := Color("#57c77b")
const BLUE := Color("#499bff")
const HEALTH_LOSS := Color("#e86b65")
const SHIELD_LOSS := Color("#a1d9ff")
const HEAT := Color("#f0ac62")
const OVERHEAT_RED := Color("#f05a58")
const STEAM_TINT := Color("#d8dce3")
const INK := Color("#101318")
const FRAME := Color("#747b86")
const TRACK := Color("#343943")
const TEXT := Color("#e9edf3")
const COUNTER_COLORS: Array[Color] = [BLUE, Color("#e2bc67"), TEXT]
const BAR_POSITIONS: Array[Vector2] = [
	Vector2(BAR_ORIGIN_X, 20), Vector2(BAR_ORIGIN_X, 76), Vector2(BAR_ORIGIN_X, 128)
]
const BAR_SIZES: Array[Vector2] = [Vector2(342, 52), Vector2(286, 50), Vector2(246, 50)]


# Display-only state shared by hull and shield. Actual game values never change here.
class VitalDisplay:
	var points: int = 0
	var capacity: int = 1
	var fill_fraction: float = 0.0
	var trail_fraction: float = 0.0
	var recovery_start: float = 0.0
	var recovery_elapsed: float = REGEN_SECONDS
	var damage_start: float = 0.0
	var damage_elapsed: float = DAMAGE_HOLD_SECONDS + DAMAGE_DRAIN_SECONDS

	## Initialize to the supplied capacity and live points, clearing any stale animations.
	func reset(current_points: int, maximum_points: int) -> void:
		capacity = maxi(maximum_points, 1)
		points = clampi(current_points, 0, capacity)
		fill_fraction = float(points) / capacity
		trail_fraction = fill_fraction
		recovery_start = fill_fraction
		recovery_elapsed = REGEN_SECONDS
		damage_start = fill_fraction
		damage_elapsed = DAMAGE_HOLD_SECONDS + DAMAGE_DRAIN_SECONDS

	## Sample live points and progress visual animations in elapsed seconds.
	## Damage snaps the solid fill to the true value and preserves the lost segment;
	## healing eases from the displayed fill. A capacity change resets the fraction.
	func advance(current_points: int, maximum_points: int, delta: float) -> void:
		if capacity != maxi(maximum_points, 1):
			reset(current_points, maximum_points)
			return
		var next_points: int = clampi(current_points, 0, capacity)
		var target: float = float(next_points) / capacity
		if next_points < points:
			damage_start = maxf(trail_fraction, float(points) / capacity)
			damage_elapsed = 0.0
			fill_fraction = target
			recovery_start = target
			recovery_elapsed = REGEN_SECONDS
		elif next_points > points:
			recovery_start = fill_fraction
			recovery_elapsed = 0.0
		points = next_points
		recovery_elapsed = minf(REGEN_SECONDS, recovery_elapsed + delta)
		fill_fraction = lerpf(recovery_start, target,
			smoothstep(0.0, REGEN_SECONDS, recovery_elapsed))
		damage_elapsed = minf(DAMAGE_HOLD_SECONDS + DAMAGE_DRAIN_SECONDS,
			damage_elapsed + delta)
		var trail_progress: float = smoothstep(DAMAGE_HOLD_SECONDS,
			DAMAGE_HOLD_SECONDS + DAMAGE_DRAIN_SECONDS, damage_elapsed)
		trail_fraction = maxf(fill_fraction, lerpf(damage_start, fill_fraction, trail_progress))

	## Return the remaining normalized damage-icon flash, with no gameplay side effects.
	func flash_strength() -> float:
		return 1.0 - clampf(damage_elapsed / DAMAGE_FLASH_SECONDS, 0.0, 1.0)


var player: PlayerShip
var counters: Array[Label] = []
var wave_label: Label
var fps_label: Label
var fps_clock: float = 0.0
var tabs: Array[Control] = []
var transition: float = 0.0
var shield_transition: float = 0.0
var last_shop_row_y: float = -1.0
var overheat_elapsed: float = 0.0
var heart_phase: float = 0.0
var heart_scale: float = 1.0
var bar_font := FontVariation.new()
var health_display := VitalDisplay.new()
var shield_display := VitalDisplay.new()
var shutdown_fraction: float = 1.0
var shutting_down: bool = false
var training_spotlight_row: int = -1
var training_spotlight_tabs: Array[Control] = []
var row_opacity: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]

## Set HUD data sources and font family, using bold weight only for bar values.
## Preserve label nodes and click-through behavior.
## Must be called with the live player, energy/money/score labels, wave message and action tabs.
func configure(
		ship: PlayerShip, labels: Array[Label], wave: Label, controls: Array[Control]
	) -> void:
	player = ship
	last_shop_row_y = -1.0
	overheat_elapsed = 0.0
	heart_phase = 0.0
	heart_scale = 1.0
	bar_font.base_font = FONT
	bar_font.variation_opentype = {
		TextServerManager.get_primary_interface().name_to_tag("wght"): BAR_NUMBER_WEIGHT
	}
	counters = labels
	wave_label = wave
	tabs = controls
	transition = 1.0 if _should_show_heat() else 0.0
	# UI may be ready before the player initializes an already owned shield.
	shield_transition = 1.0 if Shopcontrol.bought_shield else 0.0
	health_display.reset(player.health, player.max_health)
	shield_display.reset(_shield_points(), player.max_shield)
	for label: Label in counters:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", COUNTER_FONT_SIZE)
		label.add_theme_color_override("font_color", TEXT)
		label.add_theme_color_override("font_outline_color", INK)
		label.add_theme_constant_override("outline_size", 4)
	wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_configure_fps()
	_layout_counters()

## Attach an optional FPS counter beside hull HP in the same local HUD coordinate system.
## Exactly the health row's font, outline and proximity opacity are reused.
func _configure_fps() -> void:
	fps_label = Label.new()
	fps_label.name = "FPSCounter"
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.add_theme_font_override("font", bar_font)
	fps_label.add_theme_font_size_override("font_size", FPS_FONT_SIZE)
	fps_label.add_theme_color_override("font_color", BAR_NUMBER_COLOR)
	fps_label.add_theme_color_override("font_outline_color", INK)
	fps_label.add_theme_constant_override("outline_size", BAR_NUMBER_OUTLINE)
	fps_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(fps_label)
	Settingscontrol.changed.connect(_refresh_fps_preference)
	_refresh_fps_preference("all")


## Show only the enabled telemetry and sample immediately when it becomes visible.
func _refresh_fps_preference(key: String) -> void:
	if key not in ["show_fps", "all"]:
		return
	fps_label.visible = bool(Settingscontrol.value("show_fps"))
	if fps_label.visible:
		_sample_fps()


## Update the numeric FPS and align its baseline vertically with the fixed hull bar.
func _sample_fps() -> void:
	fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	fps_label.size = Vector2(fps_label.get_combined_minimum_size().x, BAR_SIZES[0].y)
	fps_label.position = BAR_POSITIONS[0] + Vector2(BAR_SIZES[0].x + FPS_GAP, 0)
	fps_label.modulate.a = row_opacity[0]


## Advance the shield ownership and heat timelines independently.
## Update visual health/shield animation, overheat warning and each row's proximity opacity.
## Convert each HUD row to viewport coordinates so proximity fading follows responsive scaling.
## Tutorial-only spotlight targets bypass proximity fading; all other rows keep their rules.
func _process(delta: float) -> void:
	if not is_instance_valid(player) or shutting_down:
		return
	var target: float = 1.0 if _should_show_heat() else 0.0
	overheat_elapsed = overheat_elapsed + delta if player.primary3_overheated else 0.0
	health_display.advance(player.health, player.max_health, delta)
	_advance_heartbeat(delta)
	shield_display.advance(_shield_points(), player.max_shield, delta)
	transition = move_toward(transition, target, delta / TRANSITION_SECONDS)
	var shield_target: float = 1.0 if player.shield_conf else 0.0
	shield_transition = move_toward(shield_transition, shield_target, delta / TRANSITION_SECONDS)
	_layout_counters()
	var ship_position: Vector2 = player.get_global_transform_with_canvas().origin
	var hud_transform: Transform2D = get_global_transform_with_canvas()
	for index: int in 3:
		var area := Rect2(Vector2(ICON_ORIGIN_X, _bar_position(index).y),
			Vector2(BAR_ORIGIN_X - ICON_ORIGIN_X + BAR_SIZES[index].x,
				BAR_SIZES[index].y))
		row_opacity[index] = 1.0 if index == training_spotlight_row else _ease_opacity(
			row_opacity[index], hud_transform * area, ship_position, delta)
	if fps_label.visible:
		fps_label.modulate.a = row_opacity[0]
		fps_clock += delta
		if fps_clock >= FPS_SAMPLE_SECONDS:
			fps_clock = 0.0
			_sample_fps()
	for index: int in counters.size():
		var label: Label = counters[index]
		var area := Rect2(Vector2(ICON_ORIGIN_X, label.position.y),
			Vector2(label.size.x + BAR_ORIGIN_X - ICON_ORIGIN_X, label.size.y))
		row_opacity[index + 3] = 1.0 if index + 3 == training_spotlight_row else _ease_opacity(
			row_opacity[index + 3], hud_transform * area, ship_position, delta
		)
		label.modulate.a = row_opacity[index + 3]
	wave_label.self_modulate.a = _ease_opacity(
		wave_label.self_modulate.a,
		wave_label.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, wave_label.size),
		ship_position, delta
	)
	for tab: Control in tabs:
		var bounds: Rect2 = tab.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, tab.size)
		tab.modulate.a = 1.0 if tab in training_spotlight_tabs else _ease_opacity(
			tab.modulate.a, bounds.abs(), ship_position, delta)
	queue_redraw()

## Place counters below the bars and publish the matching shop row only when it changes.
## The independent shop retraction tween remains horizontal, even as this row moves.
func _layout_counters() -> void:
	var offset: float = COUNTER_SHIFT * smoothstep(0.0, 0.60, transition)
	offset -= _missing_shield_space()
	for index: int in counters.size():
		var label: Label = counters[index]
		label.position = Vector2(BAR_ORIGIN_X,
			COUNTER_ORIGIN_Y + index * COUNTER_SPACING + offset)
		label.size = label.get_combined_minimum_size()
	if not counters.is_empty():
		var score: Label = counters[-1]
		var row_y: float = score.position.y + score.size.y + SHOP_GAP
		if not is_equal_approx(row_y, last_shop_row_y):
			last_shop_row_y = row_y
			shop_row_changed.emit(row_y)

## Keep heat visible for Mode 3 or any positive residual heat in another mode.
func _should_show_heat() -> bool:
	return Modecontrol.mode == Modecontrol.PRIMARY3 or player.laser_heat > 0.0

## Return the shared icon/bar tint. Only a real laser lockout pulses from red to amber.
func _heat_tint() -> Color:
	if not player.primary3_overheated:
		return HEAT
	var pulse: float = 0.5 + 0.5 * cos(TAU * overheat_elapsed / OVERHEAT_PULSE_SECONDS)
	return HEAT.lerp(OVERHEAT_RED, pulse)

## Return the number of live steam pixels, capped to the short emission window.
## Stop emitting immediately when the player's actual lockout clears.
func _steam_pixel_count() -> int:
	if not player.primary3_overheated:
		return 0
	return mini(STEAM_PIXEL_COUNT, floori(overheat_elapsed / STEAM_INTERVAL) + 1)

## Return a pixel-aligned steam puff rectangle for normalized lifetime progress.
## Alternate lateral drift by emission index so successive puffs do not form a rigid line.
static func _steam_pixel_bounds(origin: Vector2, progress: float, emission: int) -> Rect2:
	var direction: float = -1.0 if emission % 2 == 0 else 1.0
	var drift: float = direction * (2.0 + 4.0 * progress)
	var side: float = roundf(lerpf(2.0, 4.0, progress))
	var center: Vector2 = origin + Vector2(ICON_SIZE * 0.5 + drift, 4.0 - STEAM_RISE * progress)
	return Rect2((center - Vector2.ONE * side * 0.5).round(), Vector2.ONE * side)

## Return the steam tint faded by lifetime and by the heat icon's current opacity.
static func _steam_pixel_tint(progress: float, icon_alpha: float) -> Color:
	return _alpha(STEAM_TINT, 0.8 * (1.0 - clampf(progress, 0.0, 1.0)) * icon_alpha)

## Draw short-lived square steam puffs rising from the thermometer tip during lockout.
## The bounded timeline needs no particle nodes or gameplay timers; use the icon's alpha.
func _draw_steam(origin: Vector2, icon_alpha: float) -> void:
	if icon_alpha <= 0.0:
		return
	var latest: int = floori(overheat_elapsed / STEAM_INTERVAL)
	for offset: int in _steam_pixel_count():
		var emission: int = latest - offset
		var age: float = maxf(0.0, overheat_elapsed - emission * STEAM_INTERVAL)
		var progress: float = clampf(age / STEAM_LIFETIME, 0.0, 1.0)
		draw_rect(_steam_pixel_bounds(origin, progress, emission),
			_steam_pixel_tint(progress, icon_alpha))

## Return displayable shield HP; an unconfigured shield has no available protection.
func _shield_points() -> int:
	return player.shield if player.shield_conf else 0

## Return the broken glyph only for an acquired shield at zero HP.
func _shield_icon_index() -> int:
	return BROKEN_SHIELD_ICON if player.shield_conf and _shield_points() == 0 else 1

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

## Draw live numeric values alongside animated fills and the existing heat transition.
func _draw() -> void:
	if not is_instance_valid(player):
		return
	_draw_vital(0, 0, health_display, "%d / %d" % [player.health, player.max_health],
		GREEN, HEALTH_LOSS)
	if shield_transition > 0.0:
		_draw_vital(1, _shield_icon_index(), shield_display,
			"%d / %d" % [_shield_points(), player.max_shield], BLUE, SHIELD_LOSS,
			shield_transition)
	if transition > 0.0:
		var icon_alpha: float = smoothstep(0.22, 0.65, transition) * row_opacity[2] * shutdown_fraction
		var width_fraction: float = smoothstep(0.36, 1.0, transition) * shutdown_fraction
		var heat_fraction: float = clampf(player.laser_heat / maxf(player.maxoverheat, 0.001),
			0.0, 1.0)
		var heat_tint: Color = _heat_tint()
		var icon_origin: Vector2 = _bar_icon_origin(2)
		_draw_icon(2, icon_origin, heat_tint, icon_alpha)
		_draw_gauge(2, heat_fraction * shutdown_fraction,
			"%d%%" % ceili(100 * heat_fraction), heat_tint, width_fraction,
			row_opacity[2] * shutdown_fraction)
		_draw_steam(icon_origin, icon_alpha)
	for index: int in counters.size():
		var origin := Vector2(ICON_ORIGIN_X,
			counters[index].position.y + (counters[index].size.y - ICON_SIZE) * 0.5)
		_draw_icon(index + 3, origin, COUNTER_COLORS[index], row_opacity[index + 3] * shutdown_fraction)

## Return the vertical space reclaimed before the shield's expansion completes.
func _missing_shield_space() -> float:
	return SHIELD_ROW_SHIFT * (1.0 - smoothstep(0.0, 0.60, shield_transition))

## Return the current bar origin, shifting heat up when there is no shield row.
func _bar_position(index: int) -> Vector2:
	var origin: Vector2 = BAR_POSITIONS[index]
	if index == 2:
		origin.y -= _missing_shield_space()
	return origin

## Return the icon's screen-space origin centered vertically on the specified status bar.
func _bar_icon_origin(index: int) -> Vector2:
	return Vector2(ICON_ORIGIN_X,
		_bar_position(index).y + (BAR_SIZES[index].y - ICON_SIZE) * 0.5)

## Return the silent heartbeat cadence for a live hull fraction below 80 percent.
static func heartbeat_bpm(fraction: float) -> float:
	if fraction <= 0.0 or fraction >= HEARTBEAT_THRESHOLD:
		return 0.0
	return lerpf(HEARTBEAT_MIN_BPM, HEARTBEAT_MAX_BPM,
		1.0 - fraction / HEARTBEAT_THRESHOLD)

## Advance a two-pulse heartbeat using live hull HP, without changing any gameplay value.
## Reset both pulse and phase when the ship recovers or dies.
func _advance_heartbeat(delta: float) -> void:
	var fraction: float = float(player.health) / maxf(1.0, player.max_health)
	var bpm: float = heartbeat_bpm(fraction)
	if bpm == 0.0:
		heart_phase = 0.0
		heart_scale = 1.0
		return
	heart_phase = fposmod(heart_phase + delta * bpm / 60.0, 1.0)
	var first: float = sin(PI * clampf(heart_phase / 0.24, 0.0, 1.0))
	var second: float = sin(PI * clampf((heart_phase - 0.29) / 0.20, 0.0, 1.0))
	var amplitude: float = lerpf(0.14, 0.28, 1.0 - fraction / HEARTBEAT_THRESHOLD)
	heart_scale = 1.0 + amplitude * maxf(first, second * 0.65)

## Draw a vital row and its damage flash, using live numbers and display-only fill fractions.
func _draw_vital(index: int, icon_index: int, display: VitalDisplay, value: String,
		tint: Color, loss_tint: Color, progress: float = 1.0) -> void:
	var opacity: float = row_opacity[index] * shutdown_fraction
	var icon_tint: Color = tint.lerp(Color.WHITE, display.flash_strength())
	var icon_alpha: float = smoothstep(0.22, 0.65, progress) * opacity
	var width_fraction: float = smoothstep(0.36, 1.0, progress) * shutdown_fraction
	var icon_origin: Vector2 = _bar_icon_origin(index)
	var side: float = ICON_SIZE * heart_scale if index == 0 else ICON_SIZE
	icon_origin += Vector2.ONE * (ICON_SIZE - side) * 0.5
	Glyphs.draw_icon(self, icon_index, icon_origin, side, _alpha(icon_tint, icon_alpha))
	_draw_gauge(index, display.fill_fraction * shutdown_fraction, value, tint,
		width_fraction, opacity, display.trail_fraction * shutdown_fraction, loss_tint)

## Draw a gauge with independent width, solid fill and optional trailing damage segment.
## Draw bold live values directly over the fill with a subtle dark outline.
func _draw_gauge(index: int, fraction: float, value: String, tint: Color,
		width_fraction: float, opacity: float, trail_fraction: float = 0.0,
		loss_tint: Color = Color.TRANSPARENT) -> void:
	var dimensions := Vector2(BAR_SIZES[index].x * width_fraction, BAR_SIZES[index].y)
	var display_transform: Transform2D = (get_viewport().get_final_transform()
		* get_global_transform_with_canvas())
	var border: float = minf(PixelAlignment.border_width(display_transform), dimensions.y * 0.20)
	if dimensions.x <= border * 4.0 or dimensions.y <= border * 4.0:
		return
	var bounds := Rect2(_bar_position(index), dimensions)
	# Keep the expansion and vertical slide smooth; snap only when both rows have settled.
	if is_equal_approx(width_fraction, 1.0) and (
			index != 2 or shield_transition <= 0.0 or shield_transition >= 1.0):
		bounds = PixelAlignment.snap_rect(bounds, display_transform)
	draw_rect(bounds, _alpha(INK, opacity))
	draw_rect(bounds.grow(-1.0), _alpha(FRAME, opacity))
	var track: Rect2 = bounds.grow(-border)
	draw_rect(track, _alpha(TRACK, opacity))
	var solid_width: float = track.size.x * clampf(fraction, 0.0, 1.0)
	var trail_width: float = track.size.x * clampf(trail_fraction, 0.0, 1.0)
	if trail_width > solid_width:
		var loss := Rect2(track.position + Vector2(solid_width, 0),
			Vector2(trail_width - solid_width, track.size.y))
		draw_rect(loss, _alpha(loss_tint, opacity))
	if solid_width > 0.0:
		var fill := Rect2(track.position, Vector2(solid_width, track.size.y))
		draw_rect(fill, _alpha(tint.darkened(0.28), opacity))
		if solid_width > 2.0:
			draw_rect(Rect2(fill.position, Vector2(solid_width, 4)), _alpha(tint, opacity))
	var font_size: int = 25 if index == 0 else 22
	var text_width: float = bar_font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1,
		font_size).x
	if text_width + 2.0 * (BAR_NUMBER_OUTLINE + 2.0) <= track.size.x:
		var baseline := Vector2(bounds.get_center().x - text_width / 2.0,
			bounds.get_center().y + (bar_font.get_ascent(font_size)
				- bar_font.get_descent(font_size)) / 2.0)
		draw_string_outline(bar_font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, BAR_NUMBER_OUTLINE, _alpha(INK, opacity))
		draw_string(bar_font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, font_size, _alpha(BAR_NUMBER_COLOR, opacity))

## Draw a fine pixel-art icon in the status colour at the specified screen-space origin.
func _draw_icon(index: int, origin: Vector2, tint: Color, opacity: float) -> void:
	Glyphs.draw_icon(self, index, origin, ICON_SIZE, _alpha(tint, opacity))

## Return a copy of a color with its alpha multiplied by the supplied opacity.
static func _alpha(color: Color, opacity: float) -> Color:
	color.a *= opacity
	return color


## Freeze live sampling and scale only display opacity and gauge width during shutdown.
## The actual counters and all resources remain untouched.
func set_shutdown_fraction(value: float) -> void:
	shutting_down = value < 1.0
	shutdown_fraction = clampf(value, 0.0, 1.0)
	for index: int in counters.size():
		counters[index].modulate.a = row_opacity[index + 3] * shutdown_fraction
	if is_instance_valid(fps_label):
		fps_label.modulate.a = row_opacity[0] * shutdown_fraction
	queue_redraw()


## Capture the restored ship capacity and heat state before the entry animation.
## The normal HUD sampling resumes when its shared presentation fraction reaches one.
func prepare_power_up() -> void:
	health_display.reset(player.health, player.max_health)
	shield_display.reset(_shield_points(), player.max_shield)
	shield_transition = 1.0 if player.shield_conf else 0.0
	transition = 1.0 if _should_show_heat() else 0.0
	_layout_counters()
	set_shutdown_fraction(0.0)
