extends Node

var failures: int = 0
var observed: Dictionary = {}
var campaign_main: Node2D
var observed_wave: int = 0
var completed_waves: int = 0
var victories: int = 0
var actual_spawn_count: int = 0
var actual_roster: Dictionary = {}

## Defer campaign tests until the scene tree is ready.
func _ready() -> void:
	call_deferred("_run")

## Validate all 50 wave rosters, difficulty progression and runtime spawning.
## Check the exact approved opening and staged enemy introductions.
func _run() -> void:
	Wavecontrol.reset_run()
	_check(Wavecontrol.campaign.size() == 50, "All 50 validated waves loaded")
	var previous_threat: int = 0
	var introductions: Dictionary = {}
	var harvester_total: int = 0
	var harvester_counts: Array[int] = [
		1, 0, 1, 0, 1, 1, 2, 1, 2, 2, 2, 1, 2, 3, 2, 2, 3, 2, 3, 2, 3
	]
	var early_rosters: Array[Dictionary] = [
		{Wavecontrol.ENEMY1: 10},
		{Wavecontrol.ENEMY1: 15},
		{Wavecontrol.ENEMY1: 20},
		{Wavecontrol.ENEMY1: 21, Wavecontrol.ENEMY2: 1},
		{Wavecontrol.ENEMY1: 20, Wavecontrol.ENEMY2: 3},
		{Wavecontrol.ENEMY1: 20, Wavecontrol.ENEMY2: 5},
		{Wavecontrol.ENEMY1: 21, Wavecontrol.ENEMY2: 7},
		{Wavecontrol.ENEMY1: 22, Wavecontrol.ENEMY2: 9},
		{Wavecontrol.ENEMY1: 24, Wavecontrol.ENEMY2: 11},
		{Wavecontrol.ENEMY1: 23, Wavecontrol.ENEMY2: 13, Wavecontrol.ENEMY3: 1},
	]
	for number: int in range(1, 51):
		Wavecontrol.wave = number
		Wavecontrol.new_enemy_totals()
		var total: int = 0
		var threat: int = 0
		for type: int in Wavecontrol.enemy_per_round:
			var count: int = Wavecontrol.enemy_per_round[type]
			total += count
			threat += count * int(Wavecontrol.enemies[type]["threat"])
			if not introductions.has(type):
				introductions[type] = number
				if type != Wavecontrol.ENEMY1:
					_check(count == 1, "New enemy type %d debuts with one ship" % type)
		var harvesters: int = int(Wavecontrol.enemy_per_round.get(Wavecontrol.ENEMY7, 0))
		var expected_harvesters: int = 0 if number < 30 else harvester_counts[number - 30]
		_check(harvesters == expected_harvesters, "Wave %d exact Harvester roster" % number)
		harvester_total += harvesters
		_check(total > 0 and total == Wavecontrol.total_enemy_count, "Wave %d total" % number)
		_check(threat > previous_threat and threat == Wavecontrol.wave_threat, "Wave %d increasing threat" % number)
		var target_threat: int
		if number <= 3:
			target_threat = 5 + 5 * number
		elif number <= 10:
			target_threat = roundi(20.0 * pow(1.15, number - 3))
		else:
			target_threat = roundi(53.0 * pow(1.06, number - 10))
		_check(threat == target_threat, "Wave %d follows budget curve" % number)
		if number <= early_rosters.size():
			_check(Wavecontrol.enemy_per_round == early_rosters[number - 1],
				"Wave %d matches the approved opening roster" % number)
		_check(Wavecontrol.max_alive > 0 and Wavecontrol.max_alive <= mini(total, 40),
			"Wave %d valid simultaneous-enemy cap" % number)
		if number <= 3:
			_check(Wavecontrol.max_alive == total, "Opening wave allows all Basic ships")
		_check(absf(Wavecontrol.spawnrate - lerpf(0.7, 0.1, float(number - 1) / 49.0)) < 0.0001,
			"Wave %d progressively accelerating reinforcement interval" % number)
		previous_threat = threat
		var roster: Dictionary = Wavecontrol.enemy_per_round.duplicate()
		var drawn: Dictionary = {}
		for k: int in total:
			var selected: int = Wavecontrol.get_next_wave_enemy()
			_check(roster.has(selected), "Draw only from configured roster")
			if not roster.has(selected):
				break
			drawn[selected] = int(drawn.get(selected, 0)) + 1
			Wavecontrol.enemy_per_round[selected] -= 1
		_check(drawn == roster and Wavecontrol.get_next_wave_enemy() == -1, "Exact roster exhausted")
	_check(
		introductions.get(Wavecontrol.ENEMY1) == 1
		and introductions.get(Wavecontrol.ENEMY2) == 4
		and introductions.get(Wavecontrol.ENEMY3) == 10
		and introductions.get(Wavecontrol.ENEMY4) == 15
		and introductions.get(Wavecontrol.ENEMY5) == 20
		and introductions.get(Wavecontrol.ENEMY6) == 25
		and introductions.get(Wavecontrol.ENEMY7) == 30,
		"Enemy introductions are staged"
	)
	_check(harvester_total == 36, "Campaign contains 36 Harvesters across its late waves")
	_check(previous_threat == 545, "Final wave budget")
	_check(Wavecontrol.max_alive == 40, "Final wave simultaneous-enemy cap")
	# Exercise the actual asynchronous scheduler with a small test cap.
	Wavecontrol.reset_run()
	Wavecontrol.max_alive = 2
	Wavecontrol.spawnrate = 0.01
	Signalbus.new_enemy.connect(_on_spawn)
	Wavecontrol.spawn_enemy()
	await _wait_for_spawns(2)
	await get_tree().create_timer(0.08).timeout
	_check(Wavecontrol.spawned_enemy_count == 2, "Spawner waits at simultaneous cap")
	var generation: int = Wavecontrol.spawn_generation
	Wavecontrol.kill_count(generation - 1, 1)
	Wavecontrol.kill_count(generation, 999)
	_check(Wavecontrol.enemy_kc == 0, "Stale and unknown kills do not release a spawn slot")
	Wavecontrol.kill_count(generation, 1)
	Wavecontrol.kill_count(generation, 1)
	_check(Wavecontrol.enemy_kc == 1, "Duplicate kill is counted only once")
	await _wait_for_spawns(3)
	await get_tree().create_timer(0.08).timeout
	_check(Wavecontrol.spawned_enemy_count == 3, "A kill releases one spawn slot")
	Wavecontrol.stop_run()
	var stopped_count: int = Wavecontrol.spawned_enemy_count
	await get_tree().create_timer(0.08).timeout
	_check(Wavecontrol.spawned_enemy_count == stopped_count, "Stopping cancels queued reinforcement")
	Wavecontrol.reset_run()
	_check(
		Wavecontrol.spawned_enemy_count == 0
		and Wavecontrol.total_enemy_count == 10
		and Wavecontrol.max_alive == 10,
		"Restart restores campaign settings"
	)
	Signalbus.new_enemy.disconnect(_on_spawn)
	await _test_full_campaign()
	get_tree().quit(1 if failures > 0 else 0)

