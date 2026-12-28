extends Node2D

var auto_start: bool = false
var autoplay_generation: int = 0
var shop_available: bool = true
var ended: bool = false
var shutdown_tabs: Dictionary = {}
var pre_shutdown_ended: bool = false
var click_scale: Vector2 = Vector2(0.005, 0.005)
const SHOP_SCENE: PackedScene = preload("res://scenes/shop.tscn")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const Glyphs = preload("res://scripts/visuals/hud_glyphs.gd")
const HUD_MARGIN: float = 20.0
const BUTTON_ICON_SIZE: float = 34.0
const BUTTON_GAP: float = 10.0
const HOVER_DISTANCE: float = 10.0
const HOVER_DURATION: float = 0.1
const WAVE_SLIDE_DURATION: float = 0.5
const WAVE_TEXT_RATE: float = 22.0
var tab_bases: Dictionary = {}
var tab_shown: Dictionary = {}
var tab_hovered: Dictionary = {}
var tab_tweens: Dictionary = {}
var tab_sliding: Dictionary = {}
var click_tweens: Dictionary = {}
var click_bases: Dictionary = {}
var button_glyphs: Dictionary = {}
var minimum_border: int = 0
const UITheme = preload("res://scripts/visuals/ui_theme.gd")
var finished_wave_label: Label
var finished_wave_tween: Tween
var completed_wave_number: int = 0

## Connect wave lifecycle signals and initialize themed, independently moving tabs.
func _ready() -> void:
	finished_wave_label = Label.new()
	finished_wave_label.theme = UITheme.build(23)
	finished_wave_label.add_theme_color_override("font_color", UITheme.BLUE)
	finished_wave_label.add_theme_color_override("font_outline_color", UITheme.INK)
	finished_wave_label.add_theme_constant_override("outline_size", 4)
	finished_wave_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished_wave_label.hide()
	add_child(finished_wave_label)
	Signalbus.wave_complete.connect(on_wave_complete)
	Signalbus.shop_open_changed.connect(_on_shop_open_changed)
	Signalbus.next_wave.connect(_on_wave_started)
	Signalbus.test_mode.connect(on_test)
	Signalbus.game_over.connect(_on_game_over)
	for tab: Control in [$play_tab, $autoplay_tab, $shop_tab]:
		tab_bases[tab] = tab.position
		tab_shown[tab] = true
		tab_hovered[tab] = false
	for button: Button in [$%play_button, $%autoplay_button, $%shop_button]:
		button.set_meta("ui_sound", &"")
		click_bases[button] = button.scale
		var glyph := Node2D.new()
		glyph.name = "Glyph"
		button.add_child(glyph)
		glyph.draw.connect(_draw_button_glyph.bind(button, glyph))
		button_glyphs[button] = glyph
	_reposition_wave_tabs()
	get_viewport().size_changed.connect(_reposition_wave_tabs)
	if Wavecontrol.sandbox_mode:
		configure_sandbox()
		# Sandbox never displays the campaign wave/autoplay buttons, even on entry.
		for tab: Control in [$play_tab, $autoplay_tab]:
			_move_tab(tab, 0.0)

## Handle keyboard commands for wave, autoplay and shop controls while the run is active and shop closed.
func _process(_delta: float) -> void:
	if Wavecontrol.startup_active or ended or Shopcontrol.shop_open:
		return
	if Input.is_action_just_pressed("auto_next_wave"):
		autoplay_control()
	if Input.is_action_just_pressed("next_wave"):
		play_pause_control()
	if Input.is_action_just_pressed("shop"):
		shop_control()

## Return whether controls may start the next wave.
func _can_start() -> bool:
	return (not Wavecontrol.startup_active and not ended and not Wavecontrol.sandbox_mode
		and not Shopcontrol.shop_open and Wavecontrol.can_start_wave())


## Enable only the ordinary shop tab in the sandbox, when no selected wave is running.
## Disable campaign autoplay and invalidate its pending callbacks.
func configure_sandbox() -> void:
	auto_start = false
	autoplay_generation += 1
	_set_controls(false, false, not Wavecontrol.wave_active)

## Toggle manual play/autoplay state and start a wave when permitted; updates controls and cancellation generation.
func play_pause_control() -> void:
	if Wavecontrol.startup_active or ended or Shopcontrol.shop_open:
		return
	if auto_start:
		clicked($%play_button)
		auto_start = false
		autoplay_generation += 1
		if Wavecontrol.wave_active:
			_set_controls(false, false, false)
		else:
			_set_controls(true, true, true)
	elif _can_start():
		clicked($%play_button)
		Wavecontrol.spawn_enemy()

