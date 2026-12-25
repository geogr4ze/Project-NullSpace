extends Node

const Guidance = preload("res://scripts/visuals/combat_guidance.gd")

## Exercise encounter deduplication and successful weapon acquisition queue behavior.
func _ready() -> void:
	call_deferred("_run")

## Verify first encounters, follow-on waves and the two actual acquisition keys.
func _run() -> void:
	var passed: bool = Guidance.new_types({0: 3, 1: 2, 2: 0}, {0: true}) == [1]
	var guide: Guidance = Guidance.new()
	add_child(guide)
	guide._on_purchase("primary1_damage")
	passed = passed and not guide.frame.visible
	guide._on_purchase("unlock_primary2")
	passed = passed and guide.frame.visible and guide.heading.text.contains("Shockwave")
	guide._on_purchase("unlock_primary3")
	passed = passed and guide.pending.size() == 1
	guide._on_wave_started(1)
	passed = passed and guide.seen.has(Wavecontrol.ENEMY1)
	guide.free()
	if not passed:
		printerr("FAIL: encounter or acquisition guidance")
	get_tree().quit(0 if passed else 1)
