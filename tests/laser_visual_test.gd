extends Node
# Run: godot --headless --path . res://tests/test_runner.tscn -- res://tests/laser_visual_test.gd
const BeamParticles = preload("res://scripts/visuals/primary3_particles.gd")
var failures: int = 0

## Defer laser visual checks until scene-tree initialization completes.
func _ready() -> void:
	call_deferred("_run")

## Load the player scene and validate the continuous laser effect and associated visual properties against the expected behavior.
func _run() -> void:
	var player_scene: PackedScene = load("res://scenes/player.tscn") as PackedScene
	_check(player_scene != null, "Player scene loads")
	if player_scene != null:
		var player: CharacterBody2D = player_scene.instantiate() as CharacterBody2D
		var beam: Node2D = player.get_node_or_null("LaserBeam") as Node2D
		_check(beam != null, "Player owns the continuous laser effect")
		if beam != null:
			_check(!beam.visible, "Laser starts hidden")
			var muzzle: Marker2D = player.get_node("Muzzle") as Marker2D
			_check(beam.position.is_equal_approx(muzzle.position),
				"Continuous beam starts at the original muzzle")
			for part_name: String in ["OuterGlow", "BlueBand", "Core"]:
				var part: Line2D = beam.get_node_or_null(part_name) as Line2D
				_check(part != null, "Beam contains " + part_name)
				if part != null:
					_check(part.points.size() == 2 and
						part.points[0].is_equal_approx(Vector2.ZERO) and
						part.points[1].is_equal_approx(Vector2(0, -2200)),
						"Single straight line for " + part_name)
			var outer: Line2D = beam.get_node("OuterGlow") as Line2D
			var core: Line2D = beam.get_node("Core") as Line2D
			_check(outer.width > core.width, "Glow envelops the solid core")
			var band: Line2D = beam.get_node("BlueBand") as Line2D
			_check(outer.default_color.b > outer.default_color.r and
				outer.default_color.b < 0.65,
				"Laser outer glow uses the restrained deep blue palette")
			_check(band.default_color.b > band.default_color.g and
				band.default_color.g < 0.6,
				"Laser band stays blue instead of bright cyan")
			_check(core.default_color.b > core.default_color.r and
				core.default_color.a >= 0.99,
				"Laser core stays solid and legible")
			var particles: Node2D = beam.get_node_or_null("BeamPixels") as Node2D
			_check(particles != null and particles.get_script() == BeamParticles,
				"Blue laser uses the shared streaming pixel effect")
			if particles != null:
				_check(particles.beam_width == band.width
					and particles.beam_length == 2200.0
					and is_equal_approx(particles.rotation, -PI * 0.5),
					"Pixel overlay matches authored beam axis, length and width")
			_check(BeamParticles.BLUE_LIGHT.b > BeamParticles.BLUE_LIGHT.g
				and BeamParticles.BLUE_CORE.b > BeamParticles.BLUE_CORE.g,
				"Particles match the player's blue palette")
			for index: int in 150:
				var rect: Rect2 = BeamParticles.particle_rect(index, 2200.0, 24.0, 0.123)
				_check(Rect2(0, -12, 2200, 24).encloses(rect),
					"Streaming pixels stay inside existing beam bounds")
			_check(BeamParticles.particle_rect(3, 2200.0, 24.0, 0.0)
				!= BeamParticles.particle_rect(3, 2200.0, 24.0, 0.2),
				"Particles move over time along the beam")
		player.free()

	var bullet_scene: PackedScene = load("res://scenes/player_projectile.tscn") as PackedScene
	_check(bullet_scene != null, "Projectile scene loads")
	if bullet_scene == null:
		get_tree().quit(1)
		return
	for mode: int in [Modecontrol.PRIMARY1, Modecontrol.PRIMARY2, Modecontrol.PRIMARY3]:
		var projectile: RigidBody2D = bullet_scene.instantiate() as RigidBody2D
		_check(projectile != null, "Projectile spawns")
		if projectile == null:
			continue
		projectile.call("configure_mode", mode)
		get_tree().root.add_child(projectile)
		var laser: bool = mode == Modecontrol.PRIMARY3
		var sprite: AnimatedSprite2D = projectile.get_node("Skin") as AnimatedSprite2D
		var collision: CollisionShape2D = (
			projectile.get_node("CollisionShape2D") as CollisionShape2D
		)
		_check(sprite.visible == !laser,
			"Default and wave shots remain visible, laser shots are hidden")
		_check(projectile.get_node_or_null("LaserOuterGlow") == null and
			projectile.get_node_or_null("LaserBlueSparks") == null,
			"Individual laser projectiles do not have beam overlays")
		var authored: CollisionShape2D
		if mode == Modecontrol.PRIMARY1:
			authored = projectile.get_node("BulletCollision") as CollisionShape2D
		elif mode == Modecontrol.PRIMARY2:
			authored = projectile.get_node("WaveCollision") as CollisionShape2D
		else:
			authored = projectile.get_node("LaserCollision") as CollisionShape2D
		if mode == Modecontrol.PRIMARY2:
			_check(collision.disabled, "Wave uses segmented collision instead of its old capsule")
		else:
			_check(collision.shape == authored.shape,
				"Original projectile collision shape is unchanged")
			_check(collision.transform.is_equal_approx(authored.transform),
				"Original collision transform is unchanged")
		projectile.free()
	if failures > 0:
		push_error(str(failures) + " laser visual tests failed")
	get_tree().quit(1 if failures > 0 else 0)

## Increment failures and print the description when a visual assertion is false.
func _check(ok: bool, description: String) -> void:
	if !ok:
		failures += 1
		printerr("FAIL: " + description)
