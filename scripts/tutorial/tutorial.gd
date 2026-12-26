extends "res://scripts/main.gd"

const Progress = preload("res://scripts/tutorial/tutorial_progress.gd")
const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")
const HUDStyle = preload("res://scripts/visuals/player_status_hud.gd")
const Shop = preload("res://scripts/shop.gd")
const MAIN_SCENE = "res://scenes/main.tscn"
const HOME_SCENE = "res://scenes/start_page.tscn"
const PANEL_SIZE := Vector2(720, 218)
const TYPE_RATE: float = 22.0
const TASK_HOLD_SECONDS: float = 2.0
const TEXT_FADE_SECONDS: float = 0.65
const SPOTLIGHT_SECONDS: float = 0.25
const DIM_ALPHA: float = 0.65
const TRAINING_CREDITS: int = 500
enum Step { AIM, MOVE, PICKUP, FIRE, ALT, DASH, ENEMIES, HULL, ENERGY, MONEY,
	SCORE, WAVE, SHOP, SETTINGS, COMPLETE }

var step: int = Step.AIM
var pending_step: int = -1
var typed_characters: float = 0.0
var cursor_clock: float = 0.0
var hold_elapsed: float = 0.0
var fade_elapsed: float = 0.0
var message_title: String = ""
var message_body: String = ""
var targets_defeated: int = 0
var initial_angle: float
var initial_cursor: Vector2
var initial_position: Vector2
var movement_observed: bool = false
var canvas: CanvasLayer
var panel: PanelContainer
var title: Label
var description: Label
var next: Button
var outline: Panel
var dim_regions: Array[ColorRect] = []
var spotlight_bounds: Rect2
var spotlight_opacity: float = 0.0
var outline_opacity: float = 0.0
var portal: Node2D
var pickup: RigidBody2D
var target: EnemyShipScript
var leaving: bool = false
var shop_practiced: bool = false
var border_width: int = UITheme.BORDER

## Enter a sandbox-scoped arena before its children initialize; preserve the selected slot reference.
## No practice combat or purchases can modify campaign statistics or snapshots.
func _enter_tree() -> void:
	Wavecontrol.enter_sandbox()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()

## Reuse the live arena and instructions; only a prologue entry uses the ship-only power-up.
func _ready() -> void:
	var from_prologue: bool = Settingscontrol.prologue_entry
	super._ready()
	Settingscontrol.gameplay_entry = false
	ship.start(get_viewport_rect().size * 0.5)
	_make_interface()
	Signalbus.spawn_energy.connect(_training_pickup_spawned)
	Signalbus.energy.connect(_pickup_collected)
	Signalbus.shot.connect(_shot_fired)
	Signalbus.kc_point.connect(_target_defeated)
	Signalbus.shop_open_changed.connect(_shop_changed)
	_get_controls()._set_controls(false, false, false)
	_show_step(Step.AIM)
	if from_prologue:
		panel.modulate.a = 0.0
		await hud.power_up(score, _reveal_entry_panel)
		# Start the first objective only after input is unlocked; ignore cursor travel during entry.
		_show_step(Step.AIM)

## Fade the instruction hologram in after the HUD, even while the live arena is paused.
## Return the tween so the shared HUD startup cannot unlock input before the panel is visible.
func _reveal_entry_panel() -> Tween:
	var reveal: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	reveal.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	reveal.tween_property(panel, "modulate:a", 1.0, 0.35)
	return reveal

## Create four click-through shading strips, a spotlight outline and the persistent bordered panel.
## The overlay sits above all gameplay UI, but is hidden while the settings modal owns input.
func _make_interface() -> void:
	canvas = CanvasLayer.new()
	canvas.layer = 31
	add_child(canvas)
	for index: int in 4:
		var region: ColorRect = ColorRect.new()
		region.color = Color(0, 0, 0, 0)
		region.mouse_filter = Control.MOUSE_FILTER_IGNORE
		canvas.add_child(region)
		dim_regions.append(region)
	outline = Panel.new()
	outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outline.add_theme_stylebox_override("panel",
		UITheme.surface(Color.TRANSPARENT, UITheme.BLUE, UITheme.BORDER, 7))
	outline.hide()
	canvas.add_child(outline)
	panel = PanelContainer.new()
	panel.theme = UITheme.build(20)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.add_child(panel)
	var rows: VBoxContainer = VBoxContainer.new()
	panel.add_child(rows)
	title = Label.new()
	title.custom_minimum_size.y = 26.0
	title.add_theme_color_override("font_color", UITheme.BLUE)
	rows.add_child(title)
	description = Label.new()
	# Reserve the full three-line body while typing, so the border never shrinks.
	description.custom_minimum_size.y = 78.0
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(description)
	next = Button.new()
	next.text = "Continue"
	next.pressed.connect(_advance_explanation)
	rows.add_child(next)
	hud.settings_menu.modal.visibility_changed.connect(_sync_overlay_visibility)
	get_viewport().size_changed.connect(_layout_instruction)
	_layout_instruction()

