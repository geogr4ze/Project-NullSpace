extends RigidBody2D

const ShipGlowScript = preload("res://scripts/visuals/ship_glow.gd")

# Capture weapon properties on spawn, so switching modes does not change bullets
# already in flight. Each projectile damages each target at most once.
const ENEMY_LAYER: int = 1 << 1
const TANK_SHIELD_LAYER: int = 1 << 9
const TANK_SWEEP_MASK: int = ENEMY_LAYER | TANK_SHIELD_LAYER
const MINE_LAYER: int = 1 << 4
const WAVE_STRIP_COUNT: int = 16
const FIZZLE_SECONDS: float = 0.24
const WavePixelTrail = preload("res://scripts/visuals/primary2_trail.gd")
const Impact = preload("res://scripts/visuals/combat_impact.gd")
const ProjectileBounds = preload("res://scripts/combat/projectile_bounds.gd")

var weapon_mode: int = -1
var damage: int = 1
var pierce: int = 1
var hit_targets: Dictionary = {}
var previous_position: Vector2 = Vector2.ZERO
var cleanup_radius: float = 32.0
var launch_position: Vector2
var travel_limit: float
var dissipating: bool = false
var range_fizzle_tween: Tween
# All wave instances share the same immutable artwork geometry.
static var cached_wave_sources: Array[Rect2] = []
var wave_sources: Array[Rect2] = []
var wave_sections: Array[Rect2] = []
var wave_live: Array[bool] = []
var wave_texture: Texture2D
var wave_cut: bool = false
var wave_query_shape: RectangleShape2D = RectangleShape2D.new()
@onready var projectile_glow: ShipGlowScript = $ProjectileGlow
@onready var wave_trail: WavePixelTrail = $WaveTrail

## Store the projectile's weapon mode before initialization.
func configure_mode(mode: int) -> void:
	weapon_mode = mode

## Initialize purchased damage, pierce, range and authored geometry/effects for the mode.
## If no mode was specified, snapshot the current player mode.
func _ready() -> void:
	if weapon_mode < 0:
		weapon_mode = Modecontrol.mode
	var mode_data: Dictionary = Modecontrol.modes[weapon_mode]
	$Skin.animation = mode_data["bullet_skin"]
	pierce = mode_data["pierce"]
	damage = mode_data["damage"]
	if weapon_mode == Modecontrol.PRIMARY1:
		damage += Shopcontrol.upgrade_level("primary1_damage")
		pierce += Shopcontrol.upgrade_level("primary1_pierce")
	elif weapon_mode == Modecontrol.PRIMARY2:
		damage += Shopcontrol.upgrade_level("primary2_damage")
		pierce += 2 * Shopcontrol.upgrade_level("primary2_pierce")
	else:
		damage += Shopcontrol.upgrade_level("primary3_damage")
	launch_position = global_position
	travel_limit = Shopcontrol.projectile_range(weapon_mode)
	# The one continuous laser visual is on Player. Keep moving laser
	# projectiles and all their collisions, damage and pierce, but hide their
	# individual sprites so the beam has no visible gaps or repeated tips.
	$Skin.visible = weapon_mode != Modecontrol.PRIMARY3
	# Reuse the ship glow's cached sprite-color sampler, but keep the original
	# bullet artwork and its collision untouched.
	if weapon_mode == Modecontrol.PRIMARY1 or weapon_mode == Modecontrol.PRIMARY2:
		projectile_glow.intensity = 0.32 if weapon_mode == Modecontrol.PRIMARY1 else 0.08
		projectile_glow.match_sprite($Skin)
		if weapon_mode == Modecontrol.PRIMARY1:
			projectile_glow.scale = Vector2(0.24, 0.42)
			projectile_glow.position = Vector2.ZERO
			# The regular shot should have a soft tint, not additive bloom.
			projectile_glow.material = null
		else:
			# Keep just a faint blue edge around the original wave pixels.
			# Normal blending prevents additive bloom overpowering the sprite.
			projectile_glow.scale = Vector2(1.82, 1.20)
			projectile_glow.position = Vector2(0, 45.0)
			projectile_glow.material = null
			wave_trail.start_emitting()
	var authored_shape: CollisionShape2D
	if weapon_mode == Modecontrol.PRIMARY1:
		authored_shape = $BulletCollision
	elif weapon_mode == Modecontrol.PRIMARY2:
		authored_shape = $WaveCollision
	elif weapon_mode == Modecontrol.PRIMARY3:
		authored_shape = $LaserCollision
	else:
		push_error("Invalid projectile mode: " + str(weapon_mode))
		queue_free()
		return
	# The authored wave/laser hitboxes use their own offsets and rotations.
	# Copy the full local transform, not just the Shape2D resource.
	$CollisionShape2D.shape = authored_shape.shape
	$CollisionShape2D.transform = authored_shape.transform
	if weapon_mode == Modecontrol.PRIMARY2:
		_initialize_wave()
	previous_position = global_position
	add_to_group("player_projectiles")
	# Include the full hull hitbox and visible sprite/glow, not just its center.
	var hitbox: CollisionShape2D = $CollisionShape2D
	cleanup_radius = maxf(cleanup_radius, ProjectileBounds.rect_radius(
		hitbox.transform, hitbox.shape.get_rect()
	))
	var skin: AnimatedSprite2D = $Skin
	if skin.visible:
		var texture: Texture2D = skin.sprite_frames.get_frame_texture(skin.animation, skin.frame)
		if texture != null:
			var size: Vector2 = texture.get_size()
			var origin: Vector2 = skin.offset - size * 0.5 if skin.centered else skin.offset
			cleanup_radius = maxf(cleanup_radius, ProjectileBounds.rect_radius(
				skin.transform, Rect2(origin, size)
			))
	if projectile_glow.visible:
		cleanup_radius = maxf(cleanup_radius, ProjectileBounds.rect_radius(
			projectile_glow.transform, projectile_glow.get_rect()
		))
	if weapon_mode == Modecontrol.PRIMARY2:
		# Older pixels stay in world space. Allow the entire trailing wake
		# to clear the viewport as well, including its maximum outward drift.
		var speed: float = maxf(linear_velocity.length(), absf(float(mode_data["bullet_speed"])))
		var wake_radius: float = wave_trail.position.length() + wave_trail.emission_rect_extents.length()
		wake_radius += (speed + 26.0) * wave_trail.lifetime + 5.0
		cleanup_radius = maxf(cleanup_radius, wake_radius)

