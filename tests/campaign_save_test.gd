extends Node

var failures: int = 0

## Defer testing until autoloads and the project tree are ready.
func _ready() -> void:
	_run.call_deferred()

## Check slot isolation, exact checkpoint rollback, endless permanence, and transaction validation.
func _run() -> void:
	Savecontrol.directory = "user://campaign_save_test_%d" % Time.get_ticks_usec()
	_check(Savecontrol.select_slot(1), "select empty slot")
	var first: Dictionary = {"wave": 1, "health": 50, "shield": 0, "energy": 150,
		"score": 0, "mode": 0, "money": 0.0, "levels": {}, "stats": Savecontrol.new_stats()}
	_check(Savecontrol.save_snapshot(first, true), "initial save")
	var anchor: Dictionary = first.duplicate(true)
	anchor.wave = 11
	anchor.money = 200.0
	anchor.health = 35
	_check(Savecontrol.save_snapshot(anchor, true), "wave 10 checkpoint")
	var current: Dictionary = anchor.duplicate(true)
	current.wave = 15
	current.money = 90.0
	current.levels = {"hull": 2}
	_check(Savecontrol.save_snapshot(current), "ordinary autosave")
	_check(Savecontrol.read_slot(1).auto == current, "autosave restored exactly")
	_check(Savecontrol.record_death(15, {"wave": 15}), "death written")
	_check(Savecontrol.read_slot(1).auto == anchor, "death restores wave 11")
	_check(Savecontrol.select_slot(2), "second slot empty")
	_check(Savecontrol.save_snapshot(first, true), "second slot created")
	_check(Savecontrol.read_slot(1).auto == anchor, "slot isolation")
	_check(Savecontrol.select_slot(1), "resume first slot")
	current.wave = 51
	_check(Savecontrol.save_snapshot(current), "endless save")
	Wavecontrol.wave = 51
	Wavecontrol.new_enemy_totals()
	_check(Wavecontrol.can_start_wave() and Wavecontrol.max_alive == 40, "wave 51 playable")
	_check(Wavecontrol.endless_definition(51) == Wavecontrol.endless_definition(51),
		"endless generation repeatable")
	_check(Savecontrol.record_death(51, {"wave": 51}), "endless death")
	_check(not Savecontrol.select_slot(1) and Savecontrol.read_slot(1).ended,
		"permanent death cannot resume")
	Shopcontrol.reset_run()
	Shopcontrol.shopmoney = 100.0
	Shopcontrol.shop_open = true
	_check(not Shopcontrol.buy_batch({"hull": 3}) and Shopcontrol.shopmoney == 100.0,
		"unaffordable transaction leaves state unchanged")
	_check(Shopcontrol.buy_batch({"hull": 1, "energy": 1})
		and Shopcontrol.shopmoney == 30.0, "valid multi-item transaction")
	await _test_live_campaign()
	for slot: int in [1, 2, 3]:
		_check(Savecontrol.delete_slot(slot), "delete test slot")
	DirAccess.remove_absolute(Savecontrol.directory)
	Savecontrol.clear_session()
	get_tree().quit(1 if failures else 0)

## Record a descriptive failure and continue collecting assertions.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)

	
## Exercise real scene restoration, inactive regeneration, completed wave saving and death rollback.
func _test_live_campaign() -> void:
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	_check(Savecontrol.select_slot(3), "select fresh integration slot")
	var arena: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(arena)
	var ship = arena.ship
	ship.set_physics_process(false)
	_check(Savecontrol.read_slot(3).auto.energy == 150, "real campaign initial save")
	ship.health = 32
	ship.hit_timer = 0.0
	ship._on_healing_timer_timeout()
	_check(ship.health == 32, "no hull regeneration between waves")
	Wavecontrol.wave = 10
	Wavecontrol.new_enemy_totals()
	Wavecontrol.wave_active = true
	ship._on_healing_timer_timeout()
	_check(ship.health == 33, "active wave heals hull")
	Shopcontrol.shopmoney = 200.0
	Wavecontrol.spawned_enemy_count = Wavecontrol.total_enemy_count
	Wavecontrol.enemy_kc = Wavecontrol.total_enemy_count - 1
	Wavecontrol.outstanding_spawns[1] = true
	Signalbus.money.emit(5)
	Wavecontrol.kill_count(Wavecontrol.spawn_generation, 1)
	var recovered: Dictionary = Savecontrol.read_slot(3)
	_check(recovered.auto.wave == 11 and recovered.auto.health == 33
		and recovered.checkpoint.money == 205.0, "real completion stores wave 11 and rewards")
	Shopcontrol.set_shop_open(true)
	_check(Shopcontrol.buy_batch({"hull": 1}), "buy upgrade in real campaign")
	var purchased: Dictionary = Savecontrol.read_slot(3)
	_check(purchased.auto.health == 43 and purchased.auto.levels.hull == 1
		and purchased.checkpoint.health == 33, "confirmed purchases update only autosave")
	arena.free()
	Wavecontrol.reset_run()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	_check(Savecontrol.select_slot(3), "reload campaign slot")
	arena = load("res://scenes/main.tscn").instantiate()
	add_child(arena)
	_check(arena.ship.health == 43 and arena.ship.max_health == 60
		and Wavecontrol.wave == 11 and Shopcontrol.shopmoney == 160.0,
		"main scene restores ship, capacity, next wave and credits")
	arena.free()
	Savecontrol.clear_session()
	await get_tree().process_frame