## Keep the bottom-centered hologram clear of the docked wave buttons at compact sizes.
## Use the shared font and a display-pixel-aligned border; do not stretch the text.
func _layout_instruction() -> void:
	var view: Vector2 = get_viewport_rect().size
	var fit: float = minf(1.0, minf(view.x / 1100.0, view.y / 580.0))
	panel.scale = Vector2.ONE * maxf(0.01, fit)
	panel.size = PANEL_SIZE
	var transform: Transform2D = get_viewport().get_final_transform()
	panel.position = PixelAlignment.snap_point(
		Vector2((view.x - panel.size.x * fit) * 0.5, view.y - (panel.size.y + 18.0) * fit),
		transform)
	var border: int = PixelAlignment.border_width(transform.scaled(panel.scale))
	if border != border_width:
		border_width = border
		panel.theme = UITheme.build(20, border_width)
	_update_highlight(0.0)

## Hide the whole tutorial surface for an open settings modal, even while gameplay is paused.
func _sync_overlay_visibility() -> void:
	canvas.visible = not hud.settings_menu.modal.visible

## Return the existing combat tab controller without instantiating a second shop.
func _get_controls() -> Node2D:
	return hud.get_node("combat_controls")

## Begin a single training objective, resetting only display timing and the relevant practice state.
## The hologram remains opaque; its title and body are typed from their stored strings.
func _show_step(value: int) -> void:
	step = value
	pending_step = -1
	typed_characters = 0.0
	cursor_clock = 0.0
	hold_elapsed = 0.0
	fade_elapsed = 0.0
	_set_message_opacity(1.0)
	next.visible = step >= Step.HULL and step != Step.SHOP
	next.disabled = true
	next.text = "Continue"
	hud.status_hud.training_spotlight_row = -1
	hud.status_hud.training_spotlight_tabs.clear()
	hud.settings_menu.training_reveal = step == Step.SETTINGS
	match step:
		Step.AIM:
			initial_angle = ship.rotation
			initial_cursor = get_global_mouse_position()
			message_title = "Flight training // Aim"
			message_body = "Move your cursor around the ship to change its heading."
		Step.MOVE:
			initial_position = ship.position
			movement_observed = false
			message_title = "Flight training // Movement"
			message_body = "Use WASD to travel in any direction. Your ship glides when thrust stops."
		Step.PICKUP:
			message_title = "Flight training // Energy"
			message_body = "An energy portal is opening. Fly into the blue pickup to power your attacks."
			_spawn_training_portal()
		Step.FIRE:
			message_title = "Flight training // Primary"
			message_body = "Aim into open space and left-click to fire your Ion Blaster."
		Step.ALT:
			message_title = "Flight training // Alternate"
			message_body = "Right-click to switch to Alt mode. Notice the marked crosshair."
		Step.DASH:
			message_title = "Flight training // Dash"
			message_body = "In Alt mode, hold left-click to charge the dash, then release toward your cursor."
		Step.ENEMIES:
			message_title = "Flight training // Combat"
			message_body = "The dash automatically returns to Primary. Defeat five incoming ships."
			_spawn_target()
		Step.HULL:
			message_title = "Ship systems // Hull"
			message_body = ("Green shows your hull. An upgraded ship also has a blue shield and a "
				+ "heavy weapon heat gauge. Hull and shield recover during active waves.")
			hud.status_hud.training_spotlight_row = 0
		Step.ENERGY:
			message_title = "Ship systems // Energy"
			message_body = "Energy powers your weapons and abilities. Keep collecting pickups to stay armed."
			hud.status_hud.training_spotlight_row = 3
		Step.MONEY:
			message_title = "Ship systems // Credits"
			message_body = "Earn credits by defeating enemies. Spend them on upgrades between waves."
			hud.status_hud.training_spotlight_row = 4
		Step.SCORE:
			message_title = "Ship systems // Score"
			message_body = "Your score increases as you defeat enemies and complete waves."
			hud.status_hud.training_spotlight_row = 5
		Step.WAVE:
			message_title = "Mission control // Waves"
			message_body = ("Play starts the next wave. Autoplay starts consecutive waves. "
				+ "In a campaign, each cleared wave autosaves your progress.")
			_set_training_tabs(false)
			hud.status_hud.training_spotlight_tabs.assign([
				_get_controls().get_node("play_tab"), _get_controls().get_node("autoplay_tab")])
		Step.SHOP:
			message_title = "Ship systems // Upgrade Bay"
			message_body = ("You have $500 to practice. Open the Upgrade Bay, select multiple "
				+ "upgrades and confirm the purchase. Close the bay when ready.")
			Shopcontrol.shopmoney = TRAINING_CREDITS
			Signalbus.shop_money_changed.emit()
			_set_training_tabs(true)
			hud.status_hud.training_spotlight_tabs.assign([_get_controls().get_node("shop_tab")])
		Step.SETTINGS:
			message_title = "Ship systems // Settings"
			message_body = "The top-right gear opens audio, visuals, controls and the main menu."
			_set_training_tabs(false)
		Step.COMPLETE:
			message_title = "Flight training // Complete"
			message_body = "You are ready to intercept the next wave."
			next.text = "Begin campaign" if Savecontrol.active_slot > 0 else "Return to menu"
	_render_message()
	_layout_instruction.call_deferred()

