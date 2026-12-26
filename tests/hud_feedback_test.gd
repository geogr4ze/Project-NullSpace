extends Node

## Verify positive delta accumulation and sticky wave completion using the live HUD scene.
func _ready() -> void:
	call_deferred("_run")

## Check base counter formatting, excluding spends and initial values, then start the next wave.
func _run() -> void:
	# Use a real display-sized viewport; the 64px headless window rounds a 10px hover away.
	var window: Window = get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(1920, 1080)
	await get_tree().process_frame
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	var hud: CanvasLayer = game.get_node("game_hud")
	var controls: Node2D = hud.get_node("combat_controls")
	await get_tree().process_frame
	await get_tree().process_frame
	hud.update_energy(150)
	hud.update_energy(190)
	hud.update_energy(200)
	var passed: bool = hud.gain_labels[0].text == "+50"
	hud.update_money(10.0)
	hud.update_money(7.0)
	passed = passed and hud.gain_labels[1].text == "+10"
	hud.update_score(25)
	passed = passed and hud.gain_labels[2].text == "+25"
	passed = passed and hud.get_node("energy_count").text == "200"
	controls.on_wave_complete(1)
	passed = passed and controls.finished_wave_label.visible
	passed = passed and controls.finished_wave_label.visible_ratio == 0.0
	passed = passed and controls.finished_wave_label.text == "Wave 1 complete"
	controls.finished_wave_tween.custom_step(0.2)
	passed = passed and controls.finished_wave_label.visible_ratio > 0.0
	passed = passed and controls.finished_wave_label.visible_ratio < 1.0
	controls.finished_wave_tween.custom_step(1.0)
	passed = passed and controls.finished_wave_label.visible_ratio == 1.0
	controls._on_wave_started(2)
	passed = passed and controls.finished_wave_label.visible
	var play: Control = controls.get_node("play_tab")
	var auto: Control = controls.get_node("autoplay_tab")
	controls.tab_tweens[play].custom_step(0.25)
	controls.tab_tweens[auto].custom_step(0.25)
	passed = passed and is_equal_approx(play.position.y, auto.position.y)
	controls.finished_wave_tween.custom_step(0.25)
	passed = passed and controls.finished_wave_label.modulate.a > 0.0
	passed = passed and controls.finished_wave_label.modulate.a < 1.0
	controls.finished_wave_tween.custom_step(0.3)
	passed = passed and not controls.finished_wave_label.visible
	controls.tab_tweens[play].custom_step(0.3)
	controls.tab_tweens[auto].custom_step(0.3)
	controls.on_wave_complete(2)
	controls.tab_tweens[play].custom_step(0.2)
	controls.tab_tweens[auto].custom_step(0.2)
	controls._set_hovered(play, true)
	passed = passed and controls.tab_sliding.has(play)
	passed = passed and is_equal_approx(play.position.y, auto.position.y)
	controls.tab_tweens[play].custom_step(0.4)
	controls.tab_tweens[auto].custom_step(0.4)
	controls.tab_tweens[play].custom_step(0.2)
	passed = passed and play.position.y < auto.position.y
	var player: Node = game.get_node("Player")
	player.set_physics_process(false)
	# Press the actual wave buttons, whose callbacks immediately disable/retract controls.
	var play_button: Button = play.get_node("play_button")
	_send_left_click(play_button.get_global_transform_with_canvas() * (play_button.size / 2.0), true)
	passed = passed and Wavecontrol.wave_active and not player.fire_requested and not player.fire_held
	_send_left_click(Vector2(400, 400), false)
	Wavecontrol.reset_run()
	controls._set_controls(true, true, true)
	controls.tab_tweens[auto].custom_step(0.6)
	var auto_button: Button = auto.get_node("autoplay_button")
	_send_left_click(auto_button.get_global_transform_with_canvas() * (auto_button.size / 2.0), true)
	passed = passed and Wavecontrol.wave_active and controls.auto_start
	passed = passed and not player.fire_requested and not player.fire_held
	_send_left_click(Vector2(400, 400), false)
	_send_left_click(Vector2(400, 400), true)
	passed = passed and player.fire_held and player.fire_requested
	_send_left_click(Vector2(400, 400), false)
	Wavecontrol.stop_run()
	game.free()
	if not passed:
		printerr("FAIL: HUD gains or wave completion feedback")
	get_tree().quit(0 if passed else 1)


## Dispatch a left-button event at viewport coordinates through the real GUI input pipeline.
func _send_left_click(point: Vector2, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = point
	event.global_position = point
	get_viewport().push_input(event, true)
