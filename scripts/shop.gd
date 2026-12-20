extends Node2D

const FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")
const INK := Color("#101318")
const PANEL := Color("#1c2129")
const FRAME := Color("#747b86")
const BLUE := Color("#499bff")
const TEXT := Color("#e9edf3")
const GOLD := Color("#e2bc67")
const MUTED := Color("#aeb8c5")
const ANIMATION_SECONDS: float = 0.20

var closing: bool = false
var canvas: CanvasLayer
var overlay: Control
var panel: PanelContainer
var balance_label: Label
var exit_button: Button
var tab_row: HFlowContainer
var compact_rows: bool = false
var items: VBoxContainer
var scroll: ScrollContainer
var active_tab: String = "Ship"
var tab_buttons: Dictionary = {}
var upgrade_buttons: Dictionary = {}
var transition: Tween

## Create the opaque screen-space shop over the paused arena, with no gameplay scene replacement.
func _ready() -> void:
	canvas = CanvasLayer.new()
	canvas.layer = 20
	add_child(canvas)
	overlay = Control.new()
	canvas.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	# A transparent input blocker leaves the frozen arena visible around the solid panel.
	panel = PanelContainer.new()
	panel.clip_contents = true
	panel.theme = _shop_theme()
	overlay.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", _style(INK, BLUE, 2, 20))
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var header: HFlowContainer = HFlowContainer.new()
	content.add_child(header)
	var title: Label = _label("SHIP SYSTEMS", 34, TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	balance_label = _label("", 28, GOLD)
	header.add_child(balance_label)
	exit_button = Button.new()
	exit_button.text = "Return to game"
	exit_button.pressed.connect(_on_button_pressed)
	header.add_child(exit_button)
	tab_row = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 8)
	content.add_child(tab_row)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	content.add_child(scroll)
	items = VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 8)
	var gutter: MarginContainer = MarginContainer.new()
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right", 10)
	scroll.add_child(gutter)
	gutter.add_child(items)
	Signalbus.shop_money_changed.connect(_on_balance_changed)
	_layout_panel()
	overlay.resized.connect(_layout_panel)
	_refresh()
	# Scale the solid display, not its opacity, for the hologram opening effect.
	panel.resized.connect(_center_pivot)
	_center_pivot()
	panel.scale = Vector2(0.03, 0.04)
	transition = create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	transition.tween_property(panel, "scale", Vector2.ONE, ANIMATION_SECONDS)

## Create a square-edged HUD-style panel with fully opaque fill and uniform margins.
func _style(fill: Color, outline: Color, border: int, margin: int = 8) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(border)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin
	style.content_margin_bottom = margin
	return style

## Build theme colors and the same font family used by the compact player HUD.
func _shop_theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 22
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_disabled_color", "Button", MUTED)
	theme.set_stylebox("normal", "Button", _style(PANEL, FRAME, 1))
	theme.set_stylebox("hover", "Button", _style(Color("#253747"), BLUE, 2))
	theme.set_stylebox("pressed", "Button", _style(Color("#20394c"), BLUE, 2))
	theme.set_stylebox("disabled", "Button", _style(INK, Color("#353a43"), 1))
	theme.set_stylebox("focus", "Button", _style(Color.TRANSPARENT, BLUE, 2))
	return theme

## Create a themed label with a requested font size and color.
func _label(value: String, font_size: int, tint: Color) -> Label:
	var label: Label = Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

## Fit the overlay to the available viewport and reflow upgrade rows at smaller widths.
## Preserve the selected category and scroll position on layout changes.
func _layout_panel() -> void:
	var margin_x: float = clampf(overlay.size.x * 0.06, 12.0, 100.0)
	var margin_y: float = clampf(overlay.size.y * 0.08, 12.0, 75.0)
	panel.offset_left = margin_x
	panel.offset_right = -margin_x
	panel.offset_top = margin_y
	panel.offset_bottom = -margin_y
	var next_compact: bool = overlay.size.x - 2.0 * margin_x < 1000.0
	if next_compact == compact_rows:
		return
	compact_rows = next_compact
	if not upgrade_buttons.is_empty() and not closing:
		_on_balance_changed()

## Center the transform origin after the container lays out or the window resizes.
func _center_pivot() -> void:
	panel.pivot_offset = panel.size * 0.5

## Remove UI children immediately from layout, deferring instance destruction safely.
func _clear(container: Control) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()