## Keep real wave buttons visible but disabled during explanations; expose shop only for practice.
func _set_training_tabs(shop_available: bool) -> void:
	var controls: Node2D = _get_controls()
	controls._set_controls(true, true, shop_available)
	controls._set_button_enabled(controls.get_node("play_tab/play_button"), false)
	controls._set_button_enabled(controls.get_node("autoplay_tab/autoplay_button"), false)

## Queue an objective's completion once; prevent extra signals from skipping steps during the hold.
func _queue_step(value: int) -> void:
	if leaving or pending_step >= 0:
		return
	pending_step = value
	hold_elapsed = 0.0
	fade_elapsed = 0.0
	next.disabled = true

## Count title and body characters without the blinking caret or live kill counter.
func _character_count() -> int:
	return message_title.length() + message_body.length()

## Type both labels at the same slow rate as enemy warnings and update the kill count live.
## Keep the typing clock separate from the completion hold and fade.
func _render_message() -> void:
	var shown: int = floori(typed_characters)
	var cursor: String = "_" if fposmod(cursor_clock, 0.8) < 0.4 else ""
	title.text = message_title.substr(0, shown)
	if shown < message_title.length():
		title.text += cursor
		description.text = ""
		return
	var body_count: int = shown - message_title.length()
	description.text = message_body.substr(0, body_count)
	if step == Step.ENEMIES and body_count >= message_body.length():
		description.text += " %d / 5" % targets_defeated
	description.text += cursor

## Change only the contents' opacity; the square metallic hologram stays in place throughout.
func _set_message_opacity(value: float) -> void:
	title.modulate.a = value
	description.modulate.a = value
	next.modulate.a = value

## Advance typing, the two-second completed-task hold and the text-only fade using elapsed time.
## An early completion still leaves enough time to read the entire instruction.
func _advance_message(delta: float) -> void:
	var remaining_characters: float = _character_count() - typed_characters
	var typing_time: float = minf(delta, remaining_characters / TYPE_RATE)
	typed_characters = minf(_character_count(), typed_characters + typing_time * TYPE_RATE)
	cursor_clock += delta
	_render_message()
	var fully_typed: bool = typed_characters >= _character_count()
	next.disabled = not fully_typed or pending_step >= 0
	if not fully_typed or pending_step < 0:
		return
	var remaining: float = maxf(0.0, delta - typing_time)
	var hold_step: float = minf(remaining, TASK_HOLD_SECONDS - hold_elapsed)
	hold_elapsed += hold_step
	if hold_elapsed < TASK_HOLD_SECONDS:
		return
	fade_elapsed = minf(TEXT_FADE_SECONDS, fade_elapsed + remaining - hold_step)
	_set_message_opacity(1.0 - fade_elapsed / TEXT_FADE_SECONDS)
	if fade_elapsed >= TEXT_FADE_SECONDS:
		if pending_step > Step.COMPLETE:
			_finish_training()
		else:
			_show_step(pending_step)

