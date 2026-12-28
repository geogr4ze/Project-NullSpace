extends Node

var failures: int = 0

## Defer testing until autoloads and the project tree are ready.
func _ready() -> void:
	_run.call_deferred()

## Check slot isolation, exact checkpoint rollback, endless permanence, and transaction validation.
func _run() -> void:
	Savecontrol.directory = "user://campaign_save_test_%d" % Time.get_ticks_usec()
	_check(Savecontrol.last_opened_slot() == 0, "fresh profile has no quick-resume slot")
	await _test_empty_home()
	_check(Savecontrol.select_slot(1), "select empty slot")
	var first: Dictionary = {"wave": 1, "health": 50, "shield": 0, "energy": 150,
		"score": 0, "mode": 0, "money": 0, "levels": {}, "stats": Savecontrol.new_stats()}
	_check(Savecontrol.save_snapshot(first, true), "initial save")
	_check(Savecontrol.last_opened_slot() == 1, "first successful save establishes quick resume")
	var legacy: Dictionary = Savecontrol.read_slot(1)
	legacy.version = 1
	for snapshot: Dictionary in [legacy.auto, legacy.checkpoint]:
		snapshot.levels = {"weapon": 2, "unlock_mode1": 1, "wave_damage": 1}
		var old_stats: Dictionary = {}
		for old_key: String in Savecontrol.LEGACY_STATS:
			var key: String = Savecontrol.LEGACY_STATS[old_key]
			if key in ["damage_dealt", "damage_taken", "hull_healed", "shield_recovered",
					"enemies_defeated", "credits_earned", "energy_collected", "combat_seconds"]:
				old_stats[old_key] = snapshot.stats[key]
		old_stats["Default shots"] = 17
		snapshot.stats = old_stats
	_check(Savecontrol.write_slot(1, legacy), "write previous-format save")
	_check(Savecontrol.select_slot(1) and Savecontrol.stats["credits_spent"] == 0
		and Savecontrol.stats["primary1_shots"] == 17
		and Savecontrol.record.auto.levels.get("primary1_damage") == 2
		and Savecontrol.record.checkpoint.levels.get("primary2_damage") == 1,
		"Legacy display statistics and purchased upgrades migrate without loss")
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
	anchor.money = 200
	anchor.health = 35
	_check(Savecontrol.save_snapshot(anchor, true), "wave 10 checkpoint")
	var current: Dictionary = anchor.duplicate(true)
	current.wave = 15
	current.money = 90
	current.levels = {"hull": 2}
	_check(Savecontrol.save_snapshot(current), "ordinary autosave")
	_check(Savecontrol.read_slot(1).auto == current, "autosave restored exactly")
	_check(Savecontrol.record_death(15, {"wave": 15}), "death written")
	_check(Savecontrol.read_slot(1).auto == anchor, "death restores wave 11")
	_check(Savecontrol.select_slot(2), "second slot empty")
	_check(Savecontrol.save_snapshot(first, true), "second slot created")
	_check(Savecontrol.last_opened_slot() == 2, "new second slot becomes the most recent save")
	_check(Savecontrol.read_slot(1).auto == anchor, "slot isolation")
	_check(Savecontrol.select_slot(1), "resume first slot")
	Savecontrol.clear_session()
	_check(Savecontrol.last_opened_slot() == 1, "last opened slot survives clearing session")
	_check(Savecontrol.select_slot(1), "reopen most recent save")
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
	_check(Savecontrol.last_opened_slot() == 0, "permanent death falls back to save selector")
	Shopcontrol.reset_run()
	Shopcontrol.shopmoney = 100.0
	Shopcontrol.shop_open = true
	_check(not Shopcontrol.buy_batch({"hull": 3}) and Shopcontrol.shopmoney == 100.0,
		"unaffordable transaction leaves state unchanged")
	_check(Shopcontrol.buy_batch({"hull": 1, "energy": 1})
		and Shopcontrol.shopmoney == 30.0, "valid multi-item transaction")
	await _test_live_campaign()
	await _test_quick_resume()
	for slot: int in [1, 2, 3]:
		_check(Savecontrol.delete_slot(slot), "delete test slot")
	_check(Savecontrol.last_opened_slot() == 0, "deleted last save cannot quick resume")
	DirAccess.remove_absolute(Savecontrol.directory.path_join("last_slot"))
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
	_check(purchased.auto.stats["credits_spent"] == 45
		and purchased.checkpoint.stats["credits_spent"] == 0,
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
	var icon: Texture2D = load("res://scripts/visuals/stat_glyphs.gd").texture("damage_dealt")
	overlay.show_result(false, {"wave": 11, "score": 500, "stats": Savecontrol.stats,
		"killer": {"name": "Test enemy", "texture": icon}, "attack": "Contact"})
	await get_tree().process_frame
	await get_tree().process_frame
	_check(overlay.result_fraction < 1.0 and overlay.result_clip.clip_contents,
		"Result opens with a clipped holographic scan")
	overlay.result_transition.custom_step(0.3)
	_check(overlay.result_fraction == 1.0 and overlay.result_clip.size == overlay.result_panel.size,
		"Hologram reveals full result without stretching artwork")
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
	var panel: Control = overlay.result_panel
	_check(panel.size.is_equal_approx(overlay.result_frame.size),
		"Death screen panel fits the scaled result frame")
	arena.free()
	Savecontrol.clear_session()
	await get_tree().process_frame


## Verify actual home navigation with no saved campaign and verify shared background resources.
func _test_empty_home() -> void:
	var home: Node2D = load("res://scenes/start_page.tscn").instantiate()
	add_child(home)
	await get_tree().process_frame
	var home_art: Node2D = home.get_node("SpaceBackground/Artwork")
	for scene_path: String in ["res://scenes/main.tscn", "res://scenes/combat_sandbox.tscn"]:
		var arena: Node2D = load(scene_path).instantiate()
		var art: Node2D = arena.get_node("SpaceBackground/Artwork")
		_check(art.ART == home_art.ART and art.ART_SCALE == home_art.ART_SCALE
			and art.get_script() == home_art.get_script()
			and not art.alternate_field and not home_art.alternate_field
			and art.get_parent().layer == home_art.get_parent().layer,
			"Each gameplay scene uses the same original starfield at its fixed scale")
		arena.free()
	_check(not home.has_node("autoplay_button"), "Obsolete hidden Settings button is removed")
	home.get_node("start_button").pressed.emit()
	var chooser = home.campaign_menu
	_check(is_instance_valid(chooser) and not home.loading,
		"Start opens the selector when no last save exists")
	_check(chooser.clip.clip_contents and chooser.fraction == 0.0,
		"Save selector begins as a clipped hologram")
	chooser.transition.custom_step(0.3)
	_check(chooser.clip.size == chooser.panel.size, "Save selector opens without stretching")
	chooser._close()
	await chooser.transition.finished
	await get_tree().process_frame
	_check(not is_instance_valid(home.campaign_menu)
		and home.settings_menu.launch_button.visible,
		"Closing selector restores navigation and persistent settings")
	home.free()

## Exercise actual quick-resume navigation and restore the saved arena in the scene tree.
func _test_quick_resume() -> void:
	var tree: SceneTree = get_tree()
	var runner: Node = tree.current_scene
	get_parent().remove_child(self)
	tree.root.add_child(self)
	runner.queue_free()
	var home: Node2D = load("res://scenes/start_page.tscn").instantiate()
	tree.root.add_child(home)
	tree.current_scene = home
	await tree.process_frame
	home.get_node("saves_button").pressed.emit()
	var chooser = home.campaign_menu
	_check(is_instance_valid(chooser) and not home.loading,
		"Saves explicitly opens the selector even when quick resume is available")
	chooser._confirm_delete(3)
	_check(chooser.confirming_slot == 3 and not Savecontrol.read_slot(3).is_empty(),
		"Delete confirmation preserves the slot until confirmed")
	chooser._cancel_delete()
	chooser._close()
	await chooser.transition.finished
	await tree.process_frame
	home.get_node("start_button").pressed.emit()
	await tree.scene_changed
	var hud = tree.current_scene.hud
	_check(hud.powering_up and tree.paused and not Wavecontrol.can_start_wave(),
		"Gameplay starts locked while the restored gauges power up")
	_check(hud.status_hud.shutdown_fraction < 1.0,
		"Gameplay gauge begins retracted")
	while hud.powering_up:
		await tree.process_frame
	_check(not tree.paused and hud.status_hud.shutdown_fraction == 1.0,
		"Power-up releases the arena after full HUD restoration")
	_check(tree.current_scene.scene_file_path == "res://scenes/main.tscn"
		and Savecontrol.active_slot == 3 and Wavecontrol.wave == 11,
		"Start loads the most recently opened save without an intermediate selector")
