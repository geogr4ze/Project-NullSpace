extends CanvasLayer

const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
var minimum_border: int = 4

signal spawn_requested(enemy_type: int, count: int, viewport_location: Vector2)
signal energy_requested(count: int, viewport_location: Vector2)
signal wave_requested(wave_number: int)
signal set_energy_requested(amount: int)
signal set_money_requested(amount: int)
signal clear_requested
signal reset_requested
signal reset_progression_requested
signal exit_requested

const MAX_QUANTITY: int = 100
# Whole-number resource edits remain exact when represented by SpinBox's float value.
const MAX_BALANCE: int = 1000000000000
const HUD_FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")

enum Placement {NONE, ENEMY, ENERGY}

var enemy_selector: OptionButton
var quantity: SpinBox
var location_selector: OptionButton
var placement: Control
var panel: PanelContainer
var frame: Control
var clip: Control
var line: ColorRect
var fraction: float = 0.0
var transition: Tween
var body: VBoxContainer
var root: Control
var body_scroll: ScrollContainer
var header: HBoxContainer
var notice: Label
var spawn_button: Button
var wave_selector: SpinBox
var wave_button: Button
var energy_value: SpinBox
var money_value: SpinBox
var toggle_button: Button
var placement_kind: Placement = Placement.NONE
var pending_enemy: int
var pending_count: int


## Return the player-facing enemy class name while keeping internal spawn IDs unchanged.
static func enemy_label(enemy_type: int) -> String:
	if enemy_type >= 0 and enemy_type < Wavecontrol.DISPLAY_NAMES.size():
		return Wavecontrol.DISPLAY_NAMES[enemy_type]
	return str(enemy_type)


## Build the sandbox controls above the existing HUD; only the panel captures normal clicks.
func _ready() -> void:
	layer = 10
	# Hide all sandbox input synchronously while the live shop is open.
	root = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _build_theme()

	placement = Control.new()
	root.add_child(placement)
	placement.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	placement.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placement.gui_input.connect(_on_placement_input)

	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(frame)
	panel = PanelContainer.new()
	var reveal: Dictionary = Hologram.attach(frame, panel)
	clip = reveal.clip
	line = reveal.line
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	header = HBoxContainer.new()
	content.add_child(header)
	var title: Label = _add_label(header, "Combat Sandbox")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	toggle_button = _add_button(header, "Hide", _toggle_panel)
	body_scroll = ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(body_scroll)
	body = VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	body_scroll.add_child(body)

	# Put the three manual spawn settings on compact rows.
	var enemy_row: HBoxContainer = _labeled_row("Enemy")
	enemy_selector = OptionButton.new()
	enemy_selector.focus_mode = Control.FOCUS_NONE
	enemy_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for enemy_type: int in Wavecontrol.enemies:
		enemy_selector.add_item(enemy_label(enemy_type), enemy_type)
	enemy_row.add_child(enemy_selector)
	quantity = _add_number(_labeled_row("Quantity"), 1, MAX_QUANTITY, 1)
	var location_row: HBoxContainer = _labeled_row("Location")
	location_selector = OptionButton.new()
	location_selector.add_item("Random / arena edges")
	location_selector.add_item("Pick location")
	location_selector.focus_mode = Control.FOCUS_NONE
	location_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	location_row.add_child(location_selector)

	spawn_button = _add_button(body, "Spawn enemies", _on_spawn_pressed)
	_add_button(body, "Spawn energy portals", _on_energy_pressed)
	body.add_child(HSeparator.new())
	var wave_row: HBoxContainer = HBoxContainer.new()
	body.add_child(wave_row)
	wave_selector = _add_number(wave_row, 1, Wavecontrol.max_wave, 1)
	wave_button = _add_button(wave_row, "Spawn wave", _on_wave_pressed)

	var energy_row: HBoxContainer = HBoxContainer.new()
	body.add_child(energy_row)
	energy_value = _add_number(energy_row, 0, MAX_BALANCE, 0)
	_add_button(energy_row, "Set energy", _on_set_energy_pressed)
	var money_row: HBoxContainer = HBoxContainer.new()
	body.add_child(money_row)
	money_value = _add_number(money_row, 0, MAX_BALANCE, 0)
	_add_button(money_row, "Set money", _on_set_money_pressed)

	body.add_child(HSeparator.new())
	_add_button(body, "Clear arena", _on_clear_pressed)
	_add_button(body, "Reset ship", _on_reset_pressed)
	_add_button(body, "Reset progression", _on_reset_progression_pressed)
	_add_button(body, "Main menu", _on_exit_pressed)
	notice = _add_label(body, "Select a wave or spawn enemies.")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size = Vector2(0.0, 50.0)
	Signalbus.shop_open_changed.connect(_on_shop_open_changed)
	root.resized.connect(_layout_panel)
	_open_panel.call_deferred()