## Divide the original crest into narrow pixel-aligned strips, using opaque bounds per strip.
## Wave collision queries and rendering share these rectangles; other weapons keep authored shapes.
func _initialize_wave() -> void:
	var skin: AnimatedSprite2D = $Skin
	wave_texture = skin.sprite_frames.get_frame_texture(skin.animation, skin.frame)
	var texture_size: Vector2 = wave_texture.get_size()
	if cached_wave_sources.is_empty():
		var image: Image = wave_texture.get_image()
		var bounds: Rect2i = image.get_used_rect()
		for index: int in WAVE_STRIP_COUNT:
			var left: int = bounds.position.x + floori(bounds.size.x * index / float(WAVE_STRIP_COUNT))
			var right: int = bounds.position.x + floori(
				bounds.size.x * (index + 1) / float(WAVE_STRIP_COUNT)
			)
			var region: Rect2i = Rect2i(left, bounds.position.y, right - left, bounds.size.y)
			var visible_bounds: Rect2i = image.get_region(region).get_used_rect()
			if visible_bounds.has_area():
				visible_bounds.position += region.position
				cached_wave_sources.append(Rect2(visible_bounds))
	wave_sources = cached_wave_sources
	var origin: Vector2 = skin.offset - texture_size * 0.5 if skin.centered else skin.offset
	for source: Rect2 in wave_sources:
		wave_sections.append(Rect2(
			skin.transform * (origin + source.position), source.size * skin.scale
		))
		wave_live.append(true)
	# No whole-wave body overlap callbacks: only still-visible strips may deal damage.
	$CollisionShape2D.disabled = true
	collision_layer = 0


## Render surviving strips after the first shield impact; the original intact sprite is used before it.
func _draw() -> void:
	if not wave_cut:
		return
	for index: int in wave_sections.size():
		if wave_live[index]:
			draw_texture_rect_region(wave_texture, wave_sections[index], wave_sources[index])


