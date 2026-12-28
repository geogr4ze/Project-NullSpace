extends Node

const CampaignMenu = preload("res://scripts/campaign_menu.gd")
var failures: int = 0

## Exercise difficulty selection, save migration, actual damage and rollback in isolation.
func _ready() -> void:
	_run.call_deferred()

## Set up isolated slots and verify that the chosen difficulty survives disk reload.
func _run() -> void:
	Savecontrol.directory = "user://difficulty_test_%d" % Time.get_ticks_usec()
	var menu: CanvasLayer = CampaignMenu.new()
	add_child(menu)
	menu._select(1)
	_check(menu.choosing_slot == 1 and Savecontrol.active_slot == 0,
		"Selecting an empty slot asks for difficulty before choosing it")
	menu.transition.custom_step(0.4)
	await get_tree().process_frame
	_check(menu.panel.get_combined_minimum_size().y <= menu.PANEL_SIZE.y,
		"Difficulty options fit the existing hologram at full logical size")
	menu._confirm_difficulty(1, Savecontrol.EASY)
	_check(Savecontrol.difficulty == Savecontrol.EASY and Savecontrol.active_slot == 1,
		"Difficulty selection applies only to the new campaign")
	menu.free()
	await _test_easy()
	await _test_hard()
	for slot: int in [1, 2]:
		Savecontrol.delete_slot(slot)
	DirAccess.remove_absolute(Savecontrol.directory.path_join("last_slot"))
	DirAccess.remove_absolute(Savecontrol.directory)
	Savecontrol.clear_session()
	get_tree().quit(1 if failures > 0 else 0)

## Start a real Easy wave after spending energy and money; retain its exact start state on death.
func _test_easy() -> void:
	Wavecontrol.reset_run()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	game.ship.set_physics_process(false)
	Shopcontrol.shopmoney = 83
	game.ship.health = 31
	game.ship.energy = 124
	game.score = 55
	Wavecontrol.spawn_enemy()
	var original: Dictionary = Savecontrol.read_slot(1).auto
	_check(original.health == 31 and original.energy == 124 and original.money == 83
		and original.score == 55, "Easy captures actual state before the wave")
	game.ship.damage_taken(game.ship.BASIC)
	_check(game.ship.health == 30, "Easy damage remains unchanged")
	game._on_money(20)
	game.ship.energy = 10
	_check(Savecontrol.record_death(1, {"wave": 1, "score": 100}), "Persist Easy death")
	_check(Savecontrol.read_slot(1).auto == original and not Savecontrol.read_slot(1).ended,
		"Easy death restores exact wave-start resources, upgrades and stats")
	Wavecontrol.stop_run()
	game.free()
	Savecontrol.clear_session()
	_check(Savecontrol.select_slot(1, Savecontrol.HARD)
		and Savecontrol.difficulty == Savecontrol.EASY, "Existing difficulty is locked")
	_check(Savecontrol.record_death(51, {"wave": 51}) and not Savecontrol.read_slot(1).ended,
		"Easy retries remain available during endless")
	var legacy: Dictionary = Savecontrol.read_slot(1)
	legacy.version = 2
	legacy.erase("difficulty")
	legacy.auto.money = 11.5
	legacy.checkpoint.money = 11.49
	_check(Savecontrol.write_slot(1, legacy), "Write legacy fractional save")
	var migrated: Dictionary = Savecontrol.read_slot(1)
	_check(migrated.difficulty == Savecontrol.NORMAL and migrated.auto.money == 12
		and migrated.checkpoint.money == 11 and migrated.auto.money is int,
		"Legacy save defaults to Normal and both balances round to nearest integer")
	await get_tree().process_frame

## Test Hard's real hull and shield damage, persistence, terminal death and read-only results.
func _test_hard() -> void:
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	_check(Savecontrol.select_slot(2, Savecontrol.HARD), "Select new Hard campaign")
	var game: Node2D = load("res://scenes/main.tscn").instantiate()
	add_child(game)
	var ship = game.ship
	ship.set_physics_process(false)
	ship.damage_taken(ship.BASIC)
	_check(ship.health == ship.max_health - 2, "Hard contact damage doubles on hull")
	ship.health = ship.max_health
	ship.damage_taken(ship.HARVESTER_LASER)
	_check(ship.health == ship.max_health - 10, "Hard beam damage doubles on hull")
	ship.shield = 100
	ship.shield_act = true
	ship.damage_taken(ship.RAILGUN)
	_check(ship.shield == 50, "Hard railgun damage doubles on an active shield")
	Wavecontrol.sandbox_mode = true
	_check(Savecontrol.damage_multiplier() == 1, "Sandbox is unaffected by Hard selection")
	Wavecontrol.sandbox_mode = false
	_check(Savecontrol.read_slot(2).difficulty == Savecontrol.HARD, "Hard persists to disk")
	game.score = 42
	ship.shield_act = false
	ship.health = 1
	ship.damage_taken(ship.BASIC)
	_check(ship.death and game.run_finished, "Real fatal hit ends the Hard run")
	var ended: Dictionary = Savecontrol.read_slot(2)
	_check(ended.ended and ended.final_result.score == 42 and not Savecontrol.select_slot(2),
		"Hard starts with one life and the ended slot cannot resume")
	var chooser: CanvasLayer = CampaignMenu.new()
	add_child(chooser)
	chooser._select(2)
	_check(chooser.viewing_result and not chooser.leaving,
		"Ended Hard slot opens its final statistics, not gameplay")
	chooser.free()
	game.free()
	get_tree().paused = false
	await get_tree().process_frame

## Record failures without aborting the remaining checks.
func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + description)
