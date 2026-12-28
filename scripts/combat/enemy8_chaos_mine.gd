extends Node2D

const FAN_ANGLE: float = deg_to_rad(75.0)
const WARNING_SECONDS: float = 2.0
const DRIFT_SECONDS: float = 1.1
const FIRE_SECONDS: float = 2.0
const BULLET_COUNT: int = 200
const BULLET_SPEED: float = 520.0
const BULLET_LIFETIME: float = 4.5
const BULLET_RADIUS: float = 3.0
const LAUNCH_SPEED: float = 240.0
var player: Node2D
var attacker: Dictionary
var velocity: Vector2
var elapsed: float = 0.0
var heading: float = 0.0
var warned: bool = false
var firing: bool = false
var emitted: int = 0
var bullets: PackedVector2Array = PackedVector2Array()
var directions: PackedVector2Array = PackedVector2Array()
var ages: PackedFloat32Array = PackedFloat32Array()

## Configure the autonomous mine before adding it to the arena.
## The launch vector determines drift only; the warning direction is independently randomized.
func configure(origin: Vector2, launch: Vector2, target: Node2D, identity: Dictionary) -> void:
	position = origin
	velocity = launch.normalized() * LAUNCH_SPEED
	player = target
	attacker = identity
	heading = randf_range(-PI, PI)

## Register for arena cleanup and use world-space bullet coordinates.
func _ready() -> void:
	top_level = true
	z_index = 3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_to_group("enemy8_chaos")

## Advance drift, locked warning, and a bounded 200-shot radial fan using one batched node.
## Every bullet has its own position, direction and lifetime; no per-bullet rigid bodies.
func _physics_process(delta: float) -> void:
	elapsed += delta
	if elapsed <= DRIFT_SECONDS:
		global_position += velocity * delta
		velocity = velocity.move_toward(Vector2.ZERO, LAUNCH_SPEED / DRIFT_SECONDS * delta)
	elif not warned:
		warned = true
		Signalbus.combat_sound.emit(&"enemy8_warning", global_position, self)
	var fire_start: float = DRIFT_SECONDS + WARNING_SECONDS
	if elapsed >= fire_start:
		if not firing:
			firing = true
			Signalbus.combat_sound.emit(&"enemy8_barrage", global_position, self)
		var target_count: int = mini(BULLET_COUNT,
			floori(clampf((elapsed - fire_start) / FIRE_SECONDS, 0.0, 1.0) * BULLET_COUNT))
		while emitted < target_count:
			_emit_bullet()
	_advance_bullets(delta)
	queue_redraw()
	if emitted == BULLET_COUNT and bullets.is_empty():
		queue_free()

## Sweep twenty ten-shot rows across the exact locked 75-degree fan.
func _emit_bullet() -> void:
	var lane: int = emitted % 10
	var row: int = floori(float(emitted) / 10.0)
	var fraction: float = float(lane) / 9.0
	if lane > 0 and lane < 9:
		fraction += (float(row % 5) / 4.0 - 0.5) * 0.09
	if row % 2 == 1:
		fraction = 1.0 - fraction
	var angle: float = heading + lerpf(-FAN_ANGLE * 0.5, FAN_ANGLE * 0.5, fraction)
	var direction: Vector2 = Vector2.from_angle(angle)
	bullets.append(global_position + direction * 10.0)
	directions.append(direction)
	ages.append(0.0)
	emitted += 1

## Integrate each live bullet, sweep near-player contacts, and remove expired/offscreen bullets.
func _advance_bullets(delta: float) -> void:
	var view: Rect2 = get_viewport_rect().grow(25.0)
	for index: int in range(bullets.size() - 1, -1, -1):
		var previous: Vector2 = bullets[index]
		var next: Vector2 = previous + directions[index] * BULLET_SPEED * delta
		ages[index] += delta
		var hit: bool = false
		if is_instance_valid(player) and not player.death:
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
				player.global_position, previous, next)
			if closest.distance_to(player.global_position) <= 28.0:
				var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
					previous, next, 1)
				query.hit_from_inside = true
				var contact: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
				if contact.get("collider") == player:
					player.damage_taken(player.CHAOS_SHOT, closest, directions[index], attacker)
					hit = true
		if hit or ages[index] >= BULLET_LIFETIME or not view.has_point(next):
			bullets.remove_at(index)
			directions.remove_at(index)
			ages.remove_at(index)
		else:
			bullets[index] = next

## Render the small violet mine, exact fan warning and all physical projectiles in one draw list.
func _draw() -> void:
	if emitted < BULLET_COUNT:
		draw_rect(Rect2(-18, -18, 36, 36), Color("#282034"))
		draw_rect(Rect2(-12, -12, 24, 24), Color("#6909e8"))
		draw_rect(Rect2(-6, -6, 12, 12), Color("#d7b6ff"))
	if warned and not firing:
		var reach: float = get_viewport_rect().size.length()
		var points: PackedVector2Array = PackedVector2Array([Vector2.ZERO])
		for index: int in 17:
			var angle: float = heading - FAN_ANGLE * 0.5 + FAN_ANGLE * float(index) / 16.0
			points.append(Vector2.from_angle(angle) * reach)
		draw_colored_polygon(points, Color(0.65, 0.25, 1.0, 0.09))
		var tint: Color = Color(0.8, 0.5, 1.0, 0.65)
		draw_line(Vector2.ZERO, points[1], tint, 3.0)
		draw_line(Vector2.ZERO, points[-1], tint, 3.0)
		draw_line(Vector2.ZERO, Vector2.from_angle(heading) * 85.0, tint, 3.0)
	for index: int in bullets.size():
		var center: Vector2 = to_local(bullets[index])
		draw_rect(Rect2(center - Vector2.ONE * BULLET_RADIUS, Vector2.ONE * BULLET_RADIUS * 2.0),
			Color("#b56aff"))
		draw_rect(Rect2(center - Vector2.ONE, Vector2.ONE * 2.0), Color("#f1dfff"))
