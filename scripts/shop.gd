extends Node2D

const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")
const INK := Color("#101318")
const PANEL := Color("#1c2129")
const FRAME := Color("#747b86")
const BLUE := Color("#499bff")
const TEXT := Color("#e9edf3")
const GOLD := Color("#e2bc67")
const MUTED := Color("#aeb8c5")
const ANIMATION_SECONDS: float = 0.20
const MIN_PANEL_SIZE := Vector2(860.0, 490.0)
const COMPACT_WIDTH: float = 1100.0

var minimum_border: int = 4
var closing: bool = false
var canvas: CanvasLayer
var overlay: Control
var layout_frame: Control
var reveal_frame: Control
var reveal_line: ColorRect
var reveal_fraction: float = 0.0
var panel: PanelContainer
var balance_label: Label
var spent_label: Label
var displayed_balance: float = 0.0
var balance_tween: Tween
var spending_tween: Tween
var category_tween: Tween
var purchase_in_progress: bool = false
var remove_buttons: Dictionary = {}
var segment_rows: Dictionary = {}
var progress_labels: Dictionary = {}
var row_tweens: Dictionary = {}
var exit_button: Button
var tab_row: GridContainer
var compact_rows: bool = false
var items: VBoxContainer
var scroll: ScrollContainer
var active_tab: String = "Ship"
var tab_buttons: Dictionary = {}
var upgrade_buttons: Dictionary = {}
var reset_buttons: Dictionary = {}
var displayed_levels: Dictionary = {}
var pending: Dictionary = {}
var purchase_button: Button
var pending_label: Label
var transition: Tween
var restoring_scroll: bool = false
var restore_generation: int = 0

## Create the opaque screen-space shop over the live arena without changing gameplay pause state.
func _ready() -> void:
	canvas = CanvasLayer.new()
	canvas.layer = 20
	add_child(canvas)
	overlay = Control.new()
	canvas.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	# Scale the layout frame for small windows; reveal its contents using an
	# independent clipping frame, rather than stretching text or buttons.
	layout_frame = Control.new()
	layout_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(layout_frame)
	reveal_frame = Control.new()
	reveal_frame.clip_contents = true
	reveal_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_frame.add_child(reveal_frame)
	panel = PanelContainer.new()
	panel.clip_contents = true
	panel.theme = _shop_theme()
	reveal_frame.add_child(panel)
	reveal_line = ColorRect.new()
	reveal_line.color = BLUE
	reveal_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout_frame.add_child(reveal_line)
	panel.add_theme_stylebox_override("panel", _style(INK, BLUE, 2, 20))
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	content.add_child(header)
	var title: Label = _label("UPGRADE BAY", 34, TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var balance_box: VBoxContainer = VBoxContainer.new()
	balance_box.custom_minimum_size.x = 160.0
	header.add_child(balance_box)
	balance_label = _label("", 28, GOLD)
	balance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	balance_box.add_child(balance_label)
	spent_label = _label("", 18, Color("#f09494"))
	spent_label.custom_minimum_size.y = 22.0
	spent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	balance_box.add_child(spent_label)
	_set_displayed_balance(Shopcontrol.shopmoney)
	exit_button = Button.new()
	exit_button.text = "Return to game"
	exit_button.focus_mode = Control.FOCUS_NONE
	exit_button.pressed.connect(_on_button_pressed)
	header.add_child(exit_button)
	tab_row = GridContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 8)
	content.add_child(tab_row)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	content.add_child(scroll)
	var footer: HBoxContainer = HBoxContainer.new()
	content.add_child(footer)
	pending_label = _label("", 22, GOLD)
	pending_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(pending_label)
	purchase_button = Button.new()
	purchase_button.text = "Purchase"
	purchase_button.pressed.connect(_confirm_purchase)
	footer.add_child(purchase_button)
	items = VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	items.add_theme_constant_override("separation", 8)
	var gutter: MarginContainer = MarginContainer.new()
	gutter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gutter.add_theme_constant_override("margin_right", 10)
	scroll.add_child(gutter)
	gutter.add_child(items)
	Signalbus.shop_money_changed.connect(_on_balance_changed)
	Signalbus.game_over.connect(_on_game_over)
	Shopcontrol.reconcile_shop_navigation()
	active_tab = Shopcontrol.shop_tab
	scroll.get_v_scroll_bar().value_changed.connect(_on_scroll_changed)
	_layout_panel()
	overlay.resized.connect(_layout_panel)
	_refresh()
	_set_reveal(0.0)
	transition = create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	transition.tween_method(_set_reveal, 0.0, 1.0, ANIMATION_SECONDS)

