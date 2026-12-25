extends Node

## Verify positive delta accumulation and sticky wave completion using the live HUD scene.
func _ready() -> void:
	call_deferred("_run")

## Check base counter formatting, excluding spends and initial values, then start the next wave.
func _run() -> void:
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
	controls._on_wave_started(2)
	passed = passed and not controls.finished_wave_label.visible
	game.free()
	if not passed:
		printerr("FAIL: HUD gains or wave completion feedback")
	get_tree().quit(0 if passed else 1)
