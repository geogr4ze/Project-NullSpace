extends Node

var failures: int = 0
var victory_count: int = 0
var completion_count: int = 0

## Defer run lifecycle tests until the scene tree is ready.
func _ready() -> void:
	call_deferred("_run")

## Reset shared state and exercise wave progression, completion and game-over lifecycle behavior.
func _run() -> void:
	Wavecontrol.reset_run()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Signalbus.game_over.connect(_on_game_over)
	Signalbus.wave_complete.connect(_on_wave_complete)
	_check(Wavecontrol.wave == 1 and Wavecontrol.total_enemy_count == 10, "first wave loads")
	_check(Wavecontrol.max_wave == 50 and Wavecontrol.enemy_per_round.size() == 1, "50 waves with sparse named rosters")
	Wavecontrol.wave = Wavecontrol.max_wave - 1
	Wavecontrol.new_enemy_totals()
	Wavecontrol.wave_active = true
	Wavecontrol.spawned_enemy_count = Wavecontrol.total_enemy_count
	Wavecontrol.enemy_kc = Wavecontrol.total_enemy_count - 1
	Wavecontrol.outstanding_spawns[Wavecontrol.total_enemy_count] = true
	Wavecontrol.kill_count(Wavecontrol.spawn_generation, Wavecontrol.total_enemy_count)
	_check(completion_count == 1 and Wavecontrol.wave == Wavecontrol.max_wave, "next wave prepared before completion")
	Wavecontrol.wave_active = true
	Wavecontrol.spawned_enemy_count = Wavecontrol.total_enemy_count
	Wavecontrol.enemy_kc = Wavecontrol.total_enemy_count - 1
	Wavecontrol.outstanding_spawns[Wavecontrol.total_enemy_count] = true
	var generation: int = Wavecontrol.spawn_generation
	var spawn_id: int = Wavecontrol.total_enemy_count
	Wavecontrol.kill_count(generation, spawn_id)
	Wavecontrol.kill_count(generation, spawn_id)
	_check(
		victory_count == 1
		and completion_count == 1
		and Wavecontrol.finished
		and Wavecontrol.wave == Wavecontrol.max_wave,
		"victory emitted once without extra wave"
	)
	_check(not Wavecontrol.can_start_wave(), "cannot start wave 51")
	Wavecontrol.reset_run()
	_check(Wavecontrol.can_start_wave() and Wavecontrol.wave == 1, "restart clears wave state")
	Shopcontrol.shopmoney = 100
	_check(not Shopcontrol.buy("energy"), "cannot buy outside shop")
	Shopcontrol.shop_open = true
	_check(
		Shopcontrol.buy("energy")
		and Shopcontrol.shopmoney == 75.0
		and Shopcontrol.energy_multi == 1.25,
		"upgrade costs credits and changes stat"
	)
	Shopcontrol.reset_run()
	_check(
		not Shopcontrol.shop_open
		and Shopcontrol.shopmoney == 0.0
		and Shopcontrol.energy_multi == 1.0,
		"shop state reset"
	)
	_check(
		not Shopcontrol.bought_primary2
		and not Shopcontrol.bought_primary3
		and not Shopcontrol.bought_shield
		and not Shopcontrol.bought_blades,
		"stock loadout restored"
	)
	Shopcontrol.bought_primary3 = true
	Modecontrol.set_mode(Modecontrol.PRIMARY3)
	Modecontrol.reset_run()
	_check(Modecontrol.mode == Modecontrol.PRIMARY1, "weapon resets")
	get_tree().quit(1 if failures > 0 else 0)

## Count victory signals only when won is true.
func _on_game_over(won: bool) -> void:
	if won:
		victory_count += 1

## Increment the observed wave-completion signal count.
func _on_wave_complete(_wave: int) -> void:
	completion_count += 1

## Record and print a failed lifecycle assertion.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
