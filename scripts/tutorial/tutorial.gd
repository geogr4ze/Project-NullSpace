extends "res://scripts/main.gd"

const Progress = preload("res://scripts/tutorial/tutorial_progress.gd")
const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const EnergyPickup = preload("res://scenes/energy.tscn")
const HUDStyle = preload("res://scripts/visuals/player_status_hud.gd")
const MAIN_SCENE = "res://scenes/main.tscn"
const HOME_SCENE = "res://scenes/start_page.tscn"
enum Step { AIM, MOVE, PICKUP, FIRE, ALT, DASH, ENEMIES, HULL, ENERGY, MONEY,
	SCORE, WAVE, SHOP, SETTINGS, COMPLETE }

var step: int = Step.AIM
var targets_defeated: int = 0
var initial_angle: float
var initial_cursor: Vector2
var initial_position: Vector2
var canvas: CanvasLayer
var panel: PanelContainer
var title: Label
var description: Label
var next: Button
var outline: Panel
var pickup: RigidBody2D
var target: EnemyShipScript
var leaving: bool = false

## Enter a sandbox-scoped arena before its children initialize; preserve the selected slot reference.
## No practice combat or purchases can modify campaign statistics or snapshots.
func _enter_tree() -> void:
	Wavecontrol.enter_sandbox()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()

## Reuse the live player and combat systems, then install the interactive instructional HUD.
func _ready() -> void:
	super._ready()
	Settingscontrol.gameplay_entry = false
	ship.position = get_viewport_rect().size * 0.5
	_make_interface()
	Signalbus.energy.connect(_pickup_collected)
	Signalbus.shot.connect(_shot_fired)
	Signalbus.kc_point.connect(_target_defeated)
	Signalbus.shop_open_changed.connect(_shop_changed)
	_get_controls()._set_controls(false, false, false)
	_show_step(Step.AIM)

## Add a responsive, click-through highlight and a small themed instruction panel.
func _make_interface() -> void:
	canvas = CanvasLayer.new()
	canvas.layer = 21
	add_child(canvas)
	outline = Panel.new()
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.add_theme_stylebox_override("panel",
		UITheme.surface(Color.TRANSPARENT, UITheme.BLUE, 3, 7))
	canvas.add_child(outline)
	panel = PanelContainer.new()
	panel.theme = UITheme.build(20)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(panel)
	var rows: VBoxContainer = VBoxContainer.new()
	panel.add_child(rows)
	title = Label.new()
	title.add_theme_color_override("font_color", UITheme.BLUE)
	rows.add_child(title)
	description = Label.new()
	description.custom_minimum_size.x = 390
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(description)
	next = Button.new()
	next.text = "Continue"
	next.pressed.connect(_advance_explanation)
	rows.add_child(next)
	get_viewport().size_changed.connect(_layout_instruction)
	_layout_instruction()

## Keep instructions away from the left HUD and fit the panel into smaller viewports.
func _layout_instruction() -> void:
	var view: Vector2 = get_viewport_rect().size
	panel.scale = Vector2.ONE * minf(1.0, minf(view.x / 650.0, view.y / 450.0))
	panel.reset_size()
	var dimensions: Vector2 = panel.size * panel.scale
	panel.position = view - dimensions - Vector2(18, 18)

## Return the existing combat tab controller without instantiating a second shop.
func _get_controls() -> Node2D:
	return hud.get_node("combat_controls")

