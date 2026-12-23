extends CanvasLayer

signal slot_selected(slot: int)
var content: VBoxContainer
var status: Label
var shade: ColorRect
var panel: PanelContainer
var leaving: bool = false
signal dismissed
const FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")

## Construct the slot chooser using the existing square-edged shop palette and font.
func _ready() -> void:
	layer = 30
	shade = ColorRect.new()
	shade.color = Color("#10131866")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel = PanelContainer.new()
	center.add_child(panel)
	panel.theme = menu_theme()
	content = VBoxContainer.new()
	content.custom_minimum_size.x = 620
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)
	refresh()
	shade.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(shade, "modulate:a", 1.0, 0.2)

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

## Return a new theme matching the ship systems UI without mutating shared resources.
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
	if Savecontrol.select_slot(slot):
		slot_selected.emit(slot)
		queue_free()
	else:
		status.text = "Unable to open this save."

## Ask explicitly before deleting progress from disk.
func _confirm_delete(slot: int) -> void:
	var dialog: ConfirmationDialog = ConfirmationDialog.new()
	dialog.dialog_text = "Permanently delete campaign slot %d?" % slot
	add_child(dialog)
	dialog.confirmed.connect(_delete.bind(slot, dialog))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

## Delete the confirmed slot and refresh the visible rows; show errors without hiding them.
func _delete(slot: int, dialog: ConfirmationDialog) -> void:
	dialog.queue_free()
	if Savecontrol.delete_slot(slot):
		refresh()
	else:
		status.text = "Unable to delete the save."

	
## Fade the save panel out without replacing the persistent space background.
func _close() -> void:
	if leaving:
		return
	leaving = true
	var tween: Tween = create_tween()
	tween.tween_property(shade, "modulate:a", 0.0, 0.18)
	await tween.finished
	dismissed.emit()
	queue_free()