## Enable autoplay and start an eligible wave; ignores repeated or unavailable requests.
func autoplay_control() -> void:
	if auto_start or not _can_start():
		return
	clicked($%autoplay_button)
	auto_start = true
	Wavecontrol.spawn_enemy()

## Open the upgrade shop only between eligible waves; instantiate the shop scene and update shared state.
func shop_control() -> void:
	if Wavecontrol.startup_active or ended or not shop_available or Shopcontrol.shop_open or Wavecontrol.wave_active:
		return
	var shop: Node2D = SHOP_SCENE.instantiate() as Node2D
	if shop == null:
		push_error("Shop scene could not be instantiated.")
		return
	Shopcontrol.set_shop_open(true)
	clicked($%shop_button)
	get_parent().add_child(shop)

## Update shop availability and the visible/input-enabled state of all three controls.
func _set_controls(show_play: bool, show_auto: bool, show_shop: bool) -> void:
	shop_available = show_shop
	_set_shown($play_tab, show_play)
	_set_shown($autoplay_tab, show_auto)
	_set_shown($shop_tab, show_shop)
	_on_shop_open_changed(Shopcontrol.shop_open)

## Keep visible wave controls disabled while shopping; restore only currently eligible controls.
func _on_shop_open_changed(open: bool) -> void:
	for button: Button in [$%play_button, $%autoplay_button, $%shop_button]:
		var tab: Control = button.get_parent()
		_set_button_enabled(button, not open and not ended and bool(tab_shown[tab]))

## Lock a retracting button immediately so offscreen/hidden controls cannot intercept input.
func _set_button_enabled(button: Button, enabled: bool) -> void:
	button.disabled = not enabled
	button.mouse_filter = Control.MOUSE_FILTER_STOP if enabled else Control.MOUSE_FILTER_IGNORE
	_refresh_button_glyph(button)

## Draw the shared fine pixel-art glyph above the button's metallic stylebox.
## The child Node2D is visual only and does not alter the Button's input or signals.
func _draw_button_glyph(button: Button, glyph: Node2D) -> void:
	var kind: int = Glyphs.Kind.SHOP
	if button == $%play_button:
		kind = Glyphs.Kind.PAUSE if auto_start else Glyphs.Kind.PLAY
	elif button == $%autoplay_button:
		kind = Glyphs.Kind.AUTOPLAY
	var tint := Color("#e9edf3") if not button.disabled else Color("#747b86")
	Glyphs.draw_icon(glyph, kind, (button.size - Vector2.ONE * BUTTON_ICON_SIZE) * 0.5,
		BUTTON_ICON_SIZE, tint)

## Request a refresh of a button icon after toggling autoplay or its enabled state.
func _refresh_button_glyph(button: Button) -> void:
	var glyph: Node2D = button_glyphs.get(button) as Node2D
	if is_instance_valid(glyph):
		glyph.queue_redraw()

## Align the shop to the live HUD row without interrupting its horizontal animation.
## Its vertical position remains synchronized even while the shop is offscreen.
func set_shop_row_y(row_y: float) -> void:
	var tab: Control = $shop_tab
	var base: Vector2 = tab_bases[tab]
	base.y = row_y
	tab_bases[tab] = base
	tab.position.y = row_y

## Return the available height in the parent HUD's scaled logical coordinates.
func _hud_height() -> float:
	return get_viewport_rect().size.y / maxf(0.01, get_parent().scale.y)

## Keep wave controls docked to the bottom-left when the viewport changes size.
## They animate only vertically, independent of the counter/shop layout.
func _reposition_wave_tabs() -> void:
	_update_button_borders()
	var display_transform: Transform2D = (get_viewport().get_final_transform()
		* get_global_transform_with_canvas())
	var height: float = _hud_height()
	var play_tab: Control = $play_tab
	var auto_tab: Control = $autoplay_tab
	tab_bases[play_tab] = Vector2(HUD_MARGIN, height - play_tab.size.y - HUD_MARGIN)
	tab_bases[auto_tab] = Vector2(HUD_MARGIN + play_tab.size.x + BUTTON_GAP,
		height - auto_tab.size.y - HUD_MARGIN)
	for tab: Control in [play_tab, auto_tab]:
		var base: Vector2 = tab_bases[tab]
		tab.position.x = PixelAlignment.snap_point(base, display_transform).x
		_move_tab(tab, 0.0)
	_layout_wave_completion()
	var shop_tab: Control = $shop_tab
	_move_tab(shop_tab, 0.0)

## Position wave completion text next to the docked controls without disturbing their tweens.
func _layout_wave_completion() -> void:
	var auto_tab: Control = $autoplay_tab
	finished_wave_label.position = tab_bases[auto_tab] + Vector2(auto_tab.size.x + 18.0,
		(auto_tab.size.y - finished_wave_label.get_combined_minimum_size().y) * 0.5)

