extends CanvasLayer

const UITheme = preload("res://scripts/visuals/ui_theme.gd")

const Glyphs = preload("res://scripts/visuals/hud_glyphs.gd")
const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const INK = UITheme.INK
const PANEL = UITheme.PANEL
const FRAME = UITheme.FRAME
const BLUE = UITheme.BLUE
const TEXT = UITheme.TEXT
const MUTED = UITheme.MUTED
const PANEL_SIZE := Vector2(880, 610)
const QUIT_PANEL_SIZE := Vector2(440, 158)
const QUIT_BUTTON_GAP: float = 10.0
const GEAR_SECONDS: float = 0.16
const GEAR_TRIGGER := Vector2(108.0, 92.0)
const GEAR_RETAIN := Vector2(145.0, 106.0)
const TABS: Array[String] = ["audio", "display", "graphics", "gameplay", "controls"]
const TAB_NAMES: Dictionary = {"audio": "Audio", "display": "Display",
	"graphics": "Graphics", "gameplay": "Gameplay", "controls": "Controls"}

var in_game: bool = false
var blocked: bool = false
var entry_revealing: bool = false
var open: bool = false
var closing: bool = false
var confirming: bool = false
var confirm_reset: bool = false
var confirm_exit: bool = false
var previous_pause: bool = false
var active_tab: String = "audio"
var capture_action: String = ""
var root: Control
var launch_button: Button
var quit_button: Button
var heading: Label
var back_button: Button
var gear_fraction: float = 0.0
var gear_requested: bool = false
var training_reveal: bool = false
var gear_border: int = 0
var modal: Control
var frame: Control
var reveal: Control
var line: ColorRect
var panel: PanelContainer
var tabs: HBoxContainer
var rows: VBoxContainer
var scroll: ScrollContainer
var footer: HBoxContainer
var notice: Label
var transition: Tween
var fraction: float = 0.0
var border_width: int = UITheme.BORDER
var tab_buttons: Dictionary = {}
var setting_controls: Dictionary = {}
var content_frame: Control
var content_clip: Control
var content_line: ColorRect
var content_blocker: Control
var content_fraction: float = 1.0
var content_tween: Tween
var tab_changing: bool = false
var animate_setting_values: bool = false
var slider_amounts: Dictionary = {}
var toggle_targets: Dictionary = {}


## Attach the shared settings surface in a home or gameplay screen.
## Its input and animation remain active while the arena's scene tree is paused.
func _ready() -> void:
	layer = 30 if in_game else 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	launch_button = _button("", show_menu)
	launch_button.tooltip_text = "Settings (Esc)"
	launch_button.draw.connect(_draw_gear)
	root.add_child(launch_button)
	launch_button.hide()
	launch_button.disabled = true
	launch_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if in_game:
		Signalbus.shop_open_changed.connect(_on_shop_changed)
		Signalbus.game_over.connect(_on_game_over)
	else:
		gear_fraction = 1.0
		gear_requested = true
		quit_button = _button("Quit", _ask_exit)
		quit_button.name = "quit_button"
		quit_button.tooltip_text = "Exit NullSpace"
		quit_button.add_theme_font_size_override("font_size", 18)
		root.add_child(quit_button)
	_build_menu()
	root.resized.connect(_layout)
	Settingscontrol.changed.connect(_settings_changed)
	_layout()
	_settings_changed("all")


## Build square borders, text, sliders and buttons matching the shop's authored palette.
func _theme() -> Theme:
	var theme: Theme = UITheme.build(22, border_width, 8, 18)
	# A zero-margin style has no minimum height, making the native slider track invisible.
	theme.set_stylebox("slider", "HSlider", _slider_track(PANEL, FRAME))
	theme.set_stylebox("grabber_area", "HSlider", _slider_track(BLUE, BLUE))
	theme.set_stylebox("grabber_area_highlight", "HSlider",
		_slider_track(BLUE.lightened(0.2), BLUE))
	theme.set_icon("grabber", "HSlider", _pixel_handle(TEXT, Vector2i(14, 24)))
	theme.set_icon("grabber_highlight", "HSlider", _pixel_handle(Color.WHITE, Vector2i(14, 24)))
	theme.set_icon("grabber_disabled", "HSlider", _pixel_handle(MUTED, Vector2i(14, 24)))
	return theme