## Remove the struck strip from both the rendered crest and future collision queries.
## Previously emitted wake pixels remain in world space and the impact produces a brief blue burst.
func _absorb_wave_section(index: int, impact: Vector2) -> void:
	wave_live[index] = false
	wave_cut = true
	$Skin.hide()
	projectile_glow.hide()
	var section: Rect2 = wave_sections[index]
	wave_trail.blocked_ranges.append(Vector2(section.position.x, section.end.x))
	wave_trail.burst(impact)
	queue_redraw()
	if not wave_live.has(true):
		wave_trail.emitting = false
		linear_velocity = Vector2.ZERO


## Match physics contacts to damageable targets, ignoring a suppressed tank shield sensor.
## Return null for unrelated colliders or stale shield areas.
func _wave_target(collider: Object) -> Node2D:
	var target: Node2D = collider as Node2D
	if target == null:
		return null
	if target.name == "TankShield":
		var tank: Node2D = target.get_parent() as Node2D
		if tank == null or not tank.call("is_tank_shield_active"):
			return null
		# A hollow arc and its hull are separate contacts: only the actual arc absorbs strips.
		if tank.call("has_enhanced_shield_geometry"):
			return target
		target = tank
	if target.has_method("is_energy_bubble_active") and not target.is_energy_bubble_active():
		return null
	return target if target.has_method("intercept_projectile") else null


## Query the swept strip through the given travel fraction and return unique damageable targets.
## Updating the reusable rectangle keeps visual strip dimensions and collision geometry identical.
func _wave_contacts(
		space: PhysicsDirectSpaceState2D, query: PhysicsShapeQueryParameters2D,
		section: Rect2, local_motion: Vector2, fraction: float
	) -> Array[Node2D]:
	var swept: Rect2 = section.merge(Rect2(
		section.position + local_motion * fraction, section.size
	))
	wave_query_shape.size = swept.size
	query.transform = Transform2D(
		global_rotation, previous_position + swept.get_center().rotated(global_rotation)
	)
	var targets: Array[Node2D] = []
	for contact: Dictionary in space.intersect_shape(query, 64):
		var target: Node2D = _wave_target(contact["collider"])
		if target != null and not targets.has(target):
			targets.append(target)
	return targets


## Estimate the first intersecting point by bisecting the swept distance.
## Used only where multiple contacts need ordering, or to place shield-impact particles.
func _wave_contact_fraction(
		space: PhysicsDirectSpaceState2D, query: PhysicsShapeQueryParameters2D,
		section: Rect2, local_motion: Vector2, target: Node2D
	) -> float:
	var low: float = 0.0
	var high: float = 1.0
	for step: int in 8:
		var middle: float = (low + high) * 0.5
		if _wave_contacts(space, query, section, local_motion, middle).has(target):
			high = middle
		else:
			low = middle
	return high


## Return whether this contact represents an active shield, not an exposed enhanced hull.
func _wave_shielded(target: Node2D) -> bool:
	if target.name == "TankShield":
		return target.get_parent().call("is_tank_shield_active")
	if target.has_method("has_enhanced_shield_geometry") and target.has_enhanced_shield_geometry():
		return false
	return (
		(target.has_method("is_tank_shield_active") and target.call("is_tank_shield_active"))
		or (target.has_method("is_energy_bubble_active") and target.call("is_energy_bubble_active"))
	)