## Keep authored HUD button borders visible through fractional display scaling.
## Override private style copies so other scenes and shared resources are unaffected.
func _update_button_borders() -> void:
	var display_transform: Transform2D = (get_viewport().get_final_transform()
		* get_global_transform_with_canvas())
	var width: int = PixelAlignment.border_width(display_transform)
	if width == minimum_border:
		return
	minimum_border = width
	for button: Button in [$%play_button, $%autoplay_button, $%shop_button]:
		for state: String in ["normal", "hover", "pressed", "disabled", "focus"]:
			var style: StyleBoxFlat = button.get_theme_stylebox(state).duplicate()
			var authored_width: int = 2 if state == "focus" else 3
			style.set_border_width_all(maxi(authored_width, width))
			button.add_theme_stylebox_override(state, style)

## Set intended visibility and slide the tab only when its state actually changes.
func _set_shown(tab: Control, shown: bool) -> void:
	if bool(tab_shown[tab]) == shown:
		return
	tab_shown[tab] = shown
	if not shown:
		tab_hovered[tab] = false
	_move_tab(tab, 1.0 if tab == $shop_tab else WAVE_SLIDE_DURATION, true)

## Update hover state for a shown tab and animate its position without revealing hidden tabs.
func _set_hovered(tab: Control, hovered: bool) -> void:
	if not bool(tab_shown.get(tab, false)):
		return
	tab_hovered[tab] = hovered
	if not tab_sliding.has(tab):
		_move_tab(tab, HOVER_DURATION)

## Animate only the retreat axis: horizontal for shop, vertical for the wave controls.
## The shop's orthogonal row is controlled by the live heat/counter layout.
func _move_tab(tab: Control, duration: float, visibility_motion: bool = false) -> void:
	var horizontal: bool = tab == $shop_tab
	var base: Vector2 = tab_bases[tab]
	var target: float = base.x if horizontal else base.y
	if not bool(tab_shown[tab]):
		target = -tab.size.x - 4.0 if horizontal else _hud_height() + 4.0
	elif bool(tab_hovered[tab]) and not visibility_motion:
		target += HOVER_DISTANCE if horizontal else -HOVER_DISTANCE
	if bool(tab_shown[tab]):
		var display_transform: Transform2D = (get_viewport().get_final_transform()
			* get_global_transform_with_canvas())
		var point: Vector2 = Vector2(target, base.y) if horizontal else Vector2(base.x, target)
		var snapped_point: Vector2 = PixelAlignment.snap_point(point, display_transform)
		target = snapped_point.x if horizontal else snapped_point.y
	if tab_tweens.has(tab):
		var previous: Tween = tab_tweens[tab]
		if previous.is_valid():
			previous.kill()
	tab_sliding.erase(tab)
	var property: String = "position:x" if horizontal else "position:y"
	if duration <= 0.0:
		tab.set_indexed(property, target)
		return
	var tween: Tween = create_tween()
	if not shutdown_tabs.is_empty():
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	if visibility_motion:
		tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tab_sliding[tab] = tween
	tween.tween_property(tab, property, target, duration)
	tab_tweens[tab] = tween
	if visibility_motion:
		tween.finished.connect(_finish_visibility_slide.bind(tab, tween))

## After entrance, apply only this tab's pending hover offset; never interrupt a visibility slide.
func _finish_visibility_slide(tab: Control, tween: Tween) -> void:
	if tab_sliding.get(tab) != tween:
		return
	tab_sliding.erase(tab)
	if bool(tab_shown[tab]) and bool(tab_hovered[tab]):
		_move_tab(tab, HOVER_DURATION)

## Apply control visibility once on any actual wave start, including external starts.
## Autoplay keeps only the pause control; normal waves retract all three controls.
func _on_wave_started(_wave: int) -> void:
	completed_wave_number = 0
	_fade_wave_completion()
	if not ended:
		_set_controls(auto_start, false, false)

## Animate button scale on click, replacing any existing click tween.
func clicked(button: Control) -> void:
	InterfaceAudio.play_cue(&"click")
	if click_tweens.has(button):
		var previous: Tween = click_tweens[button]
		if previous.is_valid():
			previous.kill()
	var original: Vector2 = click_bases[button]
	var tween: Tween = create_tween()
	tween.tween_property(button, "scale", original - click_scale * 10.0, 0.1)
	tween.tween_property(button, "scale", original, 0.1)
	click_tweens[button] = tween

## Route play/pause button presses to the corresponding control action.
func _on_button_1_pressed() -> void:
	play_pause_control()
## Route autoplay button presses to the corresponding control action.
func _on_button_2_pressed() -> void:
	autoplay_control()