## Seed the resource edit fields with the starting live balances; no edits are emitted.
func configure(energy: int, money: int) -> void:
	energy_value.value = energy
	money_value.value = money


## Hide the sandbox panel and release any active placement while the live shop is open.
func _on_shop_open_changed(open: bool) -> void:
	if open:
		_cancel_placement()
	visible = not open
	if not open:
		if toggle_button.disabled:
			body.hide()
			body_scroll.hide()
			toggle_button.text = "Show"
			toggle_button.disabled = false
		_open_panel()

## Materialize the sandbox UI when entering the scene or returning from Upgrade Bay.
func _open_panel() -> void:
	_layout_panel()
	if transition != null and transition.is_valid():
		transition.kill()
	_set_reveal(0.0)
	transition = Hologram.animate(self, _set_reveal, 0.0, 1.0)

## Clip the panel independently of its proximity opacity, which the player HUD controls.
func _set_reveal(value: float) -> void:
	fraction = value
	Hologram.apply_clip(clip, clip, line, panel.size, fraction, minimum_border)

## Keep the sandbox panel inside short or narrow windows, scrolling its body when needed.
## Reserve the top-right gear slot even when retracted so sandbox controls never move.
## Leave the header available when collapsed or when body controls exceed the viewport.
func _layout_panel() -> void:
	var fit: float = PixelAlignment.hud_fit(root.size)
	var margin: float = PixelAlignment.GEAR_MARGIN * fit
	var top: float = PixelAlignment.sandbox_top(fit)
	var desired_height: float = header.get_combined_minimum_size().y + 24.0
	if body.visible:
		desired_height += body.get_combined_minimum_size().y + 10.0
	var available_height: float = maxf(1.0, (root.size.y - top - margin) / fit)
	panel.size = Vector2(380.0, minf(available_height, desired_height))
	frame.size = panel.size
	frame.scale = Vector2.ONE * fit
	var display_transform: Transform2D = get_viewport().get_final_transform()
	frame.position = PixelAlignment.snap_point(
		Vector2(root.size.x - panel.size.x * fit - margin, top), display_transform)
	var border: int = PixelAlignment.border_width(display_transform.scaled(Vector2.ONE * fit))
	if border != minimum_border:
		minimum_border = border
		root.theme = _build_theme()
	_set_reveal(fraction)


## Prevent overlapping wave requests while a selected wave is active.
func set_wave_active(active: bool) -> void:
	wave_button.disabled = active


