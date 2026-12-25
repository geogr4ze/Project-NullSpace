extends Node

const Mine = preload("res://scripts/enemy6_mine.gd")
const Effect = preload("res://scripts/visuals/void_battlefield_effect.gd")
const MINE_SCENE: PackedScene = preload("res://scenes/enemy6_mine.tscn")

var failures: int = 0


## Run after the gameplay autoloads and viewport are ready.
func _ready() -> void:
	call_deferred("_run")


## Verify the real shared world compositor, HUD/input isolation, lens cap and cleanup.
func _run() -> void:
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	var main: Node2D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var player: Node2D = main.get_node("Player")
	player.set_physics_process(false)
	var effect: Effect = main.get_node("VoidBattlefieldEffect") as Effect
	effect.set_process(false)
	var center: Vector2 = Vector2(850.0, 450.0)
	var viewport: Rect2 = effect.get_viewport_rect()
	player.global_position = center + Vector2(80.0, 0.0)
	var canvas_before: Transform2D = effect.get_canvas_transform()
	var player_before: Vector2 = player.global_position
	var mine: Mine = _blast_at(main, center, 0.03)
	effect._process(0.0)
	_check(effect.lens_count == 1 and effect.overlay.visible
		and effect.lens_material.shader == Effect.LensShader,
		"Active visible mine configures the single shared screen shader")
	_check(is_equal_approx(effect.lens_data[0].z, mine.blast_radius())
		and is_equal_approx(effect.lens_data[0].w, 0.03),
		"Shader receives the current physical blast radius and elapsed time")
	_check(effect.shake_pixels.length() > 0.0
		and effect.shake_pixels.length() <= Effect.MAX_SHAKE
		and effect.overlay.size.is_equal_approx(viewport.size),
		"Near detonation briefly shakes the full rendered battlefield")
	_check(mine.global_position.is_equal_approx(center)
		and player.global_position.is_equal_approx(player_before)
		and effect.get_canvas_transform().is_equal_approx(canvas_before),
		"Screen shake never alters mine, player or viewport coordinates")
	var offset: Vector2 = canvas_before.affine_inverse().basis_xform(effect.shake_pixels)
	_check(mine.blast_visual.global_position.is_equal_approx(center - offset)
		and mine.blast_visual.z_index > effect.z_index
		and player.aim_indicator.z_index > mine.blast_visual.z_index,
		"Hazard outline tracks the shaken image and aim overlay stays above the lens")
	_check(main.get_node("game_hud").layer > 0
		and effect.overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"HUD canvas and mouse input are isolated from the world pass")

	player.global_position = Vector2(100, 750)
	mine.blast_visual.show_blast(mine.blast_radius(), 0.05)
	effect._process(0.0)
	_check(effect.shake_pixels.is_zero_approx() and effect.lens_count == 1,
		"Distant detonation still lenses space without shaking the player")
	_check(effect.overlay.size.x < viewport.size.x
		and effect.overlay.size.y < viewport.size.y,
		"When not shaking, the shader draws only the lens bounding region")
	_check(Effect.impact_strength(0.0, 0.0) == Effect.MAX_SHAKE
		and Effect.impact_strength(300.0, 0.08) < Effect.MAX_SHAKE
		and Effect.impact_strength(Effect.SHAKE_RANGE, 0.0) == 0.0
		and Effect.impact_strength(0.0, Effect.SHAKE_SECONDS) == 0.0,
		"Shake decays with both distance and elapsed time")

	var blasts: Array[Mine] = [mine]
	for index: int in 12:
		var row: int = floori(float(index) / 4.0)
		var point: Vector2 = center + Vector2((index % 4 - 1.5) * 140.0,
			(row - 1) * 110.0)
		blasts.append(_blast_at(main, point, 0.06))
	player.global_position = center
	effect._process(0.0)
	_check(effect.lens_count == Effect.MAX_LENSES
		and effect.lens_data.size() == Effect.MAX_LENSES
		and effect.get_child_count() == 1
		and effect.shake_pixels.length() <= Effect.MAX_SHAKE,
		"Thirteen simultaneous mines share one bounded pass and capped shake")
	for blast: Mine in blasts:
		_check(is_instance_valid(blast.blast_visual),
			"Every mine retains its own readable ordinary blast art, even beyond the lens cap")
		blast.blast_visual.show_fade(0.0)
	effect._process(0.0)
	_check(effect.lens_count == 0 and not effect.overlay.visible
		and effect.shake_pixels.is_zero_approx(),
		"Fading or cleared explosions leave no screen effect")
	for blast: Mine in blasts:
		_check(blast.blast_visual.global_position.is_equal_approx(blast.global_position),
			"All blast art returns to its exact physical center after shake")
		blast.queue_free()
	await get_tree().process_frame
	main.free()
	Shopcontrol.reset_run()
	Modecontrol.reset_run()
	Wavecontrol.reset_run()
	print("Void lens tests: %d failures" % failures)
	get_tree().quit(0 if failures == 0 else 1)


## Spawn a normal mine at a world position, detonate it and pause its timeline.
## Set the visual time for deterministic overlap and rendering tests.
func _blast_at(main: Node2D, point: Vector2, age: float) -> Mine:
	var mine: Mine = MINE_SCENE.instantiate() as Mine
	mine.position = point
	main.add_child(mine)
	mine.explosion()
	mine.blast_tween.pause()
	mine.blast_visual.show_blast(mine.blast_radius(), age)
	return mine


## Record a failing assertion while allowing the independent checks to continue.
func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + description)