## Observe actual player actions and animate instructions and spotlight independently of input.
## The Upgrade Bay temporarily owns interaction; its opening/closing does not skip the hold.
func _process(delta: float) -> void:
	super._process(delta)
	if leaving:
		return
	if Shopcontrol.shop_open:
		_update_highlight(delta)
		return
	if pending_step < 0:
		match step:
			Step.AIM:
				if (get_global_mouse_position().distance_to(initial_cursor) > 45.0
						and absf(angle_difference(initial_angle, ship.rotation)) > 0.35):
					_queue_step(Step.MOVE)
			Step.MOVE:
				movement_observed = movement_observed or not Input.get_vector(
					"strafe_left", "strafe_right", "move_forward", "move_backward").is_zero_approx()
				if movement_observed and ship.position.distance_to(initial_position) > 75.0:
					_queue_step(Step.PICKUP)
			Step.ALT:
				if ship.secondary_alt_active:
					_queue_step(Step.DASH)
			Step.DASH:
				if ship.dashing:
					_queue_step(Step.ENEMIES)
	_advance_message(delta)
	_update_highlight(delta)

## Return the current live target in viewport coordinates, including an opened Upgrade Bay.
## Practice objects receive an outline only; HUD and shop highlights also dim the background.
func _highlight_target() -> Rect2:
	match step:
		Step.PICKUP:
			if is_instance_valid(pickup) and not pickup.is_queued_for_deletion():
				return Rect2(pickup.get_global_transform_with_canvas().origin - Vector2.ONE * 32,
					Vector2.ONE * 64)
			if is_instance_valid(portal) and not portal.closing:
				return Rect2(portal.get_global_transform_with_canvas().origin - Vector2.ONE * 64,
					Vector2.ONE * 128)
		Step.HULL:
			var origin: Vector2 = hud.status_hud._bar_position(0)
			var size: Vector2 = HUDStyle.BAR_SIZES[0]
			return hud.status_hud.get_global_transform_with_canvas() * Rect2(
				Vector2(HUDStyle.ICON_ORIGIN_X, origin.y),
				size + Vector2(HUDStyle.BAR_ORIGIN_X - HUDStyle.ICON_ORIGIN_X, 0))
		Step.ENERGY, Step.MONEY, Step.SCORE:
			var label: Label = hud.status_hud.counters[step - Step.ENERGY]
			return label.get_global_transform_with_canvas() * Rect2(
				Vector2(-40, 0), label.size + Vector2(40, 0))
		Step.WAVE:
			return _control_bounds(_get_controls().get_node("play_tab")).merge(
				_control_bounds(_get_controls().get_node("autoplay_tab")))
		Step.SHOP:
			if Shopcontrol.shop_open:
				for child: Node in hud.get_children():
					if child is Shop:
						return _control_bounds(child.layout_frame)
			return _control_bounds(_get_controls().get_node("shop_tab"))
		Step.SETTINGS:
			if hud.settings_menu.launch_button.visible:
				return _control_bounds(hud.settings_menu.launch_button)
	return Rect2()

## Ease the outline and spotlight between actual responsive element bounds without intercepting clicks.
## Four nonoverlapping rectangles surround the cutout, so the target itself remains unshaded.
func _update_highlight(delta: float) -> void:
	var viewport: Rect2 = get_viewport_rect()
	var target_bounds: Rect2 = _highlight_target().intersection(viewport)
	var has_target: bool = target_bounds.has_area()
	var dimmed: bool = has_target and step >= Step.HULL and step < Step.COMPLETE
	var weight: float = 1.0 - exp(-maxf(delta, 0.0) * 18.0)
	outline_opacity = move_toward(outline_opacity, 1.0 if has_target else 0.0,
		delta / SPOTLIGHT_SECONDS)
	spotlight_opacity = move_toward(spotlight_opacity, DIM_ALPHA if dimmed else 0.0,
		DIM_ALPHA * delta / SPOTLIGHT_SECONDS)
	if has_target:
		target_bounds = target_bounds.grow(6.0).intersection(viewport)
		if not spotlight_bounds.has_area() or (outline_opacity <= weight):
			spotlight_bounds = target_bounds
		else:
			spotlight_bounds = Rect2(spotlight_bounds.position.lerp(target_bounds.position, weight),
				spotlight_bounds.size.lerp(target_bounds.size, weight)).intersection(viewport)
	outline.visible = outline_opacity > 0.0 and spotlight_bounds.has_area()
	outline.position = spotlight_bounds.position
	outline.size = spotlight_bounds.size
	outline.modulate.a = outline_opacity
	_layout_shade(viewport, spotlight_bounds.intersection(viewport))

