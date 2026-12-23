extends CanvasLayer

var restarting: bool = false
const CampaignMenu = preload("res://scripts/campaign_menu.gd")
var can_resume: bool = false

## Place the overlay above the game and allow processing while the scene tree is paused.
func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS

## Build the result overlay for a win or loss, including the available restart and quit controls.
func show_result(won: bool, result: Dictionary = {}) -> void:
	var shade: ColorRect = ColorRect.new()
	shade.color = Color("#101318ed")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	center.add_child(panel)
	panel.theme = CampaignMenu.menu_theme()
	var content: VBoxContainer = VBoxContainer.new()
	content.custom_minimum_size = Vector2(560, 0)
	content.add_theme_constant_override("separation", 16)
	panel.add_child(content)
	var title: Label = Label.new()
	title.text = "CAMPAIGN COMPLETE" if won else "SIGNAL LOST"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 38)
	content.add_child(title)
	var summary: Label = Label.new()
	summary.text = "Wave %d    |    Score %d" % [result.get("wave", Wavecontrol.wave),
		result.get("score", 0)]
	summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(summary)
	var killer: Dictionary = result.get("killer", {})
	if not won and not killer.is_empty():
		var sprite: TextureRect = TextureRect.new()
		sprite.texture = killer.get("texture")
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.custom_minimum_size = Vector2(150, 150)
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		content.add_child(sprite)
		var attribution: Label = Label.new()
		attribution.text = "%s%s — %s" % ["Enhanced " if killer.get("enhanced", false) else "",
			killer.get("name", "Unknown"), result.get("attack", "")]
		attribution.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(attribution)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	content.add_child(grid)
	var statistics: Dictionary = result.get("stats", {})
	for key: String in statistics:
		var stat: Label = Label.new()
		stat.text = "%s: %d" % [key, int(statistics[key])]
		stat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(stat)
	can_resume = Savecontrol.enabled() and not Savecontrol.record.is_empty() and (
		not Savecontrol.record.get("ended", false)) and (won or Wavecontrol.wave <= 50) and result.get("saved", true)
	if Savecontrol.enabled() and not result.get("saved", true):
		var warning: Label = Label.new()
		warning.text = "SAVE FAILED — check storage before leaving."
		warning.add_theme_color_override("font_color", Color("#e77c7c"))
		content.add_child(warning)
	var restart: Button = Button.new()
	restart.text = "Restart" if not Savecontrol.enabled() else (
		"Continue to endless (permanent death)" if won else "Retry from checkpoint")
	restart.visible = not Savecontrol.enabled() or can_resume
	restart.pressed.connect(_restart)
	content.add_child(restart)
	var home_button: Button = Button.new()
	home_button.text = "Return to main menu"
	home_button.pressed.connect(_home)
	content.add_child(home_button)
	var quit_button: Button = Button.new()
	quit_button.text = "Quit"
	quit_button.pressed.connect(_quit)
	content.add_child(quit_button)
	if restart.visible:
		restart.grab_focus()
	else:
		home_button.grab_focus()

## Guard against repeated restart clicks and defer the reload out of the input callback.
func _restart() -> void:
	if restarting or (Savecontrol.enabled() and not can_resume):
		return
	restarting = true
	# Restart is deferred out of the button's input callback.
	_reload.call_deferred()

## Reset shared run state and reload the current scene; unpause on success and report errors.
func _reload() -> void:
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	var tree: SceneTree = get_tree()
	var error: Error = tree.reload_current_scene()
	tree.paused = false
	if error != OK:
		push_error("Could not restart: " + str(error))
		tree.paused = true
		restarting = false

## Leave the completed run without saving, deferring scene replacement outside the button event.
func _home() -> void:
	if restarting:
		return
	restarting = true
	_leave_for_home.call_deferred()


## Return to the existing home scene; restore result controls on failure.
func _leave_for_home() -> void:
	var error: Error = Settingscontrol.return_home(get_tree())
	if error != OK:
		restarting = false
		push_error("Could not return to main menu: " + str(error))


## Request termination of the game through the scene tree.
func _quit() -> void:
	get_tree().quit()
