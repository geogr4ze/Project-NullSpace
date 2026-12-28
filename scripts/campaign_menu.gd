extends CanvasLayer

const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")

signal slot_selected(slot: int)
signal dismissed
var content: VBoxContainer
var status: Label
var shade: ColorRect
var panel: PanelContainer
var leaving: bool = false
var frame: Control
var clip: Control
var line: ColorRect
var transition: Tween
var fraction: float = 0.0
var border_width: int = UITheme.BORDER
var confirming_slot: int = 0
var choosing_slot: int = 0
var viewing_result: bool = false
const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")
const PANEL_SIZE := Vector2(760, 430)

## Construct the slot chooser using the existing square-edged shop palette and font.
func _ready() -> void:
	layer = 30
	shade = ColorRect.new()
	shade.color = Color.TRANSPARENT
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(frame)
	panel = PanelContainer.new()
	panel.theme = menu_theme()
	var reveal: Dictionary = Hologram.attach(frame, panel)
	clip = reveal.clip
	line = reveal.line
	content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	refresh()
	shade.resized.connect(_layout)
	_layout()
	_play_reveal(0.0, 1.0)

## Update the centered logical layout whenever the window changes.
func _layout() -> void:
	Hologram.center(frame, shade.size, PANEL_SIZE)
	var border: int = PixelAlignment.border_width(
		get_viewport().get_final_transform().scaled(frame.scale))
	if border != border_width:
		border_width = border
		panel.theme = UITheme.build(23, border_width, 10, 20)
	panel.size = PANEL_SIZE
	_set_reveal(fraction)

## Clip the panel and draw the same materialization edge used by Upgrade Bay.
func _set_reveal(value: float) -> void:
	fraction = value
	Hologram.apply_clip(clip, panel, line, PANEL_SIZE, fraction, border_width)

## Reverse or restart a materialization from a known fraction without overlapping tweens.
func _play_reveal(start: float, finish: float) -> void:
	if transition != null and transition.is_valid():
		transition.kill()
	_set_reveal(start)
	transition = Hologram.animate(self, _set_reveal, start, finish)

## Shared square-edged menu style with readable margins and theme colours.
static func style(fill: Color, border: Color, margin: int = 12) -> StyleBoxFlat:
	return UITheme.surface(fill, border, UITheme.BORDER, margin)

## Return an independent theme using the shared menu standards.
static func menu_theme() -> Theme:
	return UITheme.build(23, UITheme.BORDER, 10, 20)

## Rebuild the three slot rows using current disk records, with delete confirmation.
func refresh() -> void:
	confirming_slot = 0
	choosing_slot = 0
	viewing_result = false
	_clear_content()
	var title: Label = Label.new()
	title.text = "CAMPAIGN SAVES"
	title.add_theme_font_size_override("font_size", 34)
	content.add_child(title)
	for slot: int in range(1, Savecontrol.SLOT_COUNT + 1):
		var data: Dictionary = Savecontrol.read_slot(slot)
		var exists: bool = FileAccess.file_exists(Savecontrol.slot_path(slot))
		var row: HBoxContainer = HBoxContainer.new()
		content.add_child(row)
		var button: Button = Button.new()
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var summary: String = "New campaign"
		if not data.is_empty():
			var wave: int = data.auto.wave
			if data.ended:
				wave = int(data.get("final_result", {}).get("wave", wave))
			summary = "%s • Wave %d" % ["Ended" if data.ended else (
				"Endless" if wave > Wavecontrol.max_wave else "Continue"), wave]
			var score: int = data.auto.score
			if data.ended:
				score = int(data.get("final_result", {}).get("score", score))
			summary += "  |  %s  |  Score %d" % [
				Savecontrol.DIFFICULTY_NAMES[data.difficulty], score]
		elif exists:
			summary = "Invalid save"
		button.text = "%02d  |  %s" % [slot, summary]
		button.disabled = exists and data.is_empty()
		button.pressed.connect(_select.bind(slot))
		row.add_child(button)
		if exists:
			var remove: Button = Button.new()
			remove.text = "Delete"
			remove.pressed.connect(_confirm_delete.bind(slot))
			row.add_child(remove)
	status = Label.new()
	content.add_child(status)
	var back: Button = Button.new()
	back.text = "Back"
	back.pressed.connect(_close)
	content.add_child(back)

## Select an existing campaign, display ended results, or ask for a new slot's difficulty.
func _select(slot: int) -> void:
	if leaving or confirming_slot > 0 or choosing_slot > 0 or viewing_result:
		return
	var data: Dictionary = Savecontrol.read_slot(slot)
	if not data.is_empty():
		if data.ended:
			_show_final_result(data)
		else:
			_open_slot(slot, data.difficulty)
	elif not FileAccess.file_exists(Savecontrol.slot_path(slot)):
		_choose_difficulty(slot)
	else:
		status.text = "Unable to open this save."

## Remove old controls before switching content without leaving the shared panel.
func _clear_content() -> void:
	for child: Node in content.get_children():
		content.remove_child(child)
		child.queue_free()

