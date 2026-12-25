extends Node

const Prologue = preload("res://scripts/story/campaign_prologue.gd")

## Verify cinematic stage coverage, responsive logical framing and isolated scene routing.
func _ready() -> void:
	call_deferred("_run")

## Render representative frames from each story beat and check campaign state stays untouched.
func _run() -> void:
	var cinematic: Prologue = load("res://scenes/campaign_prologue.tscn").instantiate()
	add_child(cinematic)
	cinematic.set_process(false)
	var passed: bool = Prologue.next_scene(false) == Prologue.TUTORIAL_SCENE
	passed = passed and Prologue.next_scene(true) == Prologue.MAIN_SCENE
	var original_slot: int = Savecontrol.active_slot
	var original_money: float = Shopcontrol.shopmoney
	for frame: float in [0.0, 6.0, 9.5, 12.0, 18.0, 22.0, 26.0, 27.9]:
		cinematic.elapsed = frame
		cinematic.queue_redraw()
		await get_tree().process_frame
	passed = passed and Savecontrol.active_slot == original_slot
	passed = passed and Shopcontrol.shopmoney == original_money and not cinematic.finished
	cinematic.free()
	if not passed:
		printerr("FAIL: cinematic routing or campaign isolation")
	get_tree().quit(0 if passed else 1)
