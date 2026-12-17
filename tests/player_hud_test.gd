extends Node

const StatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
const Player = preload("res://scripts/player.gd")
var failures: int = 0

## Defer the HUD test until normal autoload initialization.
func _ready() -> void:
	call_deferred("_run")

## Exercise the real main scene, icon-only counters, animation reversals and proximity fade.
func _run() -> void:
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	Wavecontrol.reset_run()
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Player = main.get_node("Player")
	player.set_physics_process(false)
	await get_tree().process_frame
	var ui = main.get_node("UI")
	var status: StatusHUD = ui.status_hud
	status.set_process(false)
	var base: float = ui.get_node("EnergyCount").position.y
	_check(not player.health_bar.is_visible_in_tree() and not player.shield_bar.is_visible_in_tree(),
		"Old ship-local health and shield bars are hidden")
	ui.update_energy(42)
	ui.update_money(125)
	ui.update_score(800)
	_check(ui.get_node("EnergyCount").text == "42" and ui.get_node("MoneyCount").text == "$125"
		and ui.get_node("ScoreCount").text == "800", "Counters keep values without word labels")
	Modecontrol.set_mode(Modecontrol.MODE2)
	status._process(0.09)
	var intermediate: float = ui.get_node("EnergyCount").position.y
	_check(intermediate > base and intermediate < base + status.COUNTER_SHIFT,
		"Counters slide down before heat fully expands")
	status._process(0.21)
	_check(is_equal_approx(status.transition, 1.0) and is_equal_approx(
		ui.get_node("EnergyCount").position.y, base + status.COUNTER_SHIFT),
		"Heat expansion completes with counters displaced")
	_check(not player.overheat_bar.is_visible_in_tree(), "Old world-space heat strip stays hidden")
	Modecontrol.set_mode(Modecontrol.MODE1)
	status._process(0.12)
	_check(status.transition > 0.0 and status.transition < 1.0, "Exit retracts smoothly")
	var reverse_start: float = status.transition
	Modecontrol.set_mode(Modecontrol.MODE2)
	status._process(0.03)
	_check(status.transition > reverse_start and status.transition < 1.0,
		"Rapid mode switches reverse smoothly")
	Modecontrol.set_mode(Modecontrol.DEFAULT)
	status._process(0.3)
	_check(is_zero_approx(status.transition)
		and is_equal_approx(ui.get_node("EnergyCount").position.y, base),
		"Leaving laser restores the compact layout")
	player.global_position = Vector2(30, 15)
	status._process(1.0)
	_check(status.row_opacity[0] < 0.5 and status.row_opacity[0] >= status.MIN_OPACITY,
		"Nearby HUD fades but remains readable")
	player.global_position = Vector2(800, 450)
	status._process(1.0)
	_check(status.row_opacity[0] > 0.99, "Opacity returns when the ship moves away")
	ui.update_wave(17)
	_check(ui.wave_label.text == "Wave: 17", "Wave message remains intact")
	ui.update_energy_low(2)
	_check(ui.get_node("EnergyCount").text.contains("Not enough energy"),
		"Insufficient energy warning is preserved")
	main.free()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	get_tree().quit(1 if failures else 0)

## Record a failing test condition and print its description.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