## Set the highlighted training objective; create physical practice objects only once per step.
func _show_step(value: int) -> void:
	step = value
	next.visible = step >= Step.HULL
	outline.hide()
	match step:
		Step.AIM:
			initial_angle = ship.rotation
			initial_cursor = get_global_mouse_position()
			title.text = "Flight training // Aim"
			description.text = "Move your cursor around the ship to change its heading."
		Step.MOVE:
			initial_position = ship.position
			title.text = "Flight training // Movement"
			description.text = "Use WASD to travel in any direction. Your ship glides when thrust stops."
		Step.PICKUP:
			title.text = "Flight training // Energy"
			description.text = "Fly into the blue energy pickup to collect it. Energy powers every attack."
			pickup = EnergyPickup.instantiate()
			var view: Vector2 = get_viewport_rect().size
			var offset: Vector2 = Vector2(150, 0) if ship.position.x < view.x * 0.5 else Vector2(-150, 0)
			pickup.position = (ship.position + offset).clamp(Vector2(65, 65), view - Vector2(65, 65))
			add_child(pickup)
			pickup.get_node("KillTimer").stop()
		Step.FIRE:
			title.text = "Flight training // Primary"
			description.text = "Aim into open space and left-click to fire your Ion Blaster."
		Step.ALT:
			title.text = "Flight training // Alternate"
			description.text = "Right-click to switch to Alt mode. Notice the marked crosshair."
		Step.DASH:
			title.text = "Flight training // Dash"
			description.text = "Hold left-click to charge the dash, then release to travel toward your cursor."
		Step.ENEMIES:
			title.text = "Flight training // Combat"
			description.text = "The dash automatically returns to Primary. Defeat five incoming ships. 0 / 5"
			_spawn_target()
		Step.HULL:
			title.text = "Ship systems // Hull"
			description.text = "Green shows your hull. An upgraded ship also has a blue shield and a heavy weapon heat gauge. Hull and shield recover during active waves."
		Step.ENERGY:
			title.text = "Ship systems // Energy"
			description.text = "Blue counter: remaining energy. Keep collecting pickups to stay armed."
		Step.MONEY:
			title.text = "Ship systems // Credits"
			description.text = "Gold counter: credits earned from enemies. Spend them between waves."
		Step.SCORE:
			title.text = "Ship systems // Score"
			description.text = "White counter: your score rises as you defeat enemies and complete waves."
		Step.WAVE:
			title.text = "Mission control // Waves"
			description.text = "Play starts the next wave. Autoplay starts consecutive waves. In a campaign, each cleared wave autosaves your progress."
			_get_controls()._set_controls(true, true, true)
			_get_controls()._set_button_enabled(
				_get_controls().get_node("play_tab/play_button"), false)
			_get_controls()._set_button_enabled(
				_get_controls().get_node("autoplay_tab/autoplay_button"), false)
		Step.SHOP:
			title.text = "Ship systems // Upgrade Bay"
			description.text = "Open the Upgrade Bay to inspect weapons, shields and upgrades. Select an upgrade, then confirm its purchase. Close the bay when ready."
			next.hide()
		Step.SETTINGS:
			title.text = "Ship systems // Settings"
			description.text = "The top-right gear opens audio, visuals, controls and the main menu."
		Step.COMPLETE:
			title.text = "Flight training // Complete"
			description.text = "You are ready to intercept the next wave."
			next.text = "Begin campaign" if Savecontrol.active_slot > 0 else "Return to menu"
	_layout_instruction.call_deferred()

## Advance meaningful input-driven objectives and follow the currently highlighted world/HUD element.
func _process(delta: float) -> void:
	super._process(delta)
	if leaving or Shopcontrol.shop_open:
		return
	match step:
		Step.AIM:
			if (get_global_mouse_position().distance_to(initial_cursor) > 45.0
				and absf(angle_difference(initial_angle, ship.rotation)) > 0.35):
				_show_step(Step.MOVE)
		Step.MOVE:
			if ship.position.distance_to(initial_position) > 75.0:
				_show_step(Step.PICKUP)
		Step.ALT:
			if ship.secondary_alt_active:
				_show_step(Step.DASH)
		Step.DASH:
			if ship.dashing:
				_show_step(Step.ENEMIES)
	_update_highlight()

