extends Node

const Prologue = preload("res://scripts/story/campaign_prologue.gd")

var failures: int = 0

## Verify all cinematic stages, continuous paths, framing and isolated routing.
func _ready() -> void:
	call_deferred("_run")

## Record individual failures without interrupting the remaining timeline checks.
func _check(condition: bool, detail: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + detail)

## Sample the timeline densely enough to exercise every camera, lens and starfield transition.
func _run() -> void:
	var cinematic: Prologue = load("res://scenes/campaign_prologue.tscn").instantiate()
	add_child(cinematic)
	cinematic.set_process(false)
	_check(Prologue.next_scene(false) == Prologue.TUTORIAL_SCENE
		and Prologue.next_scene(true) == Prologue.MAIN_SCENE, "correct campaign routing")
	var original_slot: int = Savecontrol.active_slot
	var original_money: float = Shopcontrol.shopmoney
	_check(cinematic.shots.size() > 30, "ambush has authored reciprocal projectiles")
	for shot: Prologue.Shot in cinematic.shots:
		var aim: float = cinematic._aim_for_shot(shot.shooter, shot.friendly, shot.launch, 0.0)
		_check(absf(angle_difference(aim, shot.origin.angle_to_point(shot.target))) < 0.001,
			"ship muzzle tracks its actual projectile direction")
	_check(Prologue.FORMATION.size() == 4, "four ships in formation")
	for index: int in Prologue.FORMATION.size():
		_check(cinematic.friendly_position(index, 2.0).is_equal_approx(
			cinematic.friendly_position(0, 2.0) + Prologue.FORMATION[index]),
			"maintains formation before ambush")
	for boundary: float in [Prologue.AMBUSH, Prologue.DETONATION]:
		for index: int in 4:
			_check(cinematic.friendly_position(index, boundary - 0.001).distance_to(
				cinematic.friendly_position(index, boundary + 0.001)) < 2.0,
				"continuous ship position across narrative boundary")
	var original_transform: Transform2D = cinematic.camera_transform
	for frame: float in [0.0, 4.2, 6.0, 9.85, 11.3, 12.6, 14.2, 14.45, 15.55,
			16.8, 18.9, 19.4, 20.0, 23.5, 27.3, 30.0, 33.0, 36.3, 39.9]:
		cinematic.elapsed = frame
		cinematic._update_frame()
		await get_tree().process_frame
		_check(cinematic.background.alternate_field == (frame < Prologue.FIELD_CHANGE),
			"opening alternate field and original post-blackout field")
		_check(cinematic.camera_transform.is_finite(), "finite camera transform")
		_check(cinematic.lens_overlay.visible == (frame >= Prologue.MINE_ARM
			and frame < Prologue.DETONATION + 1.65), "lens active only during supermine")
	_check(is_equal_approx(Prologue.blackout(Prologue.FIELD_CHANGE - 0.001), 1.0)
		and is_equal_approx(Prologue.blackout(Prologue.FIELD_CHANGE), 1.0),
		"starfield changes under completely black transition")
	_check(cinematic.camera_transform != original_transform, "camera moves through prologue")
	_check(Prologue.blackout(Prologue.DURATION) == 1.0, "final fade to black")
	_check(Savecontrol.active_slot == original_slot and Shopcontrol.shopmoney == original_money
		and not cinematic.finished, "cinematic is isolated from campaign state")
	cinematic.free()
	get_tree().quit(0 if failures == 0 else 1)