## Sweep each surviving strip over the previous-to-current physics displacement.
## Process contacts front-to-back; active shields remove only intersecting strips.
func _sweep_wave(current_position: Vector2) -> void:
	if not wave_live.has(true):
		if wave_trail.pixels.is_empty():
			queue_free()
		return
	var displacement: Vector2 = current_position - previous_position
	var local_motion: Vector2 = displacement.rotated(-global_rotation)
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = wave_query_shape
	query.collision_mask = TANK_SWEEP_MASK | MINE_LAYER
	query.collide_with_areas = true
	query.collide_with_bodies = true
	for index: int in wave_sections.size():
		if not wave_live[index] or is_queued_for_deletion():
			continue
		var section: Rect2 = wave_sections[index]
		var targets: Array[Node2D] = _wave_contacts(space, query, section, local_motion, 1.0)
		var contact_times: Dictionary = {}
		for target: Node2D in targets:
			if targets.size() > 1 or _wave_shielded(target):
				contact_times[target] = _wave_contact_fraction(
					space, query, section, local_motion, target
				)
		# Compare actual swept intersection distances, not centers: a large shield
		# can intercept the wave well before the tank's center is reached.
		if targets.size() > 1:
			targets.sort_custom(func(first: Node2D, second: Node2D) -> bool:
				if is_equal_approx(contact_times[first], contact_times[second]):
					return _wave_shielded(first) and not _wave_shielded(second)
				return contact_times[first] < contact_times[second]
			)
		for target: Node2D in targets:
			if target.is_queued_for_deletion() or is_queued_for_deletion():
				continue
			var shielded: bool = _wave_shielded(target)
			var section_center: Vector2 = previous_position + section.get_center().rotated(
				global_rotation
			)
			var impact: Vector2 = section_center + displacement * float(contact_times.get(target, 1.0))
			if target.name == "TankShield":
				if shielded:
					target.get_parent().call("intercept_shield_projectile", self, impact)
					_absorb_wave_section(index, impact)
					break
				continue
			if shielded and target.has_method("shield_blocks_at"):
				shielded = target.shield_blocks_at(impact)
			if target.has_method("shield_blocks_at") or target.has_method("is_energy_bubble_active"):
				target.call("intercept_projectile", self, impact)
			else:
				target.call("intercept_projectile", self)
			if shielded:
				_absorb_wave_section(index, impact)
				break
	previous_position = current_position


## Return whether the entire projectile is beyond the viewport cleanup margin.
func is_outside_playfield() -> bool:
	return ProjectileBounds.is_outside(self, cleanup_radius)

# Area2D enter events can miss a fast projectile that crosses an entire
# tank in one physics step. Sweep its travel segment against enemy areas
# as a fallback; the tank handles its own shield/hull precedence.
## Remove offscreen shots, dissolve expired gun and wave shots, and sweep the previous-to-current
## segment to catch missed fast collisions, update position history and damage enemies.
func _physics_process(_delta: float) -> void:
	if is_queued_for_deletion() or dissipating:
		return
	if is_outside_playfield():
		queue_free()
		return
	if global_position.distance_to(launch_position) >= travel_limit:
		if weapon_mode in [Modecontrol.PRIMARY1, Modecontrol.PRIMARY2]:
			_begin_range_fizzle()
		else:
			queue_free()
		return
	var current_position: Vector2 = global_position
	if weapon_mode == Modecontrol.PRIMARY2:
		_sweep_wave(current_position)
		return
	if (previous_position.distance_squared_to(current_position) < 0.01
		or (get_tree().get_node_count_in_group("enemy_tanks") == 0
			and get_tree().get_node_count_in_group("energy_bubbles") == 0
			and get_tree().get_node_count_in_group("enemy_bosses") == 0)):
		previous_position = current_position
		return
	var excluded: Array[RID] = [get_rid()]
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for i: int in 8:
		var ray: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			previous_position, current_position, TANK_SWEEP_MASK, excluded
		)
		ray.collide_with_areas = true
		ray.collide_with_bodies = false
		ray.hit_from_inside = true
		var contact: Dictionary = space.intersect_ray(ray)
		if contact.is_empty():
			break
		var hit_area: Area2D = contact["collider"] as Area2D
		if hit_area == null:
			break
		# The shield sensor uses its own layer and larger shape. Route a ray
		# hitting either that sensor or the hull to the same tank handler.
		var target: Area2D = hit_area
		if hit_area.name == "TankShield":
			target = hit_area.get_parent() as Area2D
			# A deferred disable can leave a suppressed shield in the physics query briefly.
			# Skip that sensor, not the hull behind it.
			if target == null or not target.call("is_tank_shield_active"):
				excluded.append(hit_area.get_rid())
				continue
		if target != null and target.has_method("intercept_projectile") and (
			target.is_in_group("enemy_tanks") or target.is_in_group("enemy_bosses")
			or (target.has_method("is_energy_bubble_active")
				and target.is_energy_bubble_active())
		):
			if hit_area.name == "TankShield":
				target.call("intercept_shield_projectile", self, contact["position"])
			else:
				target.call("intercept_projectile", self, contact["position"])
			if is_queued_for_deletion():
				break
		excluded.append(hit_area.get_rid())
	previous_position = current_position

