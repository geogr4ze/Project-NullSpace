extends CanvasLayer

var restarting: bool = false
const CampaignMenu = preload("res://scripts/campaign_menu.gd")
var can_resume: bool = false

## Place the overlay above the game and allow processing while the scene tree is paused.
func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS

const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const Hologram = preload("res://scripts/visuals/hologram_reveal.gd")
const StatGlyphs = preload("res://scripts/visuals/stat_glyphs.gd")
const RESULT_SIZE := Vector2(1120, 700)
var result_frame: Control
var result_shade: ColorRect
var result_panel: PanelContainer
var result_clip: Control
var result_line: ColorRect
var result_transition: Tween
var result_fraction: float = 0.0
var result_border: int = UITheme.BORDER

## Display a responsive result page: prominent score and source at left, scrollable stats at right.
func show_result(won: bool, result: Dictionary = {}) -> void:
	result_shade = ColorRect.new()
	result_shade.color = Color("#101318cc")
	add_child(result_shade)
	result_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_frame = Control.new()
	result_shade.add_child(result_frame)
	result_panel = PanelContainer.new()
	result_panel.theme = CampaignMenu.menu_theme()
	var reveal: Dictionary = Hologram.attach(result_frame, result_panel)
	result_clip = reveal.clip
	result_line = reveal.line
	result_panel.size = RESULT_SIZE
	var content: VBoxContainer = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	result_panel.add_child(content)
	var title: Label = _label("CAMPAIGN COMPLETE" if won else "SIGNAL LOST", 38,
		Color("#e2bc67") if won else Color("#e77c7c"))
	content.add_child(title)
	var body: HBoxContainer = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 16)
	content.add_child(body)
	var summary: VBoxContainer = VBoxContainer.new()
	summary.custom_minimum_size.x = 330.0
	summary.add_theme_constant_override("separation", 8)
	body.add_child(summary)
	var statistics: Dictionary = Savecontrol.normalized_stats(result.get("stats", {}))
	summary.add_child(_label("FINAL SCORE", 20, Color("#aeb8c5")))
	summary.add_child(_label(str(result.get("score", 0)), 54, Color("#e2bc67")))
	var seconds: int = int(statistics["combat_seconds"])
	summary.add_child(_label("Wave %d   |   %02d:%02d" % [
		result.get("wave", Wavecontrol.wave), floori(seconds / 60.0), seconds % 60], 22))
	if not won:
		_add_killer(summary, result)
	if Savecontrol.enabled():
		var recovery: String = "Run ended permanently"
		if won:
			recovery = "Endless mode" if Savecontrol.difficulty == Savecontrol.EASY else (
				"Endless mode • permanent death")
		elif not Savecontrol.record.get("ended", false) and result.get("saved", true):
			recovery = "Retry Wave %d" % Savecontrol.record.get("auto", {}).get("wave", 1)
		summary.add_child(_label(Savecontrol.DIFFICULTY_NAMES[Savecontrol.difficulty] + " • " +
			recovery, 20, Color("#aeb8c5")))
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var groups: VBoxContainer = VBoxContainer.new()
	groups.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	groups.add_theme_constant_override("separation", 10)
	scroll.add_child(groups)
	_add_group(groups, "COMBAT", ["damage_dealt", "damage_taken", "enemies_defeated",
		"hull_healed", "shield_recovered", "best_kill_streak"], statistics)
	_add_group(groups, "PRIMARY WEAPONS", ["primary1_shots", "primary2_shots",
		"primary3_shots"], statistics)
	_add_group(groups, "ALTERNATE ABILITIES", ["alternate1_used", "alternate2_used",
		"alternate3_used", "alternate1_kills", "alternate2_kills", "alternate3_kills"], statistics)
	_add_group(groups, "ECONOMY", ["credits_earned", "credits_spent", "energy_collected",
		"energy_consumed"], statistics)
	_add_group(groups, "SCORING", ["enhanced_kills", "kill_bonus_score", "wave_bonus_score",
		"flawless_waves"], statistics)
	can_resume = Savecontrol.enabled() and not Savecontrol.record.is_empty() and (
		not Savecontrol.record.get("ended", false)) and (
		result.get("saved", true))
	if Savecontrol.enabled() and not result.get("saved", true):
		content.add_child(_label("SAVE FAILED — check storage before leaving.", 22,
			Color("#e77c7c")))
	var footer: HBoxContainer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	content.add_child(footer)
	var restart: Button = Button.new()
	restart.text = "Restart" if not Savecontrol.enabled() else (
		"Continue to endless" if won else ("Retry wave" if Savecontrol.difficulty == Savecontrol.EASY
			else "Retry from checkpoint"))
	restart.visible = not Savecontrol.enabled() or can_resume
	restart.pressed.connect(_restart)
	footer.add_child(restart)
	var home_button: Button = Button.new()
	home_button.text = "Return to main menu"
	home_button.pressed.connect(_home)
	footer.add_child(home_button)
	var quit_button: Button = Button.new()
	quit_button.text = "Quit"
	quit_button.pressed.connect(_quit)
	footer.add_child(quit_button)
	for button: Button in [restart, home_button, quit_button]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	result_shade.resized.connect(_layout_result)
	_layout_result()
	_set_result_reveal(0.0)
	result_transition = Hologram.animate(self, _set_result_reveal, 0.0, 1.0)
	if restart.visible:
		restart.grab_focus()
	else:
		home_button.grab_focus()