## Make a solid rectangular border and uniform content margins without rounded corners.
func _style(fill: Color, outline: Color, margin: int = 8) -> StyleBoxFlat:
	return UITheme.surface(fill, outline, border_width, margin)


## Create a solid slider track with explicit 14-pixel minimum height and square borders.
func _slider_track(fill: Color, outline: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = _style(fill, outline, 0)
	style.content_margin_top = 7.0
	style.content_margin_bottom = 7.0
	return style


## Generate a tiny native square-edged handle with a dark outline; no filtered round artwork.
func _pixel_handle(tint: Color, dimensions: Vector2i) -> ImageTexture:
	var art: Image = Image.create(dimensions.x, dimensions.y, false, Image.FORMAT_RGBA8)
	art.fill(INK)
	art.fill_rect(Rect2i(Vector2i(2, 2), dimensions - Vector2i(4, 4)), tint)
	return ImageTexture.create_from_image(art)


## Create a themed label with a specific readable size and tint.
func _label(title: String, size: int = 22, tint: Color = TEXT) -> Label:
	var label: Label = Label.new()
	label.text = title
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", size)
	return label


## Build a focusable button with a single routing callback.
func _button(title: String, callback: Callable) -> Button:
	var button: Button = Button.new()
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button


## Construct a fixed logical panel and separate clipping frame for the top-down reveal.
func _build_menu() -> void:
	modal = Control.new()
	root.add_child(modal)
	modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal.mouse_filter = Control.MOUSE_FILTER_STOP
	modal.hide()
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	modal.add_child(frame)
	reveal = Control.new()
	reveal.clip_contents = true
	reveal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(reveal)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(INK, BLUE, 18))
	reveal.add_child(panel)
	line = ColorRect.new()
	line.color = BLUE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(line)
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var header: HBoxContainer = HBoxContainer.new()
	content.add_child(header)
	heading = _label("SETTINGS", 34)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	back_button = _button("Resume game" if in_game else "Back", close_menu)
	header.add_child(back_button)
	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	content.add_child(tabs)
	for tab: String in TABS:
		var button: Button = _button(TAB_NAMES[tab], _select_tab.bind(tab))
		button.set_meta("ui_sound", &"")
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.add_child(button)
		tab_buttons[tab] = button
	content_frame = Control.new()
	content_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(content_frame)
	scroll = ScrollContainer.new()
	var content_reveal: Dictionary = Hologram.attach(content_frame, scroll)
	content_clip = content_reveal.clip
	content_line = content_reveal.line
	content_blocker = Control.new()
	content_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	content_blocker.hide()
	content_frame.add_child(content_blocker)
	content_frame.resized.connect(_layout_content)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 12)
	scroll.add_child(rows)
	notice = _label("", 18, MUTED)
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size.y = 27
	content.add_child(notice)
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	content.add_child(footer)
	_populate()


## Return the compact home-exit confirmation size or the full settings panel size.
func _modal_size() -> Vector2:
	return QUIT_PANEL_SIZE if confirm_exit else PANEL_SIZE


## Position the button clear of HUD and sandbox controls and fit the menu to small windows.
## Border thickness follows the final display scale; content remains fixed during reveal.
func _layout() -> void:
	var size: Vector2 = root.size
	var dimensions: Vector2 = _modal_size()
	var fit: float = clampf(minf((size.x - 24.0) / dimensions.x,
		(size.y - 24.0) / dimensions.y), 0.01, 1.0)
	var display_transform: Transform2D = get_viewport().get_final_transform()
	frame.position = PixelAlignment.snap_point((size - dimensions * fit) * 0.5, display_transform)
	frame.size = dimensions
	frame.scale = Vector2.ONE * fit
	panel.size = dimensions
	var next_border: int = PixelAlignment.border_width(display_transform.scaled(Vector2.ONE * fit))
	if next_border != border_width:
		border_width = next_border
		root.theme = _theme()
		panel.add_theme_stylebox_override("panel", _style(INK, BLUE, 18))
	_set_reveal(fraction)
	_layout_gear()