## Wait for a minimum spawn count with a real-time bound, avoiding startup-frame timing races.
func _wait_for_spawns(expected: int) -> void:
	var deadline: int = Time.get_ticks_msec() + 3000
	while Wavecontrol.spawned_enemy_count < expected and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame

## Play all 50 waves through the real scheduler, scene spawning, HUD and enemy death path.
## Use shortened spawn delays for a quick automated regression; preserve every roster and cap.
func _test_full_campaign() -> void:
	Wavecontrol.reset_run()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	campaign_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(campaign_main)
	campaign_main.get_node("Player").set_physics_process(false)
	Signalbus.next_wave.connect(_on_campaign_start)
	Signalbus.new_enemy.connect(_on_campaign_spawn)
	Signalbus.wave_complete.connect(_on_campaign_complete)
	Signalbus.game_over.connect(_on_campaign_victory)
	for number: int in range(1, 51):
		_check(Wavecontrol.wave == number and Wavecontrol.can_start_wave(),
			"Wave %d starts from the correct prepared state" % number)
		Wavecontrol.spawnrate = 0.001
		Wavecontrol.spawn_enemy()
		Wavecontrol.spawn_enemy()
		var deadline: int = Time.get_ticks_msec() + 8000
		while Wavecontrol.wave_active and Time.get_ticks_msec() < deadline:
			await get_tree().process_frame
		_check(not Wavecontrol.wave_active, "Wave %d completes without getting stuck" % number)
		_check(actual_roster == Wavecontrol.campaign[number - 1]["counts"],
			"Wave %d spawned exactly its documented roster through the game scene" % number)
		if Wavecontrol.wave_active:
			break
		# Let queued enemy deletions finish before starting another wave.
		await get_tree().process_frame
	_check(completed_waves == 49 and victories == 1 and observed_wave == 50
		and Wavecontrol.wave == 50
		and Wavecontrol.finished and not Wavecontrol.can_start_wave(),
		"Exactly 49 transitions and one victory; no extra or repeated wave")
	print("Campaign integration: %d wave starts, %d enemies, %d victories" % [
		observed_wave, actual_spawn_count, victories
	])
	get_tree().paused = false
	campaign_main.free()