## Create a readable label using the same font and accents as the other HUD panels.
func _label(value: String, size: int, tint: Color = Color("#e9edf3")) -> Label:
	var label: Label = Label.new()
	label.text = value
	label.add_theme_color_override("font_color", tint)
	label.add_theme_font_size_override("font_size", size)
	return label

## Display the exact fatal enemy frame without upscaling it with linear filtering.
func _add_killer(parent: VBoxContainer, result: Dictionary) -> void:
	var killer: Dictionary = result.get("killer", {})
	parent.add_child(_label("ELIMINATED BY", 20, Color("#aeb8c5")))
	if killer.has("texture") and killer.texture != null:
		var sprite: TextureRect = TextureRect.new()
		sprite.texture = killer.texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.custom_minimum_size = Vector2(190, 190)
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		parent.add_child(sprite)
	var name_label: Label = _label("%s%s" % ["Enhanced " if killer.get("enhanced", false) else "",
		Wavecontrol.enemy_display_name(killer.get("enemy_id", ""), killer.get("name", "Unknown"))], 30)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(name_label)
	var attack: String = result.get("attack", "")
	parent.add_child(_label("Contact Kill" if attack == "Collision" else attack,
		20, Color("#aeb8c5")))

## Make a compact two-column category, each metric with its own hand-authored pixel icon.
func _add_group(parent: VBoxContainer, heading: String, keys: Array, stats: Dictionary) -> void:
	parent.add_child(_label(heading, 23, Color("#499bff")))
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	for key: String in keys:
		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", CampaignMenu.style(
			Color("#1c2129"), Color("#434b57"), 8))
		grid.add_child(card)
		var row: HBoxContainer = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)
		var glyph: TextureRect = TextureRect.new()
		glyph.texture = StatGlyphs.texture(key)
		glyph.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		glyph.modulate = Color("#e2bc67") if heading in ["ECONOMY", "SCORING"] else Color("#8daac7")
		glyph.custom_minimum_size = Vector2(28, 28)
		glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(glyph)
		var labels: VBoxContainer = VBoxContainer.new()
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(labels)
		labels.add_child(_label(Savecontrol.STAT_NAMES[key], 17, Color("#aeb8c5")))
		labels.add_child(_label(str(int(stats.get(key, 0))), 27))

## Preserve the fixed logical layout across screen sizes, with scrollable categories inside.
func _layout_result() -> void:
	Hologram.center(result_frame, result_shade.size, RESULT_SIZE)
	var border: int = PixelAlignment.border_width(
		get_viewport().get_final_transform().scaled(result_frame.scale))
	if border != result_border:
		result_border = border
		result_panel.theme = UITheme.build(23, result_border, 10, 20)
	_set_result_reveal(result_fraction)

## Reveal the fixed result layout with the same holographic scan as other menus.
func _set_result_reveal(value: float) -> void:
	result_fraction = value
	Hologram.apply_clip(result_clip, result_panel, result_line, RESULT_SIZE, value, result_border)

## Reverse the reveal before navigation; keep the paused input barrier until the scene changes.
func _retract_result() -> void:
	if result_transition != null and result_transition.is_valid():
		result_transition.kill()
	result_transition = Hologram.animate(self, _set_result_reveal, result_fraction, 0.0)
	await result_transition.finished

## Guard against repeated restart clicks and defer the reload out of the input callback.
func _restart() -> void:
	if restarting or (Savecontrol.enabled() and not can_resume):
		return
	restarting = true
	# Restart is deferred out of the button's input callback.
	_reload.call_deferred()

## Reset shared run state and reload the current scene; unpause on success and report errors.
func _reload() -> void:
	await _retract_result()
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	var tree: SceneTree = get_tree()
	Settingscontrol.gameplay_entry = true
	var error: Error = tree.reload_current_scene()
	tree.paused = false
	if error != OK:
		Settingscontrol.gameplay_entry = false
		push_error("Could not restart: " + str(error))
		tree.paused = true
		restarting = false
		result_transition = Hologram.animate(self, _set_result_reveal, 0.0, 1.0)

## Leave the completed run without saving, deferring scene replacement outside the button event.
func _home() -> void:
	if restarting:
		return
	restarting = true
	_leave_for_home.call_deferred()


## Return to the existing home scene; restore result controls on failure.
func _leave_for_home() -> void:
	await _retract_result()
	result_shade.hide()
	var hud: Node = get_parent().get_node_or_null("game_hud")
	if hud != null and hud.has_method("shutdown"):
		await hud.shutdown()
	var error: Error = Settingscontrol.return_home(get_tree())
	if error != OK:
		if hud != null and hud.has_method("recover_shutdown"):
			hud.recover_shutdown()
		result_shade.show()
		restarting = false
		result_transition = Hologram.animate(self, _set_result_reveal, 0.0, 1.0)
		push_error("Could not return to main menu: " + str(error))


## Request termination of the game through the scene tree.
func _quit() -> void:
	get_tree().quit()
