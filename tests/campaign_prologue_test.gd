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
	_check(Prologue.FRONTLINE_COUNT == 32 and cinematic.enemy_paths.size() == 32,
		"32 non-firing contact fighters close in from three directions")
	_check(Prologue.SPEAR_COUNT == 4 and cinematic.shots.size() == 8,
		"exactly four SPEARs fire two staggered volleys")
	var firing_counts: Array[int] = [0, 0, 0, 0]
	for shot: Prologue.Shot in cinematic.shots:
		_check(shot.shooter >= 0 and shot.shooter < Prologue.SPEAR_COUNT,
			"each hostile shot belongs to a SPEAR rather than a contact fighter")
		firing_counts[shot.shooter] += 1
		_check(shot.arrival < Prologue.DETONATION, "all eight projectiles precede the supermine")
		var aim: float = cinematic.spear_heading(shot.shooter, shot.launch)
		_check(absf(angle_difference(aim, shot.heading)) < 0.001,
			"the SPEAR aims along the actual shot without snapping")
		var center: Vector2 = cinematic.spear_position(shot.shooter, shot.launch)
		var direction: Vector2 = Vector2.from_angle(aim)
		_check(shot.origin.is_equal_approx(center + direction * Prologue.SPEAR_MUZZLE),
			"projectile begins at the gameplay muzzle")
		_check((shot.origin + direction * (shot.arrival - shot.launch)
			* Prologue.SPEAR_SHOT_SPEED).distance_to(shot.target) < 0.1,
			"projectile follows its barrel direction at gameplay speed")
		_check(center.x > Prologue.MINE_POSITION.x + 350.0,
			"SPEAR remains behind the close-range swarm")
		var recoil: Vector2 = cinematic.spear_position(shot.shooter, shot.launch + 0.2) \
			- cinematic._spear_base_position(shot.shooter, shot.launch + 0.2)
		_check(recoil.dot(direction) < -5.0, "SPEAR kicks backwards after discharge")
		if shot.impact:
			_check(shot.target.distance_to(cinematic.friendly_position(
				shot.target_pilot, shot.arrival)) < 0.1, "predicted hit reaches moving victim")
	_check(firing_counts == [2, 2, 2, 2], "every SPEAR fires twice, no other hostile ship fires")
	var ion_counts: Array[int] = [0, 0, 0, 0]
	var ion_kills: int = 0
	var destroyed: Dictionary = {}
	for shot: Prologue.IonShot in cinematic.ion_shots:
		ion_counts[shot.shooter] += 1
		_check(shot.launch >= Prologue.AMBUSH and shot.arrival < Prologue.DETONATION,
			"blue squad returns fire only during the ambush")
		_check(not cinematic.wing_losses.has(shot.shooter) or
			shot.launch < float(cinematic.wing_losses[shot.shooter]), "only living pilots fire")
		var aim: float = cinematic.friendly_heading(shot.shooter, shot.launch)
		var center: Vector2 = cinematic.friendly_position(shot.shooter, shot.launch)
		var direction: Vector2 = Vector2.from_angle(aim)
		_check(shot.origin.is_equal_approx(center + direction * Prologue.ION_MUZZLE),
			"blue ship aims and fires from the real Ion Blaster muzzle")
		_check((shot.origin + direction * (shot.arrival - shot.launch)
			* Prologue.ION_SHOT_SPEED).distance_to(shot.target) < 0.1,
			"Ion Blaster projectile follows its firing direction and gameplay speed")
		_check(shot.target.distance_to(cinematic.enemy_position(shot.target_enemy,
			shot.arrival)) < 0.1, "Ion Blaster impact reaches the moving attacker")
		_check(not destroyed.has(shot.target_enemy), "never shoot already destroyed enemies")
		if shot.lethal:
			ion_kills += 1
			destroyed[shot.target_enemy] = true
			_check(is_equal_approx(float(cinematic.enemy_losses[shot.target_enemy]),
				shot.arrival), "lethal hits destroy the enemy at the actual arrival")
	_check(ion_counts == [2, 2, 2, 2] and ion_kills == 6,
		"all four blue ships return fire; six distinct fighters are destroyed")
	for pilot: int in Prologue.FORMATION.size():
		for sample: int in range(roundi(Prologue.AMBUSH / Prologue.HEADING_STEP),
				roundi(Prologue.DETONATION / Prologue.HEADING_STEP) - 1):
			var time: float = sample * Prologue.HEADING_STEP
			var correction: float = absf(angle_difference(cinematic.friendly_heading(pilot,
				time), cinematic.friendly_heading(pilot, time + Prologue.HEADING_STEP)))
			_check(correction <= Prologue.MAX_TURN_SPEED * Prologue.HEADING_STEP + 0.0001,
				"aim correction respects the cinematic's smooth yaw rate")
	_check(cinematic.wing_losses.size() == 2, "two wing losses follow the actual impacts")
	_check(is_equal_approx(Prologue.SHIP_SCALE, 0.098), "native gameplay sprite size")
	for heading: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
		_check(Vector2.UP.rotated(Prologue.art_rotation(heading)).is_equal_approx(
			Vector2.from_angle(heading)), "native up-facing sprite matches its flight direction")
	for headings: PackedFloat32Array in cinematic.friendly_heads + cinematic.enemy_heads:
		for index: int in range(1, headings.size()):
			if absf(headings[index] - headings[index - 1]) > (
					Prologue.MAX_TURN_SPEED * Prologue.HEADING_STEP + 0.0001):
				_check(false, "aircraft yaw is capped and does not jump between frames")
				break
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
	var visible_view: Rect2 = Rect2(Vector2.ZERO, Prologue.DESIGN_SIZE)
	for shot: Prologue.Shot in cinematic.shots:
		var camera: Transform2D = cinematic._camera_at(shot.launch)
		_check(visible_view.grow(-85.0).has_point(camera * cinematic.spear_position(
			shot.shooter, shot.launch)), "firing SPEAR is fully framed during both volleys")
	var peak_visible: int = 0
	for time: float in [8.5, 9.5, 10.5, 11.5, 12.5, 13.5]:
		var camera: Transform2D = cinematic._camera_at(time)
		var visible: int = 0
		for index: int in Prologue.FRONTLINE_COUNT:
			if time >= cinematic.enemy_entry(index) and (not cinematic.enemy_losses.has(index)
					or time < float(cinematic.enemy_losses[index])):
				if visible_view.has_point(camera * cinematic.enemy_position(index, time)):
					visible += 1
		peak_visible = maxi(peak_visible, visible)
	_check(peak_visible >= 24, "wide shot contains a genuinely large hostile formation")
	var original_transform: Transform2D = cinematic.camera_transform
	for frame: float in [0.0, 4.2, 6.0, 9.85, 11.3, 12.6, 14.2, 14.45, 15.55,
			16.8, 18.9, 19.4, 20.0, 23.5, 27.3, 30.0, 33.0, 36.3, 39.9]:
		cinematic.elapsed = frame
		cinematic._update_frame()
		await get_tree().process_frame
		_check(cinematic.background.alternate_field == (frame < Prologue.FIELD_CHANGE),
			"opening alternate field and original post-blackout field")
		_check(cinematic.camera_transform.is_finite(), "finite camera transform")
		_check(cinematic.camera_transform.get_scale().x <= 1.0,
			"wide framing never enlarges the world beyond gameplay size")
		_check(cinematic.lens_overlay.visible == (frame >= Prologue.MINE_ARM
			and frame < Prologue.DETONATION + 1.65), "lens active only during supermine")
	_check(is_equal_approx(Prologue.blackout(Prologue.FIELD_CHANGE - 0.001), 1.0)
		and is_equal_approx(Prologue.blackout(Prologue.FIELD_CHANGE), 1.0),
		"starfield changes under completely black transition")
	_check(cinematic.camera_transform != original_transform, "camera moves through prologue")
	_check(not Prologue.is_base_scene(Prologue.DISCOVERY - 0.001)
		and Prologue.is_base_scene(Prologue.DISCOVERY)
		and Prologue.is_base_scene(Prologue.DURATION), "independent base shot through ending")
	var drift_camera: Transform2D = cinematic._camera_at(Prologue.DISCOVERY - 0.001)
	var base_camera: Transform2D = cinematic._camera_at(Prologue.DISCOVERY)
	_check(drift_camera.origin.distance_to(base_camera.origin) > 500.0,
		"discovery hard cuts to an independent camera, rather than panning from player")
	_check(visible_view.grow(-350.0).has_point(base_camera * Prologue.STATION_POSITION),
		"base station is fully framed with room for reinforcements")
	_check(Prologue.BASE_DEPLOY_START > Prologue.DISCOVERY + 1.7,
		"base powers up before it deploys")
	for index: int in 24:
		var launch: float = Prologue.BASE_DEPLOY_START + index * 0.17
		_check(cinematic._incoming_position(index, launch).is_equal_approx(
			Prologue.STATION_POSITION + Vector2(-340.0, -190.0 + (index % 3) * 190.0)
			* Prologue.STATION_SCALE), "base reinforcements launch from their hangar mouth")
	_check(Prologue.blackout(Prologue.DURATION) == 0.0, "direct final cut to gameplay")
	_check(Savecontrol.active_slot == original_slot and Shopcontrol.shopmoney == original_money
		and not cinematic.finished, "cinematic is isolated from campaign state")
	cinematic.free()
	get_tree().quit(0 if failures == 0 else 1)