## Draw the cached pixel gear centered on the native HUD button.
func _draw_gear() -> void:
	var side: float = 34.0
	Glyphs.draw_icon(launch_button, Glyphs.Kind.SETTINGS,
		(launch_button.size - Vector2.ONE * side) * 0.5, side, TEXT)


## Position the gear and home-only Quit in stacked responsive HUD slots.
## Only fully revealed, unlocked buttons accept input; neither competes with an open modal.
func _layout_gear() -> void:
	var fit: float = PixelAlignment.hud_fit(root.size)
	var side: float = PixelAlignment.GEAR_SIZE
	var margin: float = PixelAlignment.GEAR_MARGIN
	var display_transform: Transform2D = get_viewport().get_final_transform()
	launch_button.size = Vector2.ONE * side
	launch_button.scale = Vector2.ONE * fit
	var x: float = PixelAlignment.snap_point(
		Vector2(root.size.x - (side + margin) * fit, 0), display_transform).x
	var y: float = lerpf(-side - 2.0, margin, smoothstep(0.0, 1.0, gear_fraction)) * fit
	launch_button.position = Vector2(x, y)
	var next_border: int = PixelAlignment.border_width(display_transform.scaled(Vector2.ONE * fit))
	if next_border != gear_border:
		gear_border = next_border
		var buttons: Array[Button] = [launch_button]
		if is_instance_valid(quit_button):
			buttons.append(quit_button)
		for button: Button in buttons:
			for state: String in ["normal", "hover", "pressed", "disabled"]:
				var style: StyleBoxFlat = button.get_theme_stylebox(state).duplicate()
				style.set_border_width_all(maxi(3, gear_border))
				if state == "disabled":
					style.bg_color = PANEL
					style.border_color = FRAME
				button.add_theme_stylebox_override(state, style)
	var available: bool = not blocked and not open and not closing and not Shopcontrol.shop_open
	launch_button.visible = (available or entry_revealing) and gear_fraction > 0.0
	var clickable: bool = available and gear_requested and is_equal_approx(gear_fraction, 1.0)
	launch_button.disabled = not clickable
	launch_button.mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(quit_button):
		quit_button.size = Vector2.ONE * side
		quit_button.scale = Vector2.ONE * fit
		quit_button.position = Vector2(x, y + (side + QUIT_BUTTON_GAP) * fit)
		quit_button.modulate.a = gear_fraction
		quit_button.visible = launch_button.visible
		quit_button.disabled = not clickable
		quit_button.mouse_filter = launch_button.mouse_filter


## Advance the reversible proximity reveal in logical viewport space.
## A larger retention region prevents flutter at the reveal threshold and allows clicking.
## Training may keep the same real launcher exposed while explaining its function.
func _update_gear(cursor: Vector2, delta: float) -> void:
	if blocked or open or closing or Shopcontrol.shop_open or get_tree().paused:
		_reset_gear()
		return
	var fit: float = PixelAlignment.hud_fit(root.size)
	var reach: Vector2 = (GEAR_RETAIN if gear_requested else GEAR_TRIGGER) * fit
	var zone: Rect2 = Rect2(Vector2(root.size.x - reach.x, 0), reach)
	var requested: bool = training_reveal or zone.has_point(cursor)
	var next_fraction: float = move_toward(gear_fraction, 1.0 if requested else 0.0,
		maxf(0.0, delta) / GEAR_SECONDS)
	if requested != gear_requested or not is_equal_approx(next_fraction, gear_fraction):
		gear_requested = requested
		gear_fraction = next_fraction
		_layout_gear()