## Present three themed difficulty choices before creating a new campaign.
## No slot is selected or written unless the player confirms a mode.
func _choose_difficulty(slot: int) -> void:
	choosing_slot = slot
	_clear_content()
	var title: Label = Label.new()
	title.text = "CAMPAIGN DIFFICULTY"
	title.add_theme_font_size_override("font_size", 34)
	content.add_child(title)
	for mode: String in [Savecontrol.EASY, Savecontrol.NORMAL, Savecontrol.HARD]:
		var row: HBoxContainer = HBoxContainer.new()
		content.add_child(row)
		var choice: Button = Button.new()
		choice.text = Savecontrol.DIFFICULTY_NAMES[mode]
		choice.custom_minimum_size.x = 150.0
		choice.set_meta("ui_sound", &"confirm")
		choice.pressed.connect(_confirm_difficulty.bind(slot, mode))
		row.add_child(choice)
		var description: Label = Label.new()
		description.text = Savecontrol.DIFFICULTY_DESCRIPTIONS[mode]
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.add_theme_font_size_override("font_size", 18)
		row.add_child(description)
	status = Label.new()
	content.add_child(status)
	var back: Button = Button.new()
	back.text = "Back"
	back.pressed.connect(_back_to_slots)
	content.add_child(back)
	_play_reveal(0.0, 1.0)

## Commit the mode only for a still-empty slot; saved campaigns cannot change difficulty.
func _confirm_difficulty(slot: int, mode: String) -> void:
	if leaving or fraction < 1.0 or choosing_slot != slot:
		return
	if FileAccess.file_exists(Savecontrol.slot_path(slot)):
		refresh()
		return
	_open_slot(slot, mode)

## Hand a validated selection to the existing threaded loader and retract the chooser.
func _open_slot(slot: int, mode: String) -> void:
	if Savecontrol.select_slot(slot, mode):
		leaving = true
		slot_selected.emit(slot)
		_play_reveal(fraction, 0.0)
		await transition.finished
		queue_free()
	else:
		status.text = "Unable to open this save."

## Expose a permanent run's final score and statistics without resuming or altering the slot.
func _show_final_result(data: Dictionary) -> void:
	viewing_result = true
	_clear_content()
	var result: Dictionary = data.get("final_result", {})
	var title: Label = Label.new()
	title.text = "%s CAMPAIGN — ENDED" % Savecontrol.DIFFICULTY_NAMES[data.difficulty].to_upper()
	title.add_theme_font_size_override("font_size", 32)
	content.add_child(title)
	var summary: Label = Label.new()
	summary.text = "Wave %d  |  Score %d" % [
		result.get("wave", data.auto.wave), result.get("score", data.auto.score)]
	content.add_child(summary)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	var rows: VBoxContainer = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	var stats: Dictionary = Savecontrol.normalized_stats(result.get("stats", data.auto.stats))
	for key: String in Savecontrol.STAT_NAMES:
		var stat: Label = Label.new()
		stat.text = "%s  |  %d" % [Savecontrol.STAT_NAMES[key], int(stats[key])]
		rows.add_child(stat)
	var back: Button = Button.new()
	back.text = "Back"
	back.pressed.connect(_back_to_slots)
	content.add_child(back)
	_play_reveal(0.0, 1.0)

## Return from mode selection, results or delete confirmation to the unchanged slot list.
func _back_to_slots() -> void:
	refresh()
	_play_reveal(0.0, 1.0)

## Replace the slot rows with a themed confirmation; default focus is always Cancel.
func _confirm_delete(slot: int) -> void:
	if leaving or confirming_slot > 0 or choosing_slot > 0 or viewing_result:
		return
	confirming_slot = slot
	_clear_content()
	var title: Label = Label.new()
	title.text = "Delete campaign slot %d?" % slot
	title.add_theme_font_size_override("font_size", 34)
	content.add_child(title)
	var warning: Label = Label.new()
	warning.text = "This permanently removes this slot and its checkpoints."
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(warning)
	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(spacer)
	var buttons: HBoxContainer = HBoxContainer.new()
	content.add_child(buttons)
	var cancel: Button = Button.new()
	cancel.text = "Cancel"
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_cancel_delete)
	buttons.add_child(cancel)
	var remove: Button = Button.new()
	remove.text = "Delete permanently"
	remove.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remove.add_theme_color_override("font_color", Color("#f09494"))
	remove.set_meta("ui_sound", &"confirm")
	remove.pressed.connect(_delete.bind(slot))
	buttons.add_child(remove)
	cancel.grab_focus()
	_play_reveal(0.0, 1.0)

## Keep the slot untouched and restore the selection screen.
func _cancel_delete() -> void:
	refresh()
	_play_reveal(0.0, 1.0)

## Delete only the explicitly confirmed slot; show errors without hiding them.
func _delete(slot: int) -> void:
	if leaving or confirming_slot != slot:
		return
	var removed: bool = Savecontrol.delete_slot(slot)
	refresh()
	if not removed:
		status.text = "Unable to delete the save."
	_play_reveal(0.0, 1.0)

## Retract the save panel without replacing the persistent space background.
func _close() -> void:
	if leaving:
		return
	if confirming_slot > 0 or choosing_slot > 0 or viewing_result:
		_back_to_slots()
		return
	leaving = true
	_play_reveal(fraction, 0.0)
	await transition.finished
	dismissed.emit()
	queue_free()