## Add a horizontally aligned setting row with a consistent label width.
func _labeled_row(value: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	body.add_child(row)
	var label: Label = _add_label(row, value)
	label.custom_minimum_size.x = 76.0
	return row


## Add a bounded, integer-only editable field; return it for explicit apply actions.
func _add_number(parent: Container, minimum: int, maximum: int, initial: int) -> SpinBox:
	var field: SpinBox = SpinBox.new()
	field.min_value = minimum
	field.max_value = maximum
	field.step = 1
	field.value = initial
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	return field


## Return a dark, square-edged HUD-style surface with readable padding.
func _surface(color: Color, border: Color, padding: float) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(minimum_border)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


## Build a localized theme matching the ship HUD's dark grey surfaces and existing font.
func _build_theme() -> Theme:
	var theme: Theme = Theme.new()
	var border: Color = Color("#747b86")
	var foreground: Color = Color("#e9edf3")
	theme.default_font = HUD_FONT
	theme.default_font_size = 17
	theme.set_color("font_color", "Label", foreground)
	theme.set_stylebox("panel", "PanelContainer", _surface(Color("#101318"), border, 12))
	for type_name: String in ["Button", "OptionButton"]:
		theme.set_color("font_color", type_name, foreground)
		theme.set_stylebox("normal", type_name, _surface(Color("#252a31"), border, 6))
		theme.set_stylebox("hover", type_name, _surface(Color("#373f49"), foreground, 6))
		theme.set_stylebox("pressed", type_name, _surface(Color("#14191f"), foreground, 6))
	theme.set_stylebox("normal", "LineEdit", _surface(Color("#101318"), border, 6))
	return theme


## Append a text label to a container and return it for optional additional configuration.
func _add_label(parent: Container, value: String) -> Label:
	var label: Label = Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


## Append a button with the provided action, using no persistent keyboard focus.
func _add_button(parent: Container, value: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.text = value
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size.y = 34.0
	button.pressed.connect(action)
	parent.add_child(button)
	return button


## Display the result of the last action or the instructions for an active placement.
func set_notice(message: String) -> void:
	notice.text = message


## Retract the body while preserving a clickable header, or materialize the expanded panel.
## Cancel targeting immediately so interaction cannot leak into the arena during the transition.
func _toggle_panel() -> void:
	if toggle_button.disabled:
		return
	_cancel_placement()
	if transition != null and transition.is_valid():
		transition.kill()
	var header_fraction: float = clampf(
		(header.get_combined_minimum_size().y + 24.0) / maxf(1.0, panel.size.y), 0.0, 1.0)
	if body.visible:
		toggle_button.disabled = true
		transition = Hologram.animate(self, _set_reveal, fraction, header_fraction)
		await transition.finished
		body.hide()
		body_scroll.hide()
		toggle_button.text = "Show"
		toggle_button.disabled = false
		fraction = 1.0
		_layout_panel()
	else:
		body.show()
		body_scroll.show()
		toggle_button.text = "Hide"
		_layout_panel()
		header_fraction = clampf(
			(header.get_combined_minimum_size().y + 24.0) / maxf(1.0, panel.size.y), 0.0, 1.0)
		_set_reveal(header_fraction)
		transition = Hologram.animate(self, _set_reveal, header_fraction, 1.0)


## Spawn immediately at the edges or arm a manual placement using the selected type and count.
func _on_spawn_pressed() -> void:
	quantity.apply()
	_cancel_placement()
	var enemy_type: int = enemy_selector.get_selected_id()
	var count: int = int(quantity.value)
	if location_selector.selected == 0:
		spawn_requested.emit(enemy_type, count, Vector2.INF)
	else:
		pending_enemy = enemy_type
		_arm_placement(Placement.ENEMY, count)


## Open the selected number of ordinary portals randomly or at the clicked placement.
func _on_energy_pressed() -> void:
	quantity.apply()
	_cancel_placement()
	if location_selector.selected == 0:
		energy_requested.emit(int(quantity.value), Vector2.INF)
	else:
		_arm_placement(Placement.ENERGY, int(quantity.value))


## Request the selected full campaign wave after releasing any focused edit field.
func _on_wave_pressed() -> void:
	wave_selector.apply()
	_cancel_placement()
	wave_requested.emit(int(wave_selector.value))


## Apply the explicitly edited energy balance; do not change energy while typing.
func _on_set_energy_pressed() -> void:
	energy_value.apply()
	_cancel_placement()
	set_energy_requested.emit(int(energy_value.value))


## Apply the explicitly edited cash balance; do not change cash while typing.
func _on_set_money_pressed() -> void:
	money_value.apply()
	_cancel_placement()
	set_money_requested.emit(int(money_value.value))


## Capture arena mouse presses until a click completes or cancels the requested placement.
func _arm_placement(kind: Placement, count: int) -> void:
	placement_kind = kind
	pending_count = count
	placement.mouse_filter = Control.MOUSE_FILTER_STOP
	set_notice("Click arena to place. Right-click or Esc cancels.")


## Release the arena input without spawning anything.
func _cancel_placement() -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	if focused != null and panel.is_ancestor_of(focused):
		focused.release_focus()
	if placement_kind != Placement.NONE:
		set_notice("Placement cancelled.")
	placement_kind = Placement.NONE
	placement.mouse_filter = Control.MOUSE_FILTER_IGNORE


## Accept placement clicks before gameplay can fire; emit once at the clicked viewport location.
func _on_placement_input(event: InputEvent) -> void:
	if placement_kind == Placement.NONE:
		return
	if event is not InputEventMouseButton or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	placement.accept_event()
	var kind: Placement = placement_kind
	_cancel_placement()
	if event.button_index == MOUSE_BUTTON_RIGHT:
		return
	if kind == Placement.ENEMY:
		spawn_requested.emit(pending_enemy, pending_count, event.position)
	else:
		energy_requested.emit(pending_count, event.position)


## Escape cancels manual placement without pausing the game or changing its selected weapon.
func _unhandled_key_input(event: InputEvent) -> void:
	if placement_kind != Placement.NONE and event.is_pressed() and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_cancel_placement()


## Cancel pending placement and request combatant/effect cleanup.
func _on_clear_pressed() -> void:
	_cancel_placement()
	clear_requested.emit()


## Cancel pending placement and request a player reset.
func _on_reset_pressed() -> void:
	_cancel_placement()
	reset_requested.emit()


## Request a clean progression slate independently of the ordinary repair/reset action.
func _on_reset_progression_pressed() -> void:
	_cancel_placement()
	reset_progression_requested.emit()


## Cancel pending placement and request a return to the main menu.
func _on_exit_pressed() -> void:
	_cancel_placement()
	exit_requested.emit()
