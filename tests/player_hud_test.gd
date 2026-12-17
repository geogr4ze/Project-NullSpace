extends Node

const StatusHUD = preload("res://scripts/visuals/player_status_hud.gd")
const Player = preload("res://scripts/player.gd")
var failures: int = 0

## Defer the HUD test until normal autoload initialization.
func _ready() -> void:
	call_deferred("_run")

## Exercise the real main scene, enlarged HUD, icon-only counters, animation reversals,
## residual heat, vital feedback and proximity fade.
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
	_check(status.BAR_SIZES[0].x >= 240 and status.BAR_SIZES[0].y >= 26
		and status.BAR_SIZES[1].x >= 200 and status.BAR_SIZES[2].x >= 175
		and status.ICON_PIXEL_SIZE == 3.0 and status.COUNTER_FONT_SIZE >= 22,
		"All compact HUD rows, icons and values are visibly enlarged")
	_check(status.BAR_SIZES[0].x > status.BAR_SIZES[1].x
		and status.BAR_SIZES[1].x > status.BAR_SIZES[2].x,
		"Health remains the longest bar and secondary rows retain compact sizing")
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
	_test_retained_heat(player, status, base, ui.get_node("EnergyCount"))
	_test_vitals(player, status)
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

## Verify positive heat retains the expanded HUD in either other mode until cooling reaches zero.
func _test_retained_heat(player: Player, status: StatusHUD, base: float, energy: Label) -> void:
	Modecontrol.set_mode(Modecontrol.MODE2)
	player.laser_heat = 1.0
	status._process(0.3)
	Modecontrol.set_mode(Modecontrol.DEFAULT)
	player._update_laser_heat(0.2)
	status._process(0.5)
	_check(player.laser_heat > 0.0 and is_equal_approx(status.transition, 1.0)
		and is_equal_approx(energy.position.y, base + status.COUNTER_SHIFT),
		"Residual heat keeps the bar and counters expanded outside Mode 3")
	Modecontrol.set_mode(Modecontrol.MODE1)
	player._update_laser_heat(0.2)
	status._process(0.5)
	_check(is_equal_approx(status.transition, 1.0), "Mode 2 also retains positive heat")
	player._update_laser_heat(10.0)
	status._process(0.1)
	_check(is_zero_approx(player.laser_heat) and status.transition > 0.0
		and status.transition < 1.0, "Cooling to zero triggers the normal exit animation")
	status._process(0.3)
	_check(is_zero_approx(status.transition) and is_equal_approx(energy.position.y, base),
		"Fully cooled heat retracts and restores the original counter positions")
	Modecontrol.set_mode(Modecontrol.MODE2)
	status._process(0.3)
	_check(is_equal_approx(status.transition, 1.0), "Mode 3 shows heat even at zero")
	Modecontrol.set_mode(Modecontrol.DEFAULT)
	status._process(0.3)

## Verify real damage/regeneration callbacks update numbers immediately but animate fill only.
## This fixture keeps the player alive and uses the real health and shield caps.
func _test_vitals(player: Player, status: StatusHUD) -> void:
	player.shield_conf = true
	player.shield_act = true
	player.shield = player.max_shield
	status._process(0.4)
	_check(status._shield_icon_index() == 1, "Available shield uses the normal icon")
	player.damage_taken(Player.RAILGUN)
	status._process(0.0)
	_check(player.shield == 0 and is_zero_approx(status.shield_display.fill_fraction)
		and is_equal_approx(status.shield_display.trail_fraction, 1.0)
		and status.shield_display.flash_strength() > 0.0,
		"Shield depletion cuts the solid fill immediately and starts damage feedback")
	_check(status._shield_icon_index() == status.BROKEN_SHIELD_ICON,
		"Depleted shield uses the cracked icon")
	status._process(0.25)
	_check(is_equal_approx(status.shield_display.trail_fraction, 1.0)
		and is_zero_approx(status.shield_display.flash_strength()),
		"Shield trail lingers after its shorter flash has ended")
	status._process(0.2)
	_check(status.shield_display.trail_fraction > 0.0
		and status.shield_display.trail_fraction < 1.0,
		"Shield trail shrinks smoothly after its hold")
	status._process(0.2)
	_check(is_zero_approx(status.shield_display.trail_fraction),
		"Shield damage trail reaches the depleted value")
	player._on_shield_regen_timeout()
	status._process(0.0)
	var shield_target: float = float(player.shield) / player.max_shield
	_check(player.shield == 5 and status.shield_display.points == player.shield
		and is_zero_approx(status.shield_display.fill_fraction)
		and status._shield_icon_index() == 1,
		"Shield number and icon react immediately while recovery fill waits to animate")
	status._process(0.2)
	_check(status.shield_display.fill_fraction > 0.0
		and status.shield_display.fill_fraction < shield_target,
		"Halfway through recovery shield fill is between previous and current HP")
	status._process(0.2)
	_check(is_equal_approx(status.shield_display.fill_fraction, shield_target),
		"Shield fill reaches its target after 0.4 seconds")

	player.shield_act = false
	player.health = player.max_health
	status._process(0.4)
	player.damage_taken(Player.RAILGUN)
	status._process(0.0)
	var health_target: float = float(player.health) / player.max_health
	_check(player.health > 0 and is_equal_approx(status.health_display.fill_fraction, health_target)
		and is_equal_approx(status.health_display.trail_fraction, 1.0)
		and status.health_display.flash_strength() > 0.0,
		"Hull damage immediately updates solid fill, trail and icon flash")
	status._process(0.65)
	_check(is_equal_approx(status.health_display.trail_fraction, health_target),
		"Hull damage trail clears after the hold and drain")
	player.hit_timer = 0.0
	player._on_healing_timer_timeout()
	status._process(0.1)
	var first_recovery: float = status.health_display.fill_fraction
	_check(status.health_display.points == player.health and first_recovery > health_target
		and first_recovery < float(player.health) / player.max_health,
		"Hull HP updates immediately while the solid bar grows")
	player._on_healing_timer_timeout()
	status._process(0.0)
	_check(is_equal_approx(status.health_display.fill_fraction, first_recovery),
		"Consecutive regeneration starts from the current fill without jumping")
	status._process(0.4)
	_check(is_equal_approx(status.health_display.fill_fraction,
		float(player.health) / player.max_health), "Hull recovery reaches the newest target")
	player._on_healing_timer_timeout()
	status._process(0.1)
	player.shield_act = false
	player.damage_taken(Player.BASIC)
	status._process(0.0)
	_check(is_equal_approx(status.health_display.fill_fraction,
		float(player.health) / player.max_health)
		and status.health_display.trail_fraction > status.health_display.fill_fraction,
		"Damage during recovery immediately reflects the latest real health")
	# A changed capacity is not damage and cannot create a phantom loss trail.
	player.max_health += 10
	player.health += 10
	status._process(0.0)
	_check(is_equal_approx(status.health_display.trail_fraction,
		status.health_display.fill_fraction) and is_zero_approx(status.health_display.flash_strength()),
		"Capacity upgrades reset the visual fraction without a false damage flash")

## Record a failing test condition and print its description.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
