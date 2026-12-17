extends CanvasLayer

signal spawn_requested(enemy_type: int, count: int, viewport_location: Vector2)
signal energy_requested(count: int, viewport_location: Vector2)
signal clear_requested
signal reset_requested
signal exit_requested

const MAX_QUANTITY: int = 100
const HUD_FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")

enum Placement {NONE, ENEMY, ENERGY}

var enemy_selector: OptionButton
var quantity: SpinBox
var location_selector: OptionButton
var placement: Control
var panel: PanelContainer
var body: VBoxContainer
var notice: Label
var spawn_button: Button
var toggle_button: Button
var placement_kind: Placement = Placement.NONE
var pending_enemy: int
var pending_count: int


## Return the display name of a registered enemy, using its ID as the default label.
static func enemy_label(enemy_type: int) -> String:
	var definition: Dictionary = Wavecontrol.enemies.get(enemy_type, {})
	var id: String = definition.get("id", str(enemy_type))
	if id == "railgun":
		return "Railgunner"
	return str(definition.get("label", id.capitalize()))


## Build the sandbox controls above the existing HUD; only the panel captures normal clicks.
func _ready() -> void:
	layer = 20
	var root: Control = Control.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _build_theme()

	placement = Control.new()
	root.add_child(placement)
	placement.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	placement.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placement.gui_input.connect(_on_placement_input)

	panel = PanelContainer.new()
	root.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -320.0
	panel.offset_right = -20.0
	panel.offset_top = 20.0
	panel.offset_bottom = 20.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)

	var header: HBoxContainer = HBoxContainer.new()
	content.add_child(header)
	var title: Label = _add_label(header, "Combat Sandbox")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 20)
	toggle_button = _add_button(header, "Hide", _toggle_panel)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	content.add_child(body)

	_add_label(body, "Enemy")
	enemy_selector = OptionButton.new()
	enemy_selector.focus_mode = Control.FOCUS_NONE
	for enemy_type: int in Wavecontrol.enemies:
		enemy_selector.add_item(enemy_label(enemy_type), enemy_type)
	body.add_child(enemy_selector)
	_add_label(body, "Quantity")
	quantity = SpinBox.new()
	quantity.min_value = 1
	quantity.max_value = MAX_QUANTITY
	quantity.step = 1
	quantity.value = 1
	body.add_child(quantity)
	_add_label(body, "Location")
	location_selector = OptionButton.new()
	location_selector.add_item("Arena edges")
	location_selector.add_item("Pick location")
	location_selector.focus_mode = Control.FOCUS_NONE
	body.add_child(location_selector)

	spawn_button = _add_button(body, "Spawn enemies", _on_spawn_pressed)
	_add_button(body, "Spawn energy", _on_energy_pressed)
	body.add_child(HSeparator.new())
	_add_button(body, "Clear enemies / shots", _on_clear_pressed)
	_add_button(body, "Reset ship", _on_reset_pressed)
	_add_button(body, "Main menu", _on_exit_pressed)
	notice = _add_label(body, "Select an enemy to begin.")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.custom_minimum_size = Vector2(0.0, 50.0)


## Return a dark, square-edged HUD-style surface with readable padding.
func _surface(color: Color, border: Color, padding: float) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(2)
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


## Collapse the panel to its header, cancelling placement and releasing the arena input.
func _toggle_panel() -> void:
	_cancel_placement()
	body.visible = not body.visible
	panel.size.y = 0.0
	toggle_button.text = "Hide" if body.visible else "Show"


## Spawn immediately at the edges or arm a manual placement using the selected type and count.
func _on_spawn_pressed() -> void:
	_cancel_placement()
	var enemy_type: int = enemy_selector.get_selected_id()
	var count: int = int(quantity.value)
	if location_selector.selected == 0:
		spawn_requested.emit(enemy_type, count, Vector2.INF)
	else:
		pending_enemy = enemy_type
		_arm_placement(Placement.ENEMY, count)


## Arm manual placement of the selected number of ordinary energy pickups.
func _on_energy_pressed() -> void:
	_cancel_placement()
	_arm_placement(Placement.ENERGY, int(quantity.value))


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


## Cancel pending placement and request a return to the main menu.
func _on_exit_pressed() -> void:
	_cancel_placement()
	exit_requested.emit()
