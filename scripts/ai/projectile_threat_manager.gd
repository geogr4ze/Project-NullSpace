extends Node

# One central physics pass predicts collisions from real player projectiles.
# Enemies don't dodge the player's facing direction or Fire input alone.
const ProjectileScript = preload("res://scripts/player_projectile.gd")
const TacticsScript = preload("res://scripts/ai/enemy_tactics.gd")
const TIME_TO_IMPACT_LIMIT: float = 0.70
const COLLISION_SAFETY_MARGIN: float = 14.0
const GRID_SIZE: float = 48.0
const BOUND_EPSILON: float = 0.001

# Immutable per-pass geometry: matches TacticsScript.collision_half_width, but
# avoids transform, shape and node lookups for every enemy/projectile pair.
class HitboxSample:
	var center: Vector2
	var axis_x: Vector2
	var axis_y: Vector2
	var half_x: float = 0.0
	var half_y: float = 0.0
	var circle_width: float = 0.0
	var max_width: float = 0.0

	## Snapshot the world-space collider transform and authored dimensions.
	## Unsupported or missing shapes retain the original zero-width behavior.
	func _init(hitbox: CollisionShape2D) -> void:
		var transform: Transform2D = hitbox.global_transform
		center = transform.origin
		axis_x = transform.x
		axis_y = transform.y
		var shape: Shape2D = hitbox.shape
		if shape is RectangleShape2D:
			half_x = shape.size.x * 0.5
			half_y = shape.size.y * 0.5
		elif shape is CapsuleShape2D:
			half_x = shape.radius
			half_y = shape.height * 0.5
		elif shape is CircleShape2D:
			circle_width = shape.radius * maxf(axis_x.length(), axis_y.length())
		# Upper bound on the projected width in ANY direction; safe for early rejection.
		var x_extent: Vector2 = axis_x * half_x
		var y_extent: Vector2 = axis_y * half_y
		max_width = circle_width + maxf((x_extent + y_extent).length(),
			(x_extent - y_extent).length())

	## Return the same projected half-width as the original predictor for a unit normal.
	func projected_half_width(normal: Vector2) -> float:
		return circle_width + absf(normal.dot(axis_x)) * half_x + absf(normal.dot(axis_y)) * half_y


class ProjectileSample:
	var mode: int
	var velocity: Vector2
	var hit_targets: Dictionary
	var geometry: HitboxSample

	## Snapshot a live projectile and shape for this single non-yielding physics pass.
	## The hit registry is read-only and can be shared without copying.
	func _init(projectile: ProjectileScript, hitbox: CollisionShape2D) -> void:
		mode = projectile.weapon_mode
		velocity = projectile.linear_velocity
		hit_targets = projectile.hit_targets
		geometry = HitboxSample.new(hitbox)


class TargetSample:
	var enemy: EnemyShip
	var geometry: HitboxSample
	var cell: Vector2i

	## Snapshot the original target collider and its grid cell for this physics pass.
	func _init(ship: EnemyShip, hitbox: CollisionShape2D) -> void:
		enemy = ship
		geometry = HitboxSample.new(hitbox)
		cell = Vector2i((geometry.center / GRID_SIZE).floor())


## Cache live projectile and target geometry; group targets into occupied grid cells.
## Stunned ships receive zero dodge. The conservative grid only eliminates impossible
## pairs, and each cell retains projectile group order for deterministic tie-breaking.
func _physics_process(_delta: float) -> void:
	var shots: Array[ProjectileSample] = _sample_projectiles()
	var targets: Array[TargetSample] = []
	var cells: Dictionary[Vector2i, Array] = {}
	var max_target_width: float = 0.0
	var max_target_motion: Vector2 = Vector2.ZERO
	for node: Node in get_tree().get_nodes_in_group("enemy_ai"):
		var enemy: EnemyShip = node as EnemyShip
		if enemy == null or not is_instance_valid(enemy):
			continue
		if enemy.is_queued_for_deletion() or not enemy.alive:
			continue
		if enemy.is_stunned() or shots.is_empty():
			enemy.incoming_dodge = Vector2.ZERO
			continue
		var hitbox: CollisionShape2D = enemy.get_node_or_null("CollisionShape2D")
		if hitbox == null:
			enemy.incoming_dodge = Vector2.ZERO
			continue
		if enemy.is_tank_shield_active():
			var shield: CollisionShape2D = enemy.get_node_or_null("TankShield/ShieldCollision")
			if shield != null:
				hitbox = shield
		var target: TargetSample = TargetSample.new(enemy, hitbox)
		targets.append(target)
		cells[target.cell] = []
		max_target_width = maxf(max_target_width, target.geometry.max_width)
		max_target_motion = max_target_motion.max(enemy.motion_velocity.abs())
	_index_shots(shots, cells, max_target_width, max_target_motion * TIME_TO_IMPACT_LIMIT)
	for target: TargetSample in targets:
		target.enemy.incoming_dodge = _find_incoming_threat(target, cells[target.cell])