## Cover the screen outside the highlight hole; each strip is independently input-transparent.
func _layout_shade(viewport: Rect2, hole: Rect2) -> void:
	var strips: Array[Rect2] = [
		Rect2(viewport.position, Vector2(viewport.size.x, hole.position.y - viewport.position.y)),
		Rect2(Vector2(viewport.position.x, hole.end.y),
			Vector2(viewport.size.x, viewport.end.y - hole.end.y)),
		Rect2(Vector2(viewport.position.x, hole.position.y),
			Vector2(hole.position.x - viewport.position.x, hole.size.y)),
		Rect2(Vector2(hole.end.x, hole.position.y),
			Vector2(viewport.end.x - hole.end.x, hole.size.y))
	]
	for index: int in strips.size():
		var region: ColorRect = dim_regions[index]
		region.position = strips[index].position
		region.size = strips[index].size.max(Vector2.ZERO)
		region.color.a = spotlight_opacity
		region.visible = spotlight_opacity > 0.0 and hole.has_area()

## Convert a control's local rectangle into the training overlay's viewport coordinates.
func _control_bounds(control: Control) -> Rect2:
	return control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)

## Spawn the authentic energy portal ahead of the nose within the visible playfield.
## When facing a nearby edge, use the closest safe inward location instead.
func _spawn_training_portal() -> void:
	var view: Vector2 = get_viewport_rect().size
	var margin: float = minf(85.0, minf(view.x, view.y) * 0.2)
	var inset: Rect2 = Rect2(Vector2.ONE * margin, view - Vector2.ONE * margin * 2.0)
	var forward: Vector2 = Vector2.UP.rotated(ship.global_rotation)
	var location: Vector2 = (ship.position + forward * 200.0).clamp(inset.position, inset.end)
	if location.distance_to(ship.position) < 100.0:
		var inward: Vector2 = ship.position.direction_to(inset.get_center())
		location = (ship.position + inward * 200.0).clamp(inset.position, inset.end)
	portal = portal_scene.instantiate()
	portal.name = "TrainingEnergyPortal"
	portal.position = location
	add_child(portal)

## Track the actual portal-emitted pickup; let it drift but keep it available for the lesson.
## The main scene has already attached the energy body through the ordinary spawn signal.
func _training_pickup_spawned(energy: RigidBody2D) -> void:
	if step != Step.PICKUP or pending_step >= 0 or not is_instance_valid(portal):
		return
	pickup = energy
	pickup.linear_damp = 3.0
	pickup.get_node("KillTimer").stop()

## The actual pickup signal completes the energy exercise, never a simulated click.
func _pickup_collected() -> void:
	if step == Step.PICKUP and is_instance_valid(pickup) and pickup.dead:
		_queue_step(Step.FIRE)

## The real successfully fired projectile completes the primary attack exercise.
func _shot_fired() -> void:
	if step == Step.FIRE:
		_queue_step(Step.ALT)

## Spawn one live basic enemy at a safe distance; refresh practice energy if necessary.
func _spawn_target() -> void:
	var view: Vector2 = get_viewport_rect().size
	var offset: Vector2 = Vector2(300, 0) if ship.position.x < view.x * 0.5 else Vector2(-300, 0)
	var location: Vector2 = (ship.position + offset).clamp(Vector2(45, 45), view - Vector2(45, 45))
	target = spawn_enemy(Wavecontrol.ENEMY1, -1, targets_defeated, location)
	if ship.energy < 30:
		ship.energy = 150
	hud.update_energy(ship.energy)

## Count only the current tutorial enemy's death; each subsequent enemy spawns once after removal.
func _target_defeated(generation: int, spawn_id: int) -> void:
	if step != Step.ENEMIES or generation != -1 or spawn_id != targets_defeated:
		return
	targets_defeated += 1
	if targets_defeated >= 5:
		_queue_step(Step.HULL)
	else:
		_spawn_target.call_deferred()

## Let the actual Upgrade Bay own the screen during purchases and restore the instruction on close.
## All surrounding gameplay is dimmed, but no overlay can prevent selecting multiple upgrades.
func _shop_changed(open: bool) -> void:
	if step != Step.SHOP:
		return
	panel.visible = not open
	if open:
		shop_practiced = true
	elif shop_practiced:
		_set_training_tabs(false)
		_queue_step(Step.SETTINGS)

## Complete a read informational step or finish training only after its text is fully visible.
func _advance_explanation() -> void:
	if pending_step >= 0 or typed_characters < _character_count():
		return
	if step >= Step.HULL and step != Step.SHOP:
		_queue_step(step + 1)

## Restart an exhausted practice encounter without creating a game-over or modifying saves.
func _death() -> void:
	if leaving:
		return
	leaving = true
	get_tree().reload_current_scene.call_deferred()

## Mark training complete and enter the selected campaign, or return from replay to home.
## Reset practice credits and all purchased upgrades before loading the requested destination.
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
