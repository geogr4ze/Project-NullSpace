extends Node

const Prologue = preload("res://scripts/story/campaign_prologue.gd")
const Tutorial = preload("res://scripts/tutorial/tutorial.gd")
const Progress = preload("res://scripts/tutorial/tutorial_progress.gd")
const Arena = preload("res://scripts/main.gd")
const HUD = preload("res://scripts/game_hud.gd")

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
	_check(Prologue.next_scene(false).resource_path == Prologue.TUTORIAL_SCENE
		and Prologue.next_scene(true).resource_path == Prologue.MAIN_SCENE, "correct campaign routing")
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
	# Preserve the test across the real scene changes, rather than simulating the destination.
	var tree: SceneTree = get_tree()
	var runner: Node = tree.current_scene
	reparent(tree.root)
	process_mode = Node.PROCESS_MODE_ALWAYS
	cinematic.reparent(tree.root)
	tree.current_scene = cinematic
	runner.queue_free()
	Progress.completed_this_session = false
	cinematic._finish()
	await tree.scene_changed
	await _verify_handoff(true)

	# A fresh completed-tutorial run must take the campaign route with synchronized wave tabs.
	Progress.completed_this_session = true
	Wavecontrol.reset_run()
	Modecontrol.reset_run()
	Shopcontrol.reset_run()
	tree.change_scene_to_file("res://scenes/campaign_prologue.tscn")
	await tree.scene_changed
	var second: Prologue = tree.current_scene as Prologue
	second.set_process(false)
	second._finish()
	await tree.scene_changed
	await _verify_handoff(false)
	Progress.completed_this_session = false
	tree.quit(0 if failures == 0 else 1)

## Verify the live destination starts at its normal spawn with no HUD, accepts no combat input,
## then reveals actual counters and controls without changing underlying resources.
func _verify_handoff(training: bool) -> void:
	var tree: SceneTree = get_tree()
	var arena: Arena = tree.current_scene as Arena
	_check(arena != null and (arena is Tutorial) == training, "correct real destination scene")
	if arena == null:
		return
	var hud: HUD = arena.hud
	var controls: Node2D = hud.get_node("combat_controls")
	var ship_position: Vector2 = arena.ship.position
	var expected: Vector2 = arena.get_viewport_rect().size * 0.5 if training \
		else arena.get_node("PlayerStartPos").position
	_check(ship_position.is_equal_approx(expected) and
		is_equal_approx(arena.ship.rotation, PI * 0.5), "real ship at normal right-facing spawn")
	var background: Node2D = arena.get_node("SpaceBackground/Artwork")
	_check(not background.alternate_field and background.scroll_offset == Vector2.ZERO,
		"actual unshifted gameplay starfield at the cut")
	_check(hud.powering_up and Wavecontrol.startup_active and tree.paused
		and not arena.ship.can_process(), "gameplay locked before the HUD appears")
	_check(not Settingscontrol.prologue_entry and not Settingscontrol.gameplay_entry,
		"one-shot entry flags consumed")
	_check(hud.status_hud.shutdown_fraction == 0.0
		and hud.get_node("energy_count").text == "0"
		and hud.get_node("energy_count").modulate.a == 0.0,
		"initial cut contains no status HUD or visible resource counters")
	_check(not hud.settings_menu.launch_button.visible, "settings gear initially hidden")
	for tab: Control in controls.tab_shown:
		_check(not controls.tab_shown[tab] and tab.get_child(0).disabled,
			"all action tabs retracted and disabled at the cut")
	if training:
		var tutorial: Tutorial = arena as Tutorial
		_check(tutorial.panel.modulate.a == 0.0 and tutorial.typed_characters == 0.0,
			"training instruction hologram starts invisible")
	var health: int = arena.ship.health
	var energy: int = arena.ship.energy
	var credits: float = Shopcontrol.shopmoney
	Input.action_press("strafe_right")
	controls.play_pause_control()
	await tree.create_timer(0.22).timeout
	Input.action_release("strafe_right")
	_check(hud.status_hud.shutdown_fraction == 0.0 and tree.paused,
		"initial player-only hold lasts before the gauges reveal")
	_check(arena.ship.position == ship_position and not Wavecontrol.wave_active,
		"movement and wave commands cannot advance the locked starting shot")
	var saw_partial_gauge: bool = false
	var saw_sliding_pair: bool = false
	var previous_play: float = controls.get_node("play_tab").position.y
	var seen_overlay_fade: bool = false
	var deadline: int = Time.get_ticks_msec() + 8000
	while hud.powering_up and Time.get_ticks_msec() < deadline:
		await tree.process_frame
		var fraction: float = hud.status_hud.shutdown_fraction
		saw_partial_gauge = saw_partial_gauge or (fraction > 0.0 and fraction < 1.0)
		if not training:
			var play_y: float = controls.get_node("play_tab").position.y
			var auto_y: float = controls.get_node("autoplay_tab").position.y
			_check(is_equal_approx(play_y, auto_y), "Play and Autoplay enter together")
			saw_sliding_pair = saw_sliding_pair or not is_equal_approx(play_y, previous_play)
			previous_play = play_y
		else:
			var panel_alpha: float = (arena as Tutorial).panel.modulate.a
			seen_overlay_fade = seen_overlay_fade or (panel_alpha > 0.0 and panel_alpha < 1.0)
	_check(saw_partial_gauge and not hud.powering_up and not tree.paused
		and not Wavecontrol.startup_active, "smooth gauge reveal completes and releases control")
	_check(arena.ship.health == health and arena.ship.energy == energy
		and Shopcontrol.shopmoney == credits and hud.get_node("energy_count").text == str(energy),
		"power-up is visual only and displays the actual final resource values")
	_check(arena.ship.position == ship_position and
		is_equal_approx(arena.ship.rotation, PI * 0.5), "ship never jumps during the reveal")
	if training:
		var tutorial: Tutorial = arena as Tutorial
		_check(seen_overlay_fade and tutorial.panel.modulate.a == 1.0
			and tutorial.step == Tutorial.Step.AIM, "first instruction fades in before training")
		_check(not controls.tab_shown[controls.get_node("play_tab")]
			and not controls.tab_shown[controls.get_node("autoplay_tab")],
			"tutorial keeps later lesson controls hidden")
	else:
		_check(saw_sliding_pair and controls.tab_shown[controls.get_node("play_tab")]
			and controls.tab_shown[controls.get_node("autoplay_tab")],
			"campaign pair visibly slides in and becomes available together")