## Retract and release input immediately while a modal, shop or result owns the screen.
func _reset_gear() -> void:
	gear_fraction = 0.0
	gear_requested = false
	_layout_gear()


## Animate a full-width line downward; content remains clipped and never stretched.
func _set_reveal(progress: float) -> void:
	fraction = clampf(progress, 0.0, 1.0)
	Hologram.apply_clip(reveal, panel, line, _modal_size(), fraction, border_width)


## Pause only active gameplay, and prevent settings opening on top of the shop or result.
func show_menu() -> void:
	if open or closing or blocked or (not in_game and gear_fraction < 1.0) or (in_game and (Shopcontrol.shop_open or get_tree().paused)):
		return
	open = true
	previous_pause = get_tree().paused
	if in_game:
		get_tree().paused = true
	_layout_gear()
	if in_game:
		_reset_gear()
	modal.show()
	_populate()
	_set_reveal(0.0)
	transition = Hologram.animate(self, _set_reveal, 0.0, 1.0)


## Retract the modal, restoring the prior pause state only after its input barrier closes.
func close_menu() -> void:
	if not open or closing:
		return
	if confirming and not confirm_exit:
		_cancel_home()
		return
	capture_action = ""
	_settle_content()
	closing = true
	if transition != null and transition.is_valid():
		transition.kill()
	transition = Hologram.animate(self, _set_reveal, fraction, 0.0)
	await transition.finished
	open = false
	closing = false
	modal.hide()
	if confirm_exit:
		confirm_exit = false
		confirming = false
		_populate()
		_layout()
	if in_game:
		if not blocked:
			get_tree().paused = previous_pause
		_reset_gear()
	else:
		_layout_gear()


## Consume Escape while the modal is open, or open it when the shop does not own Escape.
## Capture the next explicit press while rebinding, with Escape reserved for cancellation.
func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if not capture_action.is_empty():
		if event.is_action_pressed("ui_cancel"):
			capture_action = ""
			notice.text = ""
		elif event.is_pressed() and (event is InputEventKey or event is InputEventMouseButton):
			var message: String = Settingscontrol.rebind(capture_action, event)
			capture_action = ""
			_populate()
			notice.text = message
			InterfaceAudio.play_cue(&"confirm" if message.is_empty() else &"invalid")
		else:
			return
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		if in_game and Shopcontrol.shop_open and not open:
			return
		if open:
			close_menu()
		elif not blocked:
			show_menu()
		else:
			return
		get_viewport().set_input_as_handled()


## Hide the gameplay launcher during shopping, letting the existing shop own its inputs.
func _on_shop_changed(shop_open: bool) -> void:
	if in_game and shop_open:
		_reset_gear()


## Disable settings access once the run's result sequence owns the paused scene.
func _on_game_over(_won: bool) -> void:
	blocked = true
	capture_action = ""
	if transition != null and transition.is_valid():
		transition.kill()
	_settle_content()
	open = false
	closing = false
	modal.hide()
	if in_game:
		_reset_gear()


## Reflect a restored settings catalogue in the active menu.
func _settings_changed(key: String) -> void:
	if key == "all" and open:
		_populate()


## Sample cursor proximity while the in-game launcher is available; never poll an open modal.
func _process(delta: float) -> void:
	if in_game and not blocked and not open and not closing and not Shopcontrol.shop_open:
		_update_gear(root.get_local_mouse_position(), delta)


## Switch category without changing the pause state; clear unfinished rebind attempts.
func _select_tab(tab: String) -> void:
	if closing or confirming or tab_changing or tab == active_tab:
		for name: String in TABS:
			tab_buttons[name].set_pressed_no_signal(name == active_tab)
		return
	tab_changing = true
	InterfaceAudio.play_cue(&"tab")
	content_blocker.show()
	capture_action = ""
	content_tween = Hologram.animate(self, _set_content_reveal, content_fraction, 0.0, false)
	await content_tween.finished
	active_tab = tab
	_populate()
	animate_setting_values = true
	_set_content_reveal(0.0)
	content_tween = Hologram.animate(self, _set_content_reveal, 0.0, 1.0, false)
	await content_tween.finished
	animate_setting_values = false
	tab_changing = false
	content_blocker.hide()

