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
	guide._process(0.15)
	passed = passed and guide.warning_text.length() > 10
	passed = passed and guide.warning.text.length() < guide.warning_text.length()
	passed = passed and guide.warning.position.y > get_viewport().get_visible_rect().size.y * 0.5
	guide._on_wave_started(1)
	guide._process(1.0)
	passed = passed and guide.warning_seconds == Guidance.WARNING_HOLD_SECONDS
	guide._process((guide.warning_text.length() - guide.warning_typed) / Guidance.WARNING_TEXT_RATE)
	passed = passed and guide.warning_typed == guide.warning_text.length()
	passed = passed and not guide.warning_text.is_empty()
	guide._process(guide.warning_seconds)
	passed = passed and not guide.warning.text.is_empty()
	passed = passed and is_equal_approx(guide.warning.modulate.a, 1.0)
	guide._process(0.5)
	passed = passed and is_equal_approx(guide.warning.modulate.a, 0.5)
	passed = passed and not guide.warning.text.is_empty()
	guide._process(0.5)
	passed = passed and guide.warning.text.is_empty()
	passed = passed and guide.warning.modulate.a == 0.0
	guide._preview(4)
	passed = passed and guide.warning.modulate.a == 1.0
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
