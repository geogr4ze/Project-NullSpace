extends CanvasLayer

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
var confirming_slot: int = 0
const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")
const PANEL_SIZE := Vector2(760, 430)
const FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")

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
	panel.size = PANEL_SIZE
	_set_reveal(fraction)

## Clip the panel and draw the same materialization edge used by Upgrade Bay.
func _set_reveal(value: float) -> void:
	fraction = value
	Hologram.apply_clip(clip, panel, line, PANEL_SIZE, fraction)

## Reverse or restart a materialization from a known fraction without overlapping tweens.
func _play_reveal(start: float, finish: float) -> void:
	if transition != null and transition.is_valid():
		transition.kill()
	_set_reveal(start)
	transition = Hologram.animate(self, _set_reveal, start, finish)

## Shared square-edged menu style with readable margins and theme colours.
static func style(fill: Color, border: Color, margin: int = 12) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(4)
	box.content_margin_left = margin
	box.content_margin_right = margin
	box.content_margin_top = margin
	box.content_margin_bottom = margin
	return box

## Return a new theme matching Upgrade Bay without mutating shared resources.
static func menu_theme() -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = FONT
	theme.default_font_size = 23
	theme.set_color("font_color", "Label", Color("#e9edf3"))
	theme.set_stylebox("panel", "PanelContainer", style(Color("#101318"), Color("#499bff"), 20))
	theme.set_stylebox("normal", "Button", style(Color("#1c2129"), Color("#747b86")))
	theme.set_stylebox("hover", "Button", style(Color("#253747"), Color("#499bff")))
	theme.set_stylebox("pressed", "Button", style(Color("#20394c"), Color("#499bff")))
	return theme

## Rebuild the three slot rows using current disk records, with delete confirmation.
func refresh() -> void:
	confirming_slot = 0
	for child: Node in content.get_children():
		content.remove_child(child)
		child.queue_free()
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
			summary += "  |  Score %d" % score
		elif exists:
			summary = "Invalid save"
		button.text = "%02d  |  %s" % [slot, summary]
		button.disabled = exists and (data.is_empty() or data.get("ended", false))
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

## Select a valid slot and hand control back to the existing threaded scene loader.
func _select(slot: int) -> void:
	if leaving or confirming_slot > 0:
		return
	if Savecontrol.select_slot(slot):
		leaving = true
		slot_selected.emit(slot)
		_play_reveal(fraction, 0.0)
		await transition.finished
		queue_free()
	else:
		status.text = "Unable to open this save."

## Replace the slot rows with a themed confirmation; default focus is always Cancel.
func _confirm_delete(slot: int) -> void:
	if leaving or confirming_slot > 0:
		return
	confirming_slot = slot
	for child: Node in content.get_children():
		content.remove_child(child)
		child.queue_free()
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
	if confirming_slot > 0:
		_cancel_delete()
		return
	leaving = true
	_play_reveal(fraction, 0.0)
	await transition.finished
	dismissed.emit()
	queue_free()