## Reset actual-roster counting and verify each start updates the HUD exactly once.
func _on_campaign_start(number: int) -> void:
	_check(number == observed_wave + 1, "Wave start numbers are consecutive and unique")
	observed_wave = number
	actual_roster.clear()
	var label: Label = campaign_main.get_node("game_hud/wave_message")
	_check(label.text == "Wave: %d" % number, "HUD matches this wave without a maximum suffix")

## Find the actual spawned ship by its generation and ID, then exercise its real death path.
func _on_campaign_spawn(type: int, generation: int, spawn_id: int) -> void:
	var enemy: EnemyShip
	for node: Node in campaign_main.get_children():
		var candidate: EnemyShip = node as EnemyShip
		if candidate != null and candidate.campaign_generation == generation and (
			candidate.campaign_spawn_id == spawn_id
		):
			enemy = candidate
			break
	_check(is_instance_valid(enemy), "Spawn signal creates an actual uniquely identified ship")
	if not is_instance_valid(enemy):
		return
	_check(enemy.type == type and observed_wave == Wavecontrol.wave,
		"Spawned enemy type and wave match the scheduler")
	actual_roster[enemy.type] = int(actual_roster.get(enemy.type, 0)) + 1
	actual_spawn_count += 1
	if type == Wavecontrol.ENEMY7:
		_check(is_instance_valid(enemy.harvester) and enemy.health == 200,
			"Campaign Harvester spawns with specialist AI and original hull health")
	var before_kills: int = Wavecontrol.enemy_kc
	Signalbus.kc_point.emit(generation - 1, spawn_id)
	Signalbus.kc_point.emit(-1, -1)
	_check(Wavecontrol.enemy_kc == before_kills, "Stale and test enemy deaths cannot advance waves")
	enemy._take_damage(enemy.health)
	var after_kills: int = Wavecontrol.enemy_kc
	Signalbus.kc_point.emit(generation, spawn_id)
	_check(Wavecontrol.enemy_kc == after_kills, "Duplicate death cannot advance a wave")

## Count real nonfinal wave completions and verify their sequence.
func _on_campaign_complete(number: int) -> void:
	completed_waves += 1
	_check(number == completed_waves and number == observed_wave,
		"Wave completion matches the wave that actually spawned")

## Count only campaign victories.
func _on_campaign_victory(won: bool) -> void:
	if won:
		victories += 1

## Increment the observed spawn count for the given enemy type.
func _on_spawn(type: int, _generation: int, _spawn_id: int) -> void:
	observed[type] = int(observed.get(type, 0)) + 1

## Record and print a failed campaign assertion.
func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)