## Create a square-edged HUD-style panel with fully opaque fill and uniform margins.
func _style(fill: Color, outline: Color, border: int, margin: int = 8) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(maxi(border, minimum_border))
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

## Fit a stable logical panel inside the available viewport, scaling only when necessary.
## Preserve scroll and selected category when crossing the compact layout breakpoint.
func _layout_panel() -> void:
	var margin_x: float = clampf(overlay.size.x * 0.06, 8.0, 100.0)
	var margin_y: float = clampf(overlay.size.y * 0.08, 8.0, 75.0)
	var available: Vector2 = (overlay.size - Vector2(margin_x, margin_y) * 2.0).max(Vector2.ONE)
	var fit: float = minf(1.0, minf(available.x / MIN_PANEL_SIZE.x,
		available.y / MIN_PANEL_SIZE.y))
	var viewport_transform: Transform2D = get_viewport().get_final_transform()
	var bounds: Rect2 = PixelAlignment.snap_rect(
		Rect2(Vector2(margin_x, margin_y), available), viewport_transform)
	layout_frame.position = bounds.position
	layout_frame.size = bounds.size / fit
	layout_frame.scale = Vector2.ONE * fit
	panel.size = layout_frame.size
	_set_reveal(reveal_fraction)
	var next_compact: bool = layout_frame.size.x < COMPACT_WIDTH
	var border: int = PixelAlignment.border_width(viewport_transform.scaled(Vector2.ONE * fit))
	var border_changed: bool = border != minimum_border
	if next_compact == compact_rows and not border_changed:
		return
	compact_rows = next_compact
	if border_changed:
		minimum_border = border
		_set_reveal(reveal_fraction)
		panel.theme = _shop_theme()
		panel.add_theme_stylebox_override("panel", _style(INK, BLUE, 2, 20))
	if not upgrade_buttons.is_empty() and not closing:
		_rebuild_preserving_scroll()

## Reveal the fixed-size opaque panel from a stationary, full-width top edge.
## A bright scan line follows the clipped lower edge; content is never stretched.
func _set_reveal(fraction: float) -> void:
	reveal_fraction = clampf(fraction, 0.0, 1.0)
	var height: float = maxf(minimum_border, layout_frame.size.y * reveal_fraction)
	reveal_frame.size = Vector2(layout_frame.size.x, height)
	reveal_line.size = Vector2(layout_frame.size.x, minimum_border)
	reveal_line.position = Vector2(0.0, height - minimum_border)
	reveal_line.visible = reveal_fraction < 1.0

## Remove UI children immediately from layout, deferring instance destruction safely.
func _clear(container: Control) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()

## Select an available tab, preserving the old tab's scroll and restoring the new one.
func _select(tab: String) -> void:
	if closing or not Shopcontrol.tab_available(tab):
		return
	if tab == active_tab:
		tab_buttons[tab].set_pressed_no_signal(true)
		return
	_save_navigation()
	active_tab = tab
	_refresh()
	if category_tween != null and category_tween.is_valid():
		category_tween.kill()
	items.modulate.a = 0.45
	category_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	category_tween.tween_property(items, "modulate:a", 1.0, 0.18)

## Queue the next tier without changing the ship or deducting credits.
func _purchase(id: String) -> void:
	if closing:
		return
	if _can_queue(id):
		pending[id] = int(pending.get(id, 0)) + 1
		_update_pending_rows(id)

## Refund the selected sandbox track; the balance signal rebuilds the affected rows.
func _reset_upgrade(id: String) -> void:
	if not closing:
		pending.clear()
		Shopcontrol.reset_upgrade(id)