## Emit detached shield impact art and positional audio at a registered contact point.
## Supply the outward shield normal and break state when known; older one-argument calls
## use the opposite travel direction. The effect cannot alter projectile pierce or damage.
func spawn_shield_impact(impact: Vector2, outward: Vector2 = Vector2.ZERO,
		breaking: bool = false) -> void:
	if not is_inside_tree():
		return
	var direction: Vector2 = outward
	if direction.is_zero_approx():
		direction = -linear_velocity.normalized()
	if direction.is_zero_approx():
		direction = Vector2.DOWN.rotated(global_rotation)
	Impact.spawn(get_parent(), impact, direction, Impact.PIXEL_BLUE, damage, true, breaking)
	Signalbus.combat_sound.emit(&"shield_break" if breaking else &"shield_impact", impact, null)


## Emit directional blue debris and positional audio on a registered standard hull contact.
## The cosmetic node survives a spent shot without changing its remaining pierce.
func spawn_hull_impact(impact: Vector2) -> void:
	if not is_inside_tree():
		return
	Signalbus.combat_sound.emit(&"penetration" if pierce > 0 else &"impact", impact, null)
	if weapon_mode != Modecontrol.PRIMARY1:
		return
	var heading: Vector2 = linear_velocity.normalized()
	if heading.is_zero_approx():
		heading = Vector2.UP.rotated(global_rotation)
	Impact.spawn(get_parent(), impact, heading, Impact.PIXEL_BLUE, damage, false)


## Stop the expired shot's movement, damage and threat tracking immediately.
## Dissolve the gun sprite or surviving wave strips into palette-matched pixels.
func _begin_range_fizzle() -> void:
	dissipating = true
	remove_from_group("player_projectiles")
	global_position = launch_position + launch_position.direction_to(global_position) * travel_limit
	linear_velocity = Vector2.ZERO
	set_deferred("freeze", true)
	set_deferred("collision_layer", 0)
	$CollisionShape2D.set_deferred("disabled", true)
	set_physics_process(false)
	if weapon_mode == Modecontrol.PRIMARY2:
		_fizzle_wave()
		return
	var skin: AnimatedSprite2D = $Skin
	var effect: WavePixelTrail = WavePixelTrail.new()
	effect.name = "RangeFizzlePixels"
	effect.lifetime = FIZZLE_SECONDS
	add_child(effect)
	effect.burst(global_position)
	range_fizzle_tween = create_tween().set_parallel(true)
	var dissolve: Tween = range_fizzle_tween
	dissolve.tween_property(skin, "modulate:a", 0.0, FIZZLE_SECONDS)
	dissolve.tween_property(skin, "scale", skin.scale * 0.15, FIZZLE_SECONDS)
	dissolve.tween_property(projectile_glow, "modulate:a", 0.0, FIZZLE_SECONDS)
	dissolve.tween_property(projectile_glow, "scale",
		projectile_glow.scale * 0.15, FIZZLE_SECONDS)
	dissolve.chain().tween_callback(queue_free)

## Fade intact artwork or surviving cut strips and retain the full-width pixel wake.
## Damage, motion and threat tracking have already been disabled by range expiration.
func _fizzle_wave() -> void:
	wave_trail.emitting = false
	for index: int in wave_sections.size():
		if wave_live[index]:
			wave_trail.burst(to_global(wave_sections[index].get_center()))
	range_fizzle_tween = create_tween().set_parallel(true)
	var dissolve: Tween = range_fizzle_tween
	dissolve.tween_property(self, "self_modulate:a", 0.0, FIZZLE_SECONDS)
	dissolve.tween_property($Skin, "modulate:a", 0.0, FIZZLE_SECONDS)
	dissolve.tween_property(projectile_glow, "modulate:a", 0.0, FIZZLE_SECONDS)
	dissolve.chain().tween_interval(maxf(0.0, wave_trail.lifetime - FIZZLE_SECONDS))
	dissolve.tween_callback(queue_free)


## Record a unique in-range target hit and consume one pierce; reject expired or repeated hits.
func register_hit(target: Node2D) -> bool:
	if is_queued_for_deletion() or dissipating or pierce <= 0:
		return false
	if (weapon_mode in [Modecontrol.PRIMARY1, Modecontrol.PRIMARY2]
		and global_position.distance_to(launch_position) >= travel_limit):
		return false
	var target_id: int = target.get_instance_id()
	if hit_targets.has(target_id):
		return false
	hit_targets[target_id] = true
	pierce -= 1
	if pierce <= 0:
		queue_free()
	return true