## Append each shot to occupied cells that its swept path could possibly threaten.
## Expand by the maximum target width and potential displacement in each axis, so
## moving targets, long laser projectiles and arbitrarily rotated shapes are safe.
## Visit only occupied cells, never the infinite world or a large empty bounding box.
func _index_shots(
	shots: Array[ProjectileSample], cells: Dictionary[Vector2i, Array],
	max_target_width: float, max_target_displacement: Vector2
) -> void:
	var occupied: Array[Vector2i] = cells.keys()
	for shot: ProjectileSample in shots:
		var start: Vector2 = shot.geometry.center
		var finish: Vector2 = start + shot.velocity * TIME_TO_IMPACT_LIMIT
		var radius: float = (shot.geometry.max_width + max_target_width
			+ COLLISION_SAFETY_MARGIN + BOUND_EPSILON)
		var padding: Vector2 = Vector2.ONE * radius + max_target_displacement
		var low: Vector2i = Vector2i(((start.min(finish) - padding) / GRID_SIZE).floor())
		var high: Vector2i = Vector2i(((start.max(finish) + padding) / GRID_SIZE).floor())
		var area: int = (high.x - low.x + 1) * (high.y - low.y + 1)
		if area < occupied.size():
			for x: int in range(low.x, high.x + 1):
				for y: int in range(low.y, high.y + 1):
					var cell: Vector2i = Vector2i(x, y)
					if cells.has(cell):
						cells[cell].append(shot)
		else:
			for cell: Vector2i in occupied:
				if cell.x >= low.x and cell.x <= high.x and cell.y >= low.y and cell.y <= high.y:
					cells[cell].append(shot)


## Return snapshots for live player shots with usable hitboxes, in original group order.
## Excluding queued projectiles retains the original predictor's eligibility rules.
func _sample_projectiles() -> Array[ProjectileSample]:
	var samples: Array[ProjectileSample] = []
	for node: Node in get_tree().get_nodes_in_group("player_projectiles"):
		var projectile: ProjectileScript = node as ProjectileScript
		if projectile == null or not is_instance_valid(projectile) or projectile.is_queued_for_deletion():
			continue
		var hitbox: CollisionShape2D = projectile.get_node_or_null("CollisionShape2D")
		if hitbox != null and hitbox.shape != null:
			samples.append(ProjectileSample.new(projectile, hitbox))
	return samples


## Return the strongest original dodge for this enemy against the cached projectile samples.
## Reject impossible closest approaches before computing exact directional hitbox widths.
## Preserves mode filtering, tie order, time horizon, shield targeting and evasion math.
func _find_incoming_threat(sample: TargetSample, shots: Array) -> Vector2:
	var enemy: EnemyShip = sample.enemy
	var target: HitboxSample = sample.geometry
	var tank: bool = enemy.type == Wavecontrol.ENEMY4
	var enemy_velocity: Vector2 = enemy.motion_velocity
	var preferred_side: float = enemy.strafe_direction
	var enemy_id: int = enemy.get_instance_id()
	var strongest: Vector2 = Vector2.ZERO
	var strongest_squared: float = 0.0
	var target_center: Vector2 = target.center
	var target_bound: float = target.max_width + COLLISION_SAFETY_MARGIN + BOUND_EPSILON
	for shot: ProjectileSample in shots:
		# Same captured-mode filter as TacticsScript.can_evade_weapon.
		if tank and shot.mode != Modecontrol.PRIMARY3:
			continue
		var geometry: HitboxSample = shot.geometry
		var relative_velocity: Vector2 = shot.velocity - enemy_velocity
		var speed_squared: float = relative_velocity.length_squared()
		if speed_squared < 1.0:
			continue
		var offset: Vector2 = target_center - geometry.center
		var closest_time: float = offset.dot(relative_velocity) / speed_squared
		if closest_time < 0.0 or closest_time > TIME_TO_IMPACT_LIMIT:
			continue
		var miss: Vector2 = offset - relative_velocity * closest_time
		var max_distance: float = target_bound + geometry.max_width
		# Conservative rejection only: verify survivors with the exact original projection.
		if miss.length_squared() > max_distance * max_distance or shot.hit_targets.has(enemy_id):
			continue
		var normal: Vector2 = Vector2(-relative_velocity.y, relative_velocity.x) / sqrt(speed_squared)
		var safe_distance: float = (geometry.projected_half_width(normal)
			+ target.projected_half_width(normal) + COLLISION_SAFETY_MARGIN)
		var evasion: Vector2 = TacticsScript.evasion_from_approach(
			closest_time, miss, normal, safe_distance, TIME_TO_IMPACT_LIMIT, preferred_side
		)
		var magnitude_squared: float = evasion.length_squared()
		if magnitude_squared > strongest_squared:
			strongest_squared = magnitude_squared
			strongest = evasion
	return strongest