## Update live cash/affordability without replacing controls during background income.
## Rebuild only when a purchase changes upgrade levels or unlocks categories.
func _on_balance_changed() -> void:
	if closing or purchase_in_progress:
		return
	if displayed_levels != Shopcontrol.upgrade_levels:
		_rebuild_preserving_scroll()
		return
	if balance_tween == null or not balance_tween.is_valid():
		_set_displayed_balance(Shopcontrol.shopmoney)
	else:
		_animate_balance(Shopcontrol.shopmoney)
	for id: String in upgrade_buttons:
		upgrade_buttons[id].disabled = not _can_queue(id)
	_update_purchase_footer()

## Record actual user scrolling, ignoring intermediate container reflow during restoration.
func _on_scroll_changed(_value: float) -> void:
	_save_navigation()

## Save the selected category's position before switching, closing, or rebuilding.
func _save_navigation() -> void:
	if not restoring_scroll:
		Shopcontrol.remember_shop_navigation(active_tab, scroll.scroll_vertical)

## Restore the remembered offset after container sizes and the scrollbar have settled.
## A generation guard prevents stale deferred restores from overriding rapid tab switches.
func _restore_scroll(generation: int, offset: int) -> void:
	await get_tree().process_frame
	if generation != restore_generation or closing:
		return
	scroll.scroll_vertical = offset
	restoring_scroll = false
	_save_navigation()

## Rebuild the selected category while preserving the current scroll position.
func _rebuild_preserving_scroll() -> void:
	_save_navigation()
	_refresh()

## Rebuild available tabs and active categories from the shared catalogue and current credits.
func _refresh() -> void:
	restoring_scroll = true
	restore_generation += 1
	if not purchase_in_progress and (balance_tween == null or not balance_tween.is_valid()):
		_set_displayed_balance(Shopcontrol.shopmoney)
	displayed_levels = Shopcontrol.upgrade_levels.duplicate()
	_update_purchase_footer()
	_clear(tab_row)
	_clear(items)
	tab_buttons.clear()
	upgrade_buttons.clear()
	reset_buttons.clear()
	remove_buttons.clear()
	segment_rows.clear()
	progress_labels.clear()
	for tween: Tween in row_tweens.values():
		if tween.is_valid():
			tween.kill()
	row_tweens.clear()
	Shopcontrol.reconcile_shop_navigation()
	if not Shopcontrol.tab_available(active_tab):
		active_tab = "Equipment"
	Shopcontrol.shop_tab = active_tab
	for tab: String in Shopcontrol.TABS:
		if not Shopcontrol.tab_available(tab):
			continue
		var button: Button = Button.new()
		button.text = tab
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.button_pressed = tab == active_tab
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select.bind(tab))
		tab_row.add_child(button)
		tab_buttons[tab] = button
	tab_row.columns = mini(3, tab_buttons.size()) if compact_rows else tab_buttons.size()
	var group: String = ""
	for id: String in Shopcontrol.UPGRADES:
		var item: Dictionary = Shopcontrol.UPGRADES[id]
		if item["tab"] != active_tab or not Shopcontrol.item_available(id):
			continue
		if group != item["group"]:
			group = item["group"]
			items.add_child(_label(group, 24, BLUE))
		_add_item(id, item)
	_restore_scroll(restore_generation, Shopcontrol.shop_scroll_position(active_tab))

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
	var queued: int = int(pending.get(id, 0))
	var equipment: bool = id.begins_with("unlock_")
	if equipment and Shopcontrol.owns(id):
		level = count
	var tiers: HBoxContainer = HBoxContainer.new()
	tiers.custom_minimum_size = Vector2(124.0, 0.0)
	controls.add_child(tiers)
	for index: int in count:
		var segment: ColorRect = ColorRect.new()
		segment.color = BLUE if index < level else (GOLD if index < level + queued else Color("#343943"))
		segment.custom_minimum_size = Vector2(16, 16)
		segment.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		segment.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tiers.add_child(segment)
	segment_rows[id] = tiers.get_children()
	var progress: Label = _label("%d/%d" % [level + queued, count], 20, TEXT)
	progress.custom_minimum_size.x = 55.0
	controls.add_child(progress)
	progress_labels[id] = progress
	# A permanent slot keeps the addition button fixed when subtraction appears.
	var remove_slot: Control = Control.new()
	remove_slot.custom_minimum_size = Vector2(52.0, 44.0)
	remove_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	remove_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls.add_child(remove_slot)
	var remove: Button = Button.new()
	remove.text = "−"
	remove.focus_mode = Control.FOCUS_NONE
	remove.size = remove_slot.custom_minimum_size
	remove.disabled = queued <= 0
	remove.modulate.a = 1.0 if queued > 0 else 0.0
	remove.position.x = 0.0 if queued > 0 else 10.0
	remove.pressed.connect(_remove_pending.bind(id))
	remove_slot.add_child(remove)
	remove_buttons[id] = remove
	var button: Button = Button.new()
	button.custom_minimum_size.x = 135.0
	button.focus_mode = Control.FOCUS_NONE
	button.text = ("Owned" if equipment else "MAX") if level + queued >= count else (
		"+ $%d" % Shopcontrol.tier_cost(id, level + queued)
	)
	button.disabled = not _can_queue(id)
	button.pressed.connect(_purchase.bind(id))
	controls.add_child(button)
	upgrade_buttons[id] = button
	if Wavecontrol.sandbox_mode:
		var reset: Button = Button.new()
		reset.text = "Reset"
		reset.custom_minimum_size.x = 78.0
		reset.focus_mode = Control.FOCUS_NONE
		reset.tooltip_text = "Refund all tiers of this upgrade and any dependent upgrades."
		reset.disabled = not Shopcontrol.can_reset_upgrade(id)
		reset.pressed.connect(_reset_upgrade.bind(id))
		controls.add_child(reset)
		reset_buttons[id] = reset