## Draw a responsive highlight around the active world object or real HUD controls.
func _update_highlight() -> void:
	var bounds: Rect2 = Rect2()
	match step:
		Step.PICKUP:
			if is_instance_valid(pickup):
				bounds = Rect2(pickup.get_global_transform_with_canvas().origin - Vector2.ONE * 32,
					Vector2.ONE * 64)
		Step.HULL:
			bounds = hud.status_hud.get_global_transform_with_canvas() * Rect2(
				Vector2(HUDStyle.ICON_ORIGIN_X, 20), Vector2(385, 52))
		Step.ENERGY, Step.MONEY, Step.SCORE:
			var label: Label = hud.status_hud.counters[step - Step.ENERGY]
			bounds = label.get_global_transform_with_canvas() * Rect2(
				Vector2(-40, 0), label.size + Vector2(40, 0))
		Step.WAVE:
			bounds = _control_bounds(_get_controls().get_node("play_tab")).merge(
				_control_bounds(_get_controls().get_node("autoplay_tab")))
		Step.SHOP:
			bounds = _control_bounds(_get_controls().get_node("shop_tab"))
		Step.SETTINGS:
			bounds = Rect2(Vector2(get_viewport_rect().size.x - 88, 0), Vector2(88, 88))
	outline.visible = bounds.has_area()
	if outline.visible:
		outline.position = bounds.position - Vector2.ONE * 5
		outline.size = bounds.size + Vector2.ONE * 10

## Convert a control's local rectangle into the training overlay's viewport coordinates.
func _control_bounds(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

## The actual pickup signal advances the energy exercise, never a simulated click.
func _pickup_collected() -> void:
	if step == Step.PICKUP:
		_show_step(Step.FIRE)

## The real successfully fired projectile advances the primary attack exercise.
func _shot_fired() -> void:
	if step == Step.FIRE:
		_show_step(Step.ALT)

## Spawn one live basic enemy at a safe distance; refresh practice energy if necessary.
func _spawn_target() -> void:
	var view: Vector2 = get_viewport_rect().size
	var offset: Vector2 = Vector2(300, 0) if ship.position.x < view.x * 0.5 else Vector2(-300, 0)
	var location: Vector2 = (ship.position + offset).clamp(Vector2(45, 45), view - Vector2(45, 45))
	target = spawn_enemy(Wavecontrol.ENEMY1, -1, targets_defeated, location)
	if ship.energy < 30:
		ship.energy = 150
		hud.update_energy(ship.energy)

## Count only the current tutorial enemy's death; spawn the next target after its removal.
func _target_defeated(generation: int, spawn_id: int) -> void:
	if step != Step.ENEMIES or generation != -1 or spawn_id != targets_defeated:
		return
	targets_defeated += 1
	if targets_defeated >= 5:
		_show_step.call_deferred(Step.HULL)
	else:
		description.text = "Defeat incoming ships. %d / 5" % targets_defeated
		_spawn_target.call_deferred()

## Wait for the real Upgrade Bay to be opened and closed before advancing.
func _shop_changed(open: bool) -> void:
	if step != Step.SHOP:
		return
	panel.visible = not open
	outline.visible = not open
	if not open:
		_show_step(Step.SETTINGS)

## Advance informational HUD steps or complete training and return to the requested destination.
func _advance_explanation() -> void:
	if step == Step.COMPLETE:
		_finish_training()
	elif step >= Step.HULL and step != Step.SHOP:
		_show_step(step + 1)

## Restart an exhausted practice encounter without creating a game-over or modifying saves.
func _death() -> void:
	if leaving:
		return
	leaving = true
	get_tree().reload_current_scene.call_deferred()

## Mark training complete and enter the selected campaign, or return from replay to home.
func _finish_training() -> void:
	if leaving:
		return
	leaving = true
	if not Progress.finish():
		push_warning("Unable to persist tutorial completion.")
	var campaign: bool = Savecontrol.active_slot > 0
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Settingscontrol.gameplay_entry = campaign
	Settingscontrol.home_reentry = not campaign
	get_tree().change_scene_to_file.call_deferred(MAIN_SCENE if campaign else HOME_SCENE)