## Fit the settings body while its header, outer panel and tab buttons remain stationary.
func _layout_content() -> void:
	scroll.size = content_frame.size
	content_blocker.size = content_frame.size
	_set_content_reveal(content_fraction)

## Animate the body and count displayed slider values up without emitting change signals.
func _set_content_reveal(value: float) -> void:
	content_fraction = clampf(value, 0.0, 1.0)
	Hologram.apply_clip(content_clip, scroll, content_line, content_frame.size,
		content_fraction, border_width)
	notice.modulate.a = content_fraction
	footer.modulate.a = content_fraction
	if not animate_setting_values:
		return
	for key: String in slider_amounts:
		var slider: HSlider = setting_controls[key]
		var actual: float = Settingscontrol.value(key)
		slider.set_value_no_signal(roundf(actual * content_fraction))
		slider_amounts[key].text = "%d%%" % slider.value
	for key: String in toggle_targets:
		var toggle: Button = setting_controls[key]
		var active: bool = bool(toggle_targets[key]) and content_fraction >= 0.5
		if active != toggle.button_pressed:
			toggle.set_pressed_no_signal(active)
			_style_toggle(toggle, active)

## Stop a body animation and restore exact preference values before changing modal ownership.
func _settle_content() -> void:
	if content_tween != null and content_tween.is_valid():
		content_tween.kill()
	_set_content_reveal(1.0)
	animate_setting_values = false
	tab_changing = false
	content_blocker.hide()


## Remove previous rows immediately from layout and defer safe deletion.
func _clear(container: Control) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Rebuild current settings from the authoritative preference values.
func _populate() -> void:
	_clear(rows)
	_clear(footer)
	setting_controls.clear()
	slider_amounts.clear()
	toggle_targets.clear()
	notice.text = ""
	heading.text = "Exit NullSpace?" if confirm_exit else "SETTINGS"
	tabs.visible = not confirm_exit
	back_button.visible = not confirm_exit
	notice.visible = not confirm_exit
	for tab: String in TABS:
		tab_buttons[tab].set_pressed_no_signal(tab == active_tab)
		tab_buttons[tab].disabled = confirming
	if confirm_exit:
		var cancel: Button = _button("Cancel", close_menu)
		cancel.focus_mode = Control.FOCUS_ALL
		cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(cancel)
		cancel.grab_focus()
		var quit: Button = _button("Quit", _confirm_exit)
		quit.set_meta("ui_sound", &"confirm")
		quit.add_theme_color_override("font_color", Color("#f09494"))
		quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(quit)
		return
	if confirming:
		var warning: Label = _label("Reset settings?" if confirm_reset else (
			"Return to the main menu?"), 28)
		warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(warning)
		var message: Label = _label("Your campaign saves will not be affected." if confirm_reset
			else _home_warning())
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rows.add_child(message)
		var cancel: Button = _button("Cancel", _cancel_home)
		cancel.focus_mode = Control.FOCUS_ALL
		footer.add_child(cancel)
		cancel.grab_focus()
		var confirm: Button = _button("Reset settings" if confirm_reset else "Return to main menu",
			_confirm_reset if confirm_reset else _confirm_home)
		confirm.set_meta("ui_sound", &"confirm")
		confirm.add_theme_color_override("font_color", Color("#f09494"))
		footer.add_child(confirm)
		return
	match active_tab:
		"audio":
			_slider("master_volume", "Master volume")
			_slider("music_volume", "Music volume")
			_slider("sfx_volume", "Sound effects volume")
		"display":
			_toggle("fullscreen", "Fullscreen")
			var sizes: Array[String] = []
			for size: Vector2i in Settingscontrol.RESOLUTIONS:
				sizes.append("%d × %d" % [size.x, size.y])
			_options("resolution", "Window resolution", sizes, Settingscontrol.RESOLUTIONS)
			_toggle("vsync", "VSync")
			_options("fps_limit", "FPS limit", ["Unlimited", "30", "60", "120", "144", "165", "240"],
				Settingscontrol.FPS_LIMITS)
		"graphics":
			_slider("particle_density", "Combat particle density")
			_slider("glow_intensity", "Ship glow intensity")
			_slider("shake_intensity", "Screen shake intensity")
		"gameplay":
			_toggle("show_fps", "Show FPS")
			_toggle("damage_numbers", "Damage numbers")
			_toggle("crosshair", "Custom crosshair")
		"controls":
			for action: String in Settingscontrol.ACTIONS:
				var row: HBoxContainer = _row(Settingscontrol.ACTIONS[action])
				var button: Button = _button(Settingscontrol.binding_name(action),
					_begin_capture.bind(action))
				button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(button)
				setting_controls[action] = button
			notice.text = "Select a binding, then press a key or mouse button. Escape cancels."
	var reset: Button = _button("Reset settings", _ask_reset)
	footer.add_child(reset)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	if in_game:
		var home: Button = _button("Return to main menu", _ask_home)
		home.add_theme_color_override("font_color", Color("#f09494"))
		footer.add_child(home)