## Consume Escape or the shop hotkey before gameplay can handle the same input.
func _input(event: InputEvent) -> void:
	if not event.is_echo() and (event.is_action_pressed("ui_cancel")
			or event.is_action_pressed("shop")):
		get_viewport().set_input_as_handled()
		_on_button_pressed()

## Retract the solid panel and release modal input without changing scene-tree pause state.
func _on_button_pressed() -> void:
	if closing:
		return
	_save_navigation()
	closing = true
	pending.clear()
	purchase_button.disabled = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	exit_button.disabled = true
	for button: Button in upgrade_buttons.values():
		button.disabled = true
	for button: Button in reset_buttons.values():
		button.disabled = true
	for button: Button in remove_buttons.values():
		button.disabled = true
	for button: Button in tab_buttons.values():
		button.disabled = true
	if transition != null and transition.is_valid():
		transition.kill()
	transition = create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	transition.tween_method(_set_reveal, reveal_fraction, 0.0, ANIMATION_SECONDS)
	await transition.finished
	Shopcontrol.set_shop_open(false)
	queue_free()


## Discard the shop on game over without unpausing the game or covering its result overlay.
func _on_game_over(_won: bool) -> void:
	closing = true
	if transition != null and transition.is_valid():
		transition.kill()
	canvas.hide()
	Shopcontrol.set_shop_open(false)
	queue_free()

	
## Compute the exact aggregate tier cost without mutating owned upgrades.
func _pending_cost() -> int:
	var total: int = 0
	for id: String in pending:
		for offset: int in pending[id]:
			total += Shopcontrol.tier_cost(id, Shopcontrol.upgrade_level(id) + offset)
	return total

## Return whether the next tier can be selected with the projected remaining balance.
func _can_queue(id: String) -> bool:
	var cost: int = Shopcontrol.tier_cost(id, Shopcontrol.upgrade_level(id) + int(pending.get(id, 0)))
	return Shopcontrol.item_available(id) and cost > 0 and _pending_cost() + cost <= Shopcontrol.shopmoney

