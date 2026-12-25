extends CanvasLayer

const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")

const ENEMY_TIPS: Array[String] = [
	"Unidentified contacts are closing in. Keep your distance and aim carefully.",
	"Fast signatures are converging. Keep moving; do not let them surround you.",
	"Enemy ships are repairing each other. Eliminate the Conduit before its allies recover.",
	"A massive shield signature approaches. Flank its protected side or disrupt the shield.",
	"Long-range targeting detected. Watch for the warning and evade the railgun's line of fire.",
	"Unstable void signatures ahead. Stay clear of mines and their blast radius.",
	"Something is consuming our energy. Break its pickup bubbles and evade the beam."
]
const WEAPON_TIPS: Dictionary = {
	"unlock_primary2": [
		1, "Select with 2 or the mouse wheel. Hold left-click to charge a piercing wave.",
		"Alt — Repulsion Pulse: right-click to immediately stun nearby enemies and disrupt shields."
	],
	"unlock_primary3": [
		2, "Select with 3 or the mouse wheel. Hold left-click to charge and fire the laser. Watch heat.",
		"Alt — Gravity Well: right-click to toggle, hold left-click to charge, and release to throw."
	]
}

var seen: Dictionary = {}
var pending: Array[String] = []
var warning: Label
var warning_seconds: float = 0.0
var frame: Control
var panel: PanelContainer
var clip: Control
var scan: ColorRect
var heading: Label
var details: Label
var dismiss: Button
var reveal: float = 0.0
var transition: Tween

## Create independent notification and weapon-guide surfaces above gameplay/shop.
## Infer previously encountered enemies from the completed campaign roster, not display strings.
func _ready() -> void:
	layer = 22
	warning = Label.new()
	warning.theme = UITheme.build(22)
	warning.add_theme_color_override("font_color", Color("#f0ac62"))
	warning.add_theme_color_override("font_outline_color", UITheme.INK)
	warning.add_theme_constant_override("outline_size", 5)
	warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warning.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(warning)
	frame = Control.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	panel = PanelContainer.new()
	panel.theme = UITheme.build(20)
	var parts: Dictionary = Hologram.attach(frame, panel)
	clip = parts.clip
	scan = parts.line
	var rows: VBoxContainer = VBoxContainer.new()
	panel.add_child(rows)
	heading = Label.new()
	heading.add_theme_color_override("font_color", UITheme.BLUE)
	rows.add_child(heading)
	details = Label.new()
	details.custom_minimum_size.x = 420.0
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(details)
	dismiss = Button.new()
	dismiss.text = "Acknowledged"
	dismiss.pressed.connect(_dismiss_guide)
	rows.add_child(dismiss)
	frame.hide()
	get_viewport().size_changed.connect(_layout)
	Signalbus.ship_upgraded.connect(_on_purchase)
	Signalbus.wave_complete.connect(_on_wave_complete)
	Signalbus.next_wave.connect(_on_wave_started)
	Signalbus.game_over.connect(_on_game_over)
	if not Wavecontrol.sandbox_mode and not Wavecontrol.test_enable:
		for index: int in range(mini(Wavecontrol.wave - 1, Wavecontrol.campaign.size())):
			for id: int in Wavecontrol.campaign[index].counts:
				if Wavecontrol.campaign[index].counts[id] > 0:
					seen[id] = true
		_preview(Wavecontrol.wave)
	_layout()

## Fit notifications and the clipped guide to the safe extent of the current window.
func _layout() -> void:
	var size: Vector2 = get_viewport().get_visible_rect().size
	warning.size = Vector2(minf(680.0, size.x * 0.60), 1)
	warning.position = Vector2((size.x - warning.size.x) * 0.5, 18)
	panel.reset_size()
	var fit: float = minf(1.0, minf(size.x / 600.0, size.y / 420.0))
	frame.size = panel.size
	frame.scale = Vector2.ONE * fit
	frame.position = size - panel.size * fit - Vector2(20, 20)
	_set_reveal(reveal)

## Return every previously unseen type with a positive count in the supplied roster.
static func new_types(counts: Dictionary, encountered: Dictionary) -> Array[int]:
	var result: Array[int] = []
	for id: int in counts:
		if counts[id] > 0 and not encountered.has(id) and id in range(ENEMY_TIPS.size()):
			result.append(id)
	result.sort()
	return result

## Warn about all newly introduced types before a campaign wave; no spawn timing is changed.
func _preview(number: int) -> void:
	if number < 1 or number > Wavecontrol.campaign.size():
		warning.text = ""
		return
	var lines: PackedStringArray = []
	for id: int in new_types(Wavecontrol.campaign[number - 1].counts, seen):
		lines.append("INCOMING // %s\n%s" % [Wavecontrol.DISPLAY_NAMES[id], ENEMY_TIPS[id]])
	warning.text = "\n".join(lines)
	warning_seconds = 0.0
	_layout()

## Prepare the next enemy encounter using the next wave's authored roster.
func _on_wave_complete(completed: int) -> void:
	if not Wavecontrol.sandbox_mode and not Wavecontrol.test_enable:
		_preview(completed + 1)

## Mark introduced types as seen once the corresponding wave really starts.
## Keep a displayed warning for six seconds into combat, even during autoplay.
func _on_wave_started(number: int) -> void:
	if Wavecontrol.sandbox_mode or Wavecontrol.test_enable:
		return
	if number >= 1 and number <= Wavecontrol.campaign.size():
		for id: int in new_types(Wavecontrol.campaign[number - 1].counts, seen):
			seen[id] = true
	warning_seconds = 6.0

## Update visual warning duration only during gameplay; never intercept enemy scheduling.
func _process(delta: float) -> void:
	warning.visible = not Shopcontrol.shop_open and not Wavecontrol.startup_active
	if warning_seconds > 0.0:
		warning_seconds = maxf(0.0, warning_seconds - delta)
		if warning_seconds == 0.0:
			warning.text = ""

## Queue only successful weapon unlocks; restored equipment never sends this purchase event.
func _on_purchase(id: String) -> void:
	if WEAPON_TIPS.has(id):
		pending.append(id)
		if not frame.visible:
			_show_next()

## Reveal the next weapon instruction; keep dismiss disabled while the clip is moving.
func _show_next() -> void:
	if pending.is_empty():
		frame.hide()
		return
	var item: Array = WEAPON_TIPS[pending.pop_front()]
	heading.text = "ACQUIRED // " + Modecontrol.DISPLAY_NAMES[item[0]]
	details.text = item[1] + "\n\n" + item[2]
	dismiss.disabled = true
	frame.show()
	_layout()
	transition = Hologram.animate(self, _set_reveal, 0.0, 1.0)
	await transition.finished
	dismiss.disabled = false

## Apply the shared non-stretching hologram transition to the existing guide layout.
func _set_reveal(value: float) -> void:
	reveal = value
	Hologram.apply_clip(clip, panel, scan, frame.size, value)

## Dismiss one acquisition guide, then reveal any other weapon bought in the same batch.
func _dismiss_guide() -> void:
	if dismiss.disabled:
		return
	dismiss.disabled = true
	transition = Hologram.animate(self, _set_reveal, reveal, 0.0)
	await transition.finished
	_show_next()

## Never cover the end-of-run overlay with outdated guidance.
func _on_game_over(_won: bool) -> void:
	if transition != null and transition.is_valid():
		transition.kill()
	pending.clear()
	hide()