## Route shop button presses to the corresponding control action.
func _on_button_3_pressed() -> void:
	shop_control()
## Enable play/pause tab hover animation.
func _on_button_1_mouse_entered() -> void:
	_set_hovered($play_tab, true)
## Clear play/pause tab hover animation.
func _on_button_1_mouse_exited() -> void:
	_set_hovered($play_tab, false)
## Enable autoplay tab hover animation.
func _on_button_2_mouse_entered() -> void:
	_set_hovered($autoplay_tab, true)
## Clear autoplay tab hover animation.
func _on_button_2_mouse_exited() -> void:
	_set_hovered($autoplay_tab, false)
## Enable shop tab hover animation.
func _on_button_3_mouse_entered() -> void:
	_set_hovered($shop_tab, true)
## Clear shop tab hover animation.
func _on_button_3_mouse_exited() -> void:
	_set_hovered($shop_tab, false)

## Restore only the shop after a sandbox wave. Campaign autoplay waits two seconds
## and starts the next nonfinal wave only if the generation and state remain valid.
func on_wave_complete(completed_wave: int) -> void:
	if ended:
		return
	if Wavecontrol.sandbox_mode:
		configure_sandbox()
		return
	if completed_wave == Wavecontrol.max_wave:
		return
	completed_wave_number = completed_wave
	_show_wave_completion(completed_wave)
	if auto_start:
		var generation: int = autoplay_generation
		await get_tree().create_timer(2.0, false).timeout
		if generation == autoplay_generation and auto_start and _can_start():
			Wavecontrol.spawn_enemy()
	else:
		_set_controls(true, true, true)

## Type the completion message once, without a cursor or an automatic dismissal.
func _show_wave_completion(number: int) -> void:
	if finished_wave_tween != null and finished_wave_tween.is_valid():
		finished_wave_tween.kill()
	finished_wave_label.text = "Wave %d complete" % number
	finished_wave_label.visible_ratio = 0.0
	finished_wave_label.modulate.a = 1.0
	finished_wave_label.show()
	_layout_wave_completion()
	finished_wave_tween = create_tween()
	finished_wave_tween.tween_property(finished_wave_label, "visible_ratio", 1.0,
		finished_wave_label.text.length() / WAVE_TEXT_RATE)

## Fade a previous completion message on the next actual wave start.
## Cancel any incomplete typing before starting the fade.
func _fade_wave_completion() -> void:
	if not finished_wave_label.visible:
		return
	if finished_wave_tween != null and finished_wave_tween.is_valid():
		finished_wave_tween.kill()
	finished_wave_tween = create_tween()
	finished_wave_tween.tween_property(finished_wave_label, "modulate:a", 0.0,
		WAVE_SLIDE_DURATION)
	finished_wave_tween.tween_callback(finished_wave_label.hide)

## Mark controls ended, cancel autoplay and hide controls.
func _on_game_over(_won: bool) -> void:
	ended = true
	auto_start = false
	autoplay_generation += 1
	shop_available = false
	hide()

## Hide controls and disable normal wave/shop interaction for test mode.
func on_test() -> void:
	ended = true
	shop_available = false
	hide()


## Retract every visible action button, even in a paused arena, and suppress their input.
## Save only visual visibility for the unlikely scene-change error recovery path.
func retract_for_shutdown() -> void:
	pre_shutdown_ended = ended
	finished_wave_label.hide()
	ended = true
	shutdown_tabs = tab_shown.duplicate()
	for tab: Control in tab_shown:
		tab_shown[tab] = false
		tab_hovered[tab] = false
		_move_tab(tab, 0.36, true)
	_on_shop_open_changed(true)

## Restore the exact prior availability after a failed scene switch.
func recover_shutdown() -> void:
	if shutdown_tabs.is_empty():
		return
	ended = pre_shutdown_ended
	finished_wave_label.visible = completed_wave_number > 0 and not ended
	tab_shown = shutdown_tabs.duplicate()
	shutdown_tabs.clear()
	for tab: Control in tab_shown:
		_move_tab(tab, 0.0)
	_on_shop_open_changed(Shopcontrol.shop_open)


## Hold controls just offscreen while preserving which tabs should be available.
func prepare_power_up() -> void:
	retract_for_shutdown()
	for tab: Control in tab_shown:
		_move_tab(tab, 0.0)

## Reverse control retraction without enabling input until the arena is released.
func reveal_for_power_up() -> void:
	tab_shown = shutdown_tabs.duplicate()
	for tab: Control in tab_shown:
		_move_tab(tab, 0.36, true)
	var wait: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	wait.tween_interval(0.36)
	await wait.finished
	ended = pre_shutdown_ended
	shutdown_tabs.clear()
	_on_shop_open_changed(Shopcontrol.shop_open)
