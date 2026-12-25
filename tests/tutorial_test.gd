extends Node

const Tutorial = preload("res://scripts/tutorial/tutorial.gd")
const Progress = preload("res://scripts/tutorial/tutorial_progress.gd")

## Exercise an isolated practice run using the actual player, pickup and enemy death signals.
func _ready() -> void:
	call_deferred("_run")

## Confirm completion gates, live training events and the global-vs-campaign boundary.
func _run() -> void:
	Savecontrol.active_slot = 1
	var scene: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(scene)
	scene.set_process(false)
	scene.ship.set_physics_process(false)
	await get_tree().process_frame
	var passed: bool = Wavecontrol.sandbox_mode and not Savecontrol.enabled()
	passed = passed and scene.step == Tutorial.Step.AIM
	scene._show_step(Tutorial.Step.PICKUP)
	passed = passed and is_instance_valid(scene.pickup)
	scene.pickup._on_pickup_area_body_entered(scene.ship)
	passed = passed and scene.step == Tutorial.Step.FIRE
	scene.ship.shot_timer.advance(10.0)
	passed = scene.ship.fire() and passed and scene.step == Tutorial.Step.ALT
	scene._show_step(Tutorial.Step.ENEMIES)
	for count: int in 5:
		scene.target._take_damage(100)
		await get_tree().process_frame
		passed = passed and scene.targets_defeated == count + 1
	passed = passed and scene.step == Tutorial.Step.HULL
	passed = passed and Savecontrol.record.is_empty()
	passed = passed and Progress.finish() and Progress.completed()
	scene.free()
	Savecontrol.clear_session()
	Wavecontrol.reset_run()
	Shopcontrol.reset_run()
	if not passed:
		printerr("FAIL: tutorial flow or isolation")
	get_tree().quit(0 if passed else 1)