## Remove a single unconfirmed tier and refresh without spending credits.
func _remove_pending(id: String) -> void:
	if closing or not pending.has(id):
		return
	pending[id] -= 1
	if pending[id] <= 0:
		pending.erase(id)
	_update_pending_rows(id)

## Show total and projected remaining balance, enabling only a nonempty affordable purchase.
func _update_purchase_footer() -> void:
	var total: int = _pending_cost()
	pending_label.text = "Total $%d   |   Remaining $%d" % [
		total, int(Shopcontrol.shopmoney - total)]
	purchase_button.disabled = pending.is_empty() or total > Shopcontrol.shopmoney or closing

## Apply the validated selection once, then clear the preview; signal saves after all tiers apply.
func _confirm_purchase() -> void:
	if closing or purchase_in_progress or pending.is_empty():
		return
	var selection: Dictionary = pending.duplicate()
	var before: float = Shopcontrol.shopmoney
	pending.clear()
	purchase_in_progress = true
	var bought: bool = Shopcontrol.buy_batch(selection)
	if not bought:
		pending = selection
	_rebuild_preserving_scroll()
	purchase_in_progress = false
	if bought:
		_animate_balance(Shopcontrol.shopmoney)
		_show_spending(before - Shopcontrol.shopmoney)
		for id: String in selection:
			if segment_rows.has(id):
				var level: int = Shopcontrol.upgrade_level(id)
				for i: int in range(level - selection[id], level):
					var segment: ColorRect = segment_rows[id][i]
					segment.color = GOLD
					create_tween().tween_property(segment, "color", BLUE, 0.25)

	
## Refresh only the existing controls; animate the changed tier and subtraction button in place.
func _update_pending_rows(changed: String) -> void:
	for id: String in upgrade_buttons:
		var button: Button = upgrade_buttons[id]
		var level: int = Shopcontrol.upgrade_level(id)
		var queued: int = int(pending.get(id, 0))
		var cap: int = Shopcontrol.UPGRADES[id].max
		button.text = ("Owned" if id.begins_with("unlock_") else "MAX") if level + queued >= cap else (
			"+ $%d" % Shopcontrol.tier_cost(id, level + queued))
		button.disabled = not _can_queue(id)
		progress_labels[id].text = "%d/%d" % [level + queued, cap]
		if id != changed:
			continue
		var remove: Button = remove_buttons[id]
		remove.disabled = queued <= 0
		if row_tweens.has(id) and row_tweens[id].is_valid():
			row_tweens[id].kill()
		var tween: Tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD)
		row_tweens[id] = tween
		tween.tween_property(remove, "modulate:a", 1.0 if queued > 0 else 0.0, 0.16)
		tween.tween_property(remove, "position:x", 0.0 if queued > 0 else 10.0, 0.16)
		for index: int in cap:
			var tint: Color = BLUE if index < level else (
				GOLD if index < level + queued else Color("#343943"))
			tween.tween_property(segment_rows[id][index], "color", tint, 0.16)
		button.modulate = Color(1.25, 1.25, 1.25)
		tween.tween_property(button, "modulate", Color.WHITE, 0.16)
	_update_purchase_footer()

## Update only the visual balance; purchases always use the authoritative shop balance.
func _set_displayed_balance(value: float) -> void:
	displayed_balance = value
	balance_label.text = "$%d" % int(roundf(value))

## Count smoothly from the current visible value even if a second purchase arrives mid-animation.
func _animate_balance(target: float) -> void:
	if balance_tween != null and balance_tween.is_valid():
		balance_tween.kill()
	balance_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	balance_tween.tween_method(_set_displayed_balance, displayed_balance, target, 0.5)

## Show a short red deduction acknowledgement without shifting the header layout.
func _show_spending(amount: float) -> void:
	if spending_tween != null and spending_tween.is_valid():
		spending_tween.kill()
	spent_label.text = "−$%d" % int(roundf(amount))
	spent_label.modulate.a = 1.0
	spending_tween = create_tween()
	spending_tween.tween_interval(0.45)
	spending_tween.tween_property(spent_label, "modulate:a", 0.0, 0.45)
