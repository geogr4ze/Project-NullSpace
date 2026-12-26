extends Node

const Tutorial = preload("res://scripts/tutorial/tutorial.gd")
const Progress = preload("res://scripts/tutorial/tutorial_progress.gd")

var failures: int = 0

## Exercise an isolated practice run using actual combat signals and the Upgrade Bay.
func _ready() -> void:
	call_deferred("_run")

## Report individual failures without skipping subsequent checks.
func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)

## Finish typing, allow the completed task to linger, then finish its fade.
func _finish_message(scene: Tutorial) -> void:
	scene._advance_message(30.0)

## Confirm completion gates, live training events, presentation and the campaign boundary.
func _run() -> void:
	Savecontrol.active_slot = 1
	var scene: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(scene)
	scene.set_process(false)
	scene.ship.set_physics_process(false)
	_check(is_equal_approx(scene.ship.rotation, PI * 0.5), "ship spawns facing right")
	scene.ship.handle_rotation(0.016)
	_check(is_equal_approx(scene.ship.rotation, PI * 0.5), "idle spawn retains heading")
	await get_tree().process_frame
	_check(Wavecontrol.sandbox_mode and not Savecontrol.enabled(), "isolated practice")
	scene._advance_message(0.15)
	_check(scene.title.text.length() < scene.message_title.length()
		and scene.description.text.is_empty(), "slow typewriter")
	scene.initial_cursor = scene.get_global_mouse_position() + Vector2(100, 0)
	scene.ship.rotation += 1.0
	scene._process(0.0)
	_check(scene.step == Tutorial.Step.AIM and scene.pending_step == Tutorial.Step.MOVE,
		"aim completion queues rather than skips")
	var typing_time: float = (scene._character_count() - scene.typed_characters) / scene.TYPE_RATE
	scene._advance_message(typing_time + 1.9)
	_check(scene.step == Tutorial.Step.AIM and scene.title.modulate.a == 1.0,
		"completed instruction stays fully visible for two seconds")
	scene._advance_message(0.1 + scene.TEXT_FADE_SECONDS * 0.5)
	_check(is_equal_approx(scene.title.modulate.a, 0.5) and scene.panel.modulate.a == 1.0,
		"text fades while the hologram frame stays opaque")
	scene._advance_message(scene.TEXT_FADE_SECONDS * 0.5 + 0.01)
	_check(scene.step == Tutorial.Step.MOVE and scene.typed_characters == 0,
		"next instruction begins typing after the fade")
	Input.action_press("strafe_right")
	scene.ship.handle_rotation(0.016)
	_check(not scene.ship.spawn_aim_pending, "movement restores cursor tracking")
	scene.ship.position += Vector2(80, 0)
	scene._process(0.0)
	Input.action_release("strafe_right")
	_check(scene.pending_step == Tutorial.Step.PICKUP, "WASD movement observed")
	scene.ship.position = scene.get_viewport_rect().size * 0.5
	scene.ship.rotation = PI * 0.5
	_finish_message(scene)
	_check(scene.step == Tutorial.Step.PICKUP and is_instance_valid(scene.portal)
		and not is_instance_valid(scene.pickup), "real portal precedes pickup")
	_check(scene.portal.position.x > scene.ship.position.x
		and is_equal_approx(scene.portal.position.y, scene.ship.position.y),
		"portal appears ahead of the ship")
	scene.portal._on_energy_timer_timeout()
	_check(is_instance_valid(scene.pickup) and scene.pickup.get_node("KillTimer").is_stopped(),
		"portal emits an authentic persistent energy pickup")
	scene.pickup._on_pickup_area_body_entered(scene.ship)
	_check(scene.pending_step == Tutorial.Step.FIRE, "actual pickup completes objective")
	_finish_message(scene)
	scene.ship.shot_timer.advance(10.0)
	_check(scene.ship.fire() and scene.pending_step == Tutorial.Step.ALT,
		"real primary fire completes objective")
	_finish_message(scene)
	scene.ship.secondary_alt_active = true
	scene._process(0.0)
	_check(scene.pending_step == Tutorial.Step.DASH, "alternate selection completes objective")
	_finish_message(scene)
	scene.ship.dashing = true
	scene._process(0.0)
	_check(scene.pending_step == Tutorial.Step.ENEMIES, "dash completes objective")
	scene.ship.dashing = false
	scene.ship.secondary_alt_active = false
	_finish_message(scene)
	for count: int in 5:
		scene.target._take_damage(100)
		await get_tree().process_frame
		_check(scene.targets_defeated == count + 1, "counts actual enemy kills")
	_check(scene.step == Tutorial.Step.ENEMIES and scene.pending_step == Tutorial.Step.HULL,
		"fifth enemy queues HUD explanation")
	_finish_message(scene)
	scene._update_highlight(1.0)
	_check(scene.hud.status_hud.training_spotlight_row == 0
		and is_equal_approx(scene.spotlight_opacity, scene.DIM_ALPHA), "hull spotlight")
	var hole: Rect2 = scene.spotlight_bounds
	var shaded_area: float = 0.0
	for region: ColorRect in scene.dim_regions:
		_check(not region.get_rect().intersection(hole).has_area()
			and region.mouse_filter == Control.MOUSE_FILTER_IGNORE,
			"shading excludes highlight and does not block input")
		shaded_area += region.size.x * region.size.y
	_check(is_equal_approx(shaded_area, scene.get_viewport_rect().get_area() - hole.get_area()),
		"spotlight covers all surrounding space")
	var transform: Transform2D = scene.get_viewport().get_final_transform()
	var center: Vector2 = scene.panel.position + scene.panel.size * scene.panel.scale * 0.5
	_check(absf((transform * center).x
		- (transform * scene.get_viewport_rect().get_center()).x) <= 0.51,
		"panel is centered to the nearest display pixel")
	var window: Window = get_window()
	var original_size: Vector2i = window.size
	var original_mode: Window.ContentScaleMode = window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(640, 360)
	await get_tree().process_frame
	scene._layout_instruction()
	scene._update_highlight(1.0)
	_check(scene.get_viewport_rect().grow(1.0).encloses(Rect2(
		scene.panel.position, scene.panel.size * scene.panel.scale)),
		"compact viewport contains the entire hologram")
	_check(scene.get_viewport_rect().encloses(scene.spotlight_bounds),
		"compact viewport contains the spotlight")
	window.size = original_size
	window.content_scale_mode = original_mode
	await get_tree().process_frame
	scene._advance_explanation()
	_check(scene.pending_step < 0, "Continue cannot skip unread instructions")
	for stage: int in range(Tutorial.Step.HULL, Tutorial.Step.SHOP):
		_check(scene.step == stage, "HUD explanations progress in order")
		_finish_message(scene)
		scene._advance_explanation()
		_finish_message(scene)
	_check(scene.step == Tutorial.Step.SHOP and Shopcontrol.shopmoney == 500,
		"shop lesson grants exactly 500 practice credits")
	scene._get_controls().shop_control()
	var shop: Node = null
	for child: Node in scene.hud.get_children():
		if child is Tutorial.Shop:
			shop = child
	_check(is_instance_valid(shop) and not scene.panel.visible, "actual bay owns interaction")
	if is_instance_valid(shop):
		scene._update_highlight(1.0)
		_check(scene.spotlight_bounds.encloses(scene._highlight_target()),
			"shop spotlight covers all upgrade controls")
		shop._purchase("hull")
		shop._purchase("move_speed")
		shop._confirm_purchase()
		_check(Shopcontrol.upgrade_level("hull") == 1
			and Shopcontrol.upgrade_level("move_speed") == 1
			and Shopcontrol.shopmoney == 370, "multi-upgrade purchase uses practice credits")
		shop._on_button_pressed()
		await shop.transition.finished
		await get_tree().process_frame
		_check(scene.panel.visible and scene.pending_step == Tutorial.Step.SETTINGS,
			"closing shop resumes the message")
		_finish_message(scene)
		_check(scene.hud.settings_menu.training_reveal, "settings gear revealed for spotlight")
	_check(Savecontrol.record.is_empty(), "practice does not modify campaign records")
	_check(Progress.finish() and Progress.completed(), "tutorial completion persists")
	scene.free()
	Savecontrol.clear_session()
	Wavecontrol.reset_run()
	Shopcontrol.reset_run()
	get_tree().quit(0 if failures == 0 else 1)
