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
	var legacy: Dictionary = Savecontrol.read_slot(1)
	for snapshot: Dictionary in [legacy.auto, legacy.checkpoint]:
		for key: String in Savecontrol.new_stats():
			if key not in ["Damage dealt", "Damage taken", "Hull healed", "Shield recovered",
				"Enemies defeated", "Credits earned", "Energy collected", "Combat seconds"]:
				snapshot.stats.erase(key)
	_check(Savecontrol.write_slot(1, legacy), "write previous-format save")
	_check(Savecontrol.select_slot(1) and Savecontrol.stats["Credits spent"] == 0,
		"Missing historical counters migrate to zero")
	Wavecontrol.wave_active = true
	_check(Savecontrol.score_kill(10, false, true, false, false) == 15,
		"Stunned enemy grants 50 percent extra score")
	Savecontrol.reset_streak()
	_check(Savecontrol.score_kill(10, false, false, true, false) == 15,
		"Gravity well enemy grants 50 percent extra score")
	_check(Savecontrol.score_kill(10, true, true, true, true) == 30,
		"Combined kill multiplier is capped at three")
	_check(Savecontrol.score_wave(10, 0.0, 50) == 125,
		"Flawless completion awards avoidance and flawless bonuses")
	_check(Savecontrol.score_wave(10, 50.0, 50) == 50,
		"Damage removes avoidance but not completion reward")
	Wavecontrol.wave_active = false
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
	_check(arena.hud.wave_label.text.is_empty(), "Wave announcement hidden before start")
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
	_check(purchased.auto.stats["Credits spent"] == 45
		and purchased.checkpoint.stats["Credits spent"] == 0,
		"Credit spending persists only after a confirmed transaction")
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
	_check(arena.hud.wave_label.text.is_empty(), "Restoring an idle save does not announce a wave")
	var overlay: CanvasLayer = load("res://scripts/game_over_overlay.gd").new()
	arena.add_child(overlay)
	var icon: Texture2D = load("res://scripts/visuals/stat_glyphs.gd").texture("Damage dealt")
	overlay.show_result(false, {"wave": 11, "score": 500, "stats": Savecontrol.stats,
		"killer": {"name": "Test enemy", "texture": icon}, "attack": "Contact"})
	await get_tree().process_frame
	await get_tree().process_frame
	_check(overlay.result_frame.size == Vector2(1120, 700),
		"Result screen uses a fixed logical layout")
	var sprites: Array[Node] = overlay.find_children("*", "TextureRect", true, false)
	var found_killer: bool = false
	var stat_icon_count: int = 0
	for sprite: TextureRect in sprites:
		if sprite.texture == icon and sprite.custom_minimum_size.x == 190.0:
			found_killer = true
		if sprite.custom_minimum_size == Vector2(28, 28) and sprite.texture != null:
			stat_icon_count += 1
	_check(found_killer and stat_icon_count == 23,
		"Death screen renders the fatal enemy and all 23 stat icons")
	var panel: Control = overlay.result_frame.get_child(0)
	_check(panel.size.is_equal_approx(overlay.result_frame.size),
		"Death screen panel fits the scaled result frame")
	arena.free()
	Savecontrol.clear_session()
	await get_tree().process_frame