## Create a consistent horizontal label/control row with space for the longest label.
func _row(title: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	rows.add_child(row)
	var label: Label = _label(title)
	label.custom_minimum_size.x = 280
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row


## Create a live percentage slider and numeric value, persisted by Settingscontrol.
func _slider(key: String, title: String) -> void:
	var row: HBoxContainer = _row(title)
	var slider: HSlider = HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = Settingscontrol.value(key)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 36
	slider.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	row.add_child(slider)
	var amount: Label = _label("%d%%" % slider.value, 20)
	amount.custom_minimum_size.x = 65
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(amount)
	slider.value_changed.connect(_slider_changed.bind(key, amount))
	setting_controls[key] = slider
	slider_amounts[key] = amount


## Update the percentage and propagate a real slider adjustment to the engine.
func _slider_changed(value: float, key: String, amount: Label) -> void:
	if tab_changing:
		return
	amount.text = "%d%%" % value
	Settingscontrol.set_value(key, value)


## Create a compact pixel switch; it never stretches to fill the row.
## The explicit text and square indicator distinguish both states without relying on color.
func _toggle(key: String, title: String) -> void:
	var row: HBoxContainer = _row(title)
	var toggle: Button = Button.new()
	toggle.toggle_mode = true
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.custom_minimum_size = Vector2(108, 40)
	toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	toggle.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	toggle.set_pressed_no_signal(bool(Settingscontrol.value(key)))
	_style_toggle(toggle, toggle.button_pressed)
	toggle.toggled.connect(_toggle_changed.bind(key, toggle))
	row.add_child(toggle)
	setting_controls[key] = toggle
	toggle_targets[key] = bool(Settingscontrol.value(key))


## Update the state label and move the square marker to the appropriate side.
func _style_toggle(toggle: Button, enabled: bool) -> void:
	toggle.text = "ON" if enabled else "OFF"
	toggle.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT if enabled else HORIZONTAL_ALIGNMENT_LEFT
	toggle.icon = _pixel_handle(BLUE if enabled else FRAME, Vector2i(20, 20))


## Propagate a user toggle to its bound preference and refresh its visual state.
func _toggle_changed(enabled: bool, key: String, toggle: Button) -> void:
	if tab_changing:
		return
	_style_toggle(toggle, enabled)
	Settingscontrol.set_value(key, enabled)


## Map a dropdown's displayed options to validated engine values.
func _options(key: String, title: String, labels: Array, choices: Array) -> void:
	var row: HBoxContainer = _row(title)
	var select: OptionButton = OptionButton.new()
	select.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for label: String in labels:
		select.add_item(label)
	select.select(choices.find(Settingscontrol.value(key)))
	select.item_selected.connect(_option_changed.bind(key, choices))
	row.add_child(select)
	setting_controls[key] = select


## Apply the selected option's backing value.
func _option_changed(index: int, key: String, choices: Array) -> void:
	if tab_changing:
		return
	Settingscontrol.set_value(key, choices[index])


## Arm capture for exactly one action and display its pending prompt.
func _begin_capture(action: String) -> void:
	if tab_changing:
		return
	capture_action = action
	notice.text = "Press a key or mouse button for " + Settingscontrol.ACTIONS[action]


## Open a compact exit confirmation from the home launcher only; never quit on the first click.
## Reuse the full-screen modal's input barrier and the standard hologram reveal.
func _ask_exit() -> void:
	if in_game or blocked or open or closing or gear_fraction < 1.0:
		return
	confirm_exit = true
	confirming = true
	open = true
	modal.show()
	_populate()
	_layout()
	_settle_content()
	_set_reveal(0.0)
	transition = Hologram.animate(self, _set_reveal, 0.0, 1.0)


## Retract the confirmation and close the application only after an explicit home-page Quit.
## Ignore repeated, premature or in-game requests; cancel never reaches this method.
func _confirm_exit() -> void:
	if in_game or not open or not confirm_exit or closing or fraction < 1.0:
		return
	closing = true
	if transition != null and transition.is_valid():
		transition.kill()
	transition = Hologram.animate(self, _set_reveal, fraction, 0.0)
	await transition.finished
	get_tree().quit()


## Present a destructive-action confirmation within the same paused modal.
func _ask_home() -> void:
	if closing:
		return
	_settle_content()
	confirm_reset = false
	confirming = true
	_populate()
	_reveal_confirmation()


## Materialize only the changed content, never reopen the surrounding settings panel.
func _reveal_confirmation() -> void:
	_settle_content()
	_set_content_reveal(0.0)
	content_tween = Hologram.animate(self, _set_content_reveal, 0.0, 1.0)

## Cancel leaving the run, keeping the settings modal and game pause intact.
func _cancel_home() -> void:
	confirming = false
	confirm_reset = false
	_populate()
	_reveal_confirmation()


## Defer the scene change outside the input event; prevent repeated confirmation clicks.
func _confirm_home() -> void:
	if closing or not confirming or confirm_reset:
		return
	_settle_content()
	closing = true
	_go_home.call_deferred()


## Switch to the existing home scene; if loading fails, leave the run safely paused.
func _go_home() -> void:
	if transition != null and transition.is_valid():
		transition.kill()
	transition = Hologram.animate(self, _set_reveal, fraction, 0.0)
	await transition.finished
	modal.hide()
	var hud: Node = get_parent()
	if in_game and hud.has_method("shutdown"):
		await hud.shutdown()
	var error: Error = Settingscontrol.return_home(get_tree())
	if error != OK:
		if in_game and hud.has_method("recover_shutdown"):
			hud.recover_shutdown()
		modal.show()
		closing = false
		confirming = false
		_populate()
		notice.text = "Unable to return to main menu."
		transition = Hologram.animate(self, _set_reveal, fraction, 1.0)
		_reveal_confirmation()

	
## State-specific notice describing the persisted checkpoint rather than claiming all progress is lost.
func _home_warning() -> String:
	if Wavecontrol.sandbox_mode:
		return "Your current sandbox session will be reset."
	if Wavecontrol.wave_active:
		return "Progress from this wave will be lost. Resume from your last autosave."
	if Savecontrol.enabled():
		return "Your saved campaign progress will be retained."
	return "This unsaved run will end."

## Open the reset confirmation without mutating preferences.
func _ask_reset() -> void:
	if closing:
		return
	_settle_content()
	confirm_reset = true
	confirming = true
	_populate()
	_reveal_confirmation()

## Restore default preferences only after explicit confirmation; never touch campaign slots.
func _confirm_reset() -> void:
	if not confirming or not confirm_reset:
		return
	confirm_reset = false
	confirming = false
	Settingscontrol.reset_defaults()
	_populate()
	_reveal_confirmation()