## Select an available tab; reset vertical scroll only when changing categories.
func _select(tab: String) -> void:
	if closing or not Shopcontrol.tab_available(tab):
		return
	if tab == active_tab:
		tab_buttons[tab].set_pressed_no_signal(true)
		return
	active_tab = tab
	scroll.scroll_vertical = 0
	_refresh()

## Attempt the requested purchase, retaining the active tab and scroll position.
func _purchase(id: String) -> void:
	if closing:
		return
	Shopcontrol.buy(id)

## Refresh prices and affordability whenever a real balance transaction completes.
## Preserve scroll position so buying a tier never sends the user to the top of the tab.
func _on_balance_changed() -> void:
	if closing:
		return
	var previous_scroll: int = scroll.scroll_vertical
	_refresh()
	scroll.set_deferred("scroll_vertical", previous_scroll)

## Rebuild available tabs and active categories from the shared catalogue and current credits.
func _refresh() -> void:
	balance_label.text = "$%d" % int(Shopcontrol.shopmoney)
	_clear(tab_row)
	_clear(items)
	tab_buttons.clear()
	upgrade_buttons.clear()
	for tab: String in Shopcontrol.TABS:
		if not Shopcontrol.tab_available(tab):
			continue
		var button: Button = Button.new()
		button.text = tab
		button.toggle_mode = true
		button.button_pressed = tab == active_tab
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select.bind(tab))
		tab_row.add_child(button)
		tab_buttons[tab] = button
	var group: String = ""
	for id: String in Shopcontrol.UPGRADES:
		var item: Dictionary = Shopcontrol.UPGRADES[id]
		if item["tab"] != active_tab or not Shopcontrol.item_available(id):
			continue
		if group != item["group"]:
			group = item["group"]
			items.add_child(_label(group, 24, BLUE))
		_add_item(id, item)

## Create an upgrade row with actual level, next increment, price, and purchase availability.
func _add_item(id: String, item: Dictionary) -> void:
	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _style(PANEL, Color("#434b57"), 1, 10))
	items.add_child(card)
	var row: BoxContainer
	if compact_rows:
		row = VBoxContainer.new()
	else:
		row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var details: VBoxContainer = VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var title: Label = _label(item["label"], 24, TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(title)
	var description: Label = _label(item["effect"], 19, MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(description)
	var controls: HBoxContainer = HBoxContainer.new()
	controls.add_theme_constant_override("separation", 12)
	controls.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.add_child(controls)
	var level: int = Shopcontrol.upgrade_level(id)
	var count: int = item["max"]
	var equipment: bool = id.begins_with("unlock_")
	if equipment and Shopcontrol.owns(id):
		level = count
	var tiers: HBoxContainer = HBoxContainer.new()
	tiers.custom_minimum_size = Vector2(124.0, 0.0)
	controls.add_child(tiers)
	for index: int in count:
		var segment: ColorRect = ColorRect.new()
		segment.color = BLUE if index < level else Color("#343943")
		segment.custom_minimum_size = Vector2(16, 16)
		segment.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tiers.add_child(segment)
	var progress: Label = _label("%d/%d" % [level, count], 20, TEXT)
	progress.custom_minimum_size.x = 55.0
	controls.add_child(progress)
	var button: Button = Button.new()
	button.custom_minimum_size.x = 120.0
	button.text = ("Owned" if equipment else "MAX") if level >= count else (
		"$%d" % Shopcontrol.upgrade_cost(id)
	)
	button.disabled = not Shopcontrol.can_buy(id)
	button.pressed.connect(_purchase.bind(id))
	controls.add_child(button)
	upgrade_buttons[id] = button

## Consume Escape or the shop hotkey while paused and close the overlay once.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_echo() and (event.is_action_pressed("ui_cancel")
			or event.is_action_pressed("shop")):
		get_viewport().set_input_as_handled()
		_on_button_pressed()

## Retract the solid panel and resume the same scene, without invalidating its live game state.
func _on_button_pressed() -> void:
	if closing:
		return
	closing = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	exit_button.disabled = true
	for button: Button in upgrade_buttons.values():
		button.disabled = true
	for button: Button in tab_buttons.values():
		button.disabled = true
	if transition != null and transition.is_valid():
		transition.kill()
	transition = create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	transition.tween_property(panel, "scale", Vector2(0.03, 0.04), ANIMATION_SECONDS)
	await transition.finished
	Shopcontrol.shop_open = false
	get_tree().paused = false
	queue_free()
