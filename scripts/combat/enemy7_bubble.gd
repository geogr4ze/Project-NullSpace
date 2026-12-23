extends Area2D


const RADIUS: float = 25.0
const MAX_HEALTH: int = 10
const Projectile = preload("res://scripts/player_projectile.gd")
const Pixels = preload("res://scripts/visuals/enemy7_pixels.gd")
const HealthBarMotion = preload("res://scripts/visuals/health_bar_motion.gd")
const LaserFeedback = preload("res://scripts/visuals/primary3_contact.gd")
const ReleaseVisual = preload("res://scripts/visuals/enemy7_bubble_release.gd")
const FORM_SECONDS: float = 0.20
const GRID: float = 2.5
const RIM_SEGMENTS: int = 40

var formation_elapsed: float = 0.0
var displayed_health: float = 1.0
var health: int = MAX_HEALTH
var active: bool = true
var laser_contact: LaserFeedback

## Add the full-size shield sensor immediately; the wrapping art forms separately.
func _ready() -> void:
	# Keep the shield pixels and HP indicator upright even if the pickup was spinning.
	global_rotation = 0.0
	collision_layer = 1 << 9
	collision_mask = 1 << 2
	var collider: CollisionShape2D = CollisionShape2D.new()
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = RADIUS
	collider.shape = circle
	add_child(collider)
	add_to_group("energy_bubbles")
	body_entered.connect(_on_body_entered)

## Return whether this bubble can still intercept a projectile.
func is_energy_bubble_active() -> bool:
	return active and not is_queued_for_deletion()

## Deduplicate a projectile hit; any weapon can break the bubble.
## Releasing the pickup never grants energy directly to either ship.
func intercept_projectile(projectile: Projectile, impact: Vector2 = Vector2.INF) -> void:
	if not is_energy_bubble_active() or not projectile.register_hit(self):
		return
	health = maxi(0, health - projectile.damage)
	queue_redraw()
	var point: Vector2 = projectile.global_position if impact == Vector2.INF else impact
	var outward: Vector2 = global_position.direction_to(point)
	if outward.is_zero_approx():
		outward = -projectile.linear_velocity.normalized()
	if projectile.weapon_mode == Modecontrol.PRIMARY3 and health > 0:
		if not is_instance_valid(laser_contact):
			laser_contact = LaserFeedback.new()
			add_child(laser_contact)
		if impact == Vector2.INF:
			point = global_position - projectile.linear_velocity.normalized() * RADIUS
		laser_contact.strike(point, projectile.linear_velocity, true)
	else:
		projectile.spawn_shield_impact(point, outward, health == 0)
	if projectile.weapon_mode == Modecontrol.PRIMARY1:
		projectile.queue_free()
	if health <= 0:
		get_parent().release_harvest(true)

## Route ordinary projectile overlaps through the same swept-hit handler.
func _on_body_entered(body: Node2D) -> void:
	if body is Projectile:
		intercept_projectile(body)

## Animate the shield assembly and visible damage fraction without changing collision.
func _process(delta: float) -> void:
	if not active:
		return
	global_rotation = 0.0
	var previous: float = formation_elapsed
	var previous_health: float = displayed_health
	formation_elapsed = minf(FORM_SECONDS, formation_elapsed + maxf(delta, 0.0))
	displayed_health = HealthBarMotion.advance(displayed_health, health, MAX_HEALTH, delta)
	if formation_elapsed != previous or not is_equal_approx(displayed_health, previous_health):
		queue_redraw()


## Immediately deactivate and hide the damageable bubble, then defer its independent exit art.
## Broken bubbles scatter; absorption and interruptions retract. Further hits are ignored.
func finish(broken: bool) -> void:
	if not active:
		return
	active = false
	hide()
	set_process(false)
	if is_instance_valid(get_parent()) and is_instance_valid(get_parent().get_parent()):
		var host: Node = get_parent().get_parent()
		_spawn_release_visual.call_deferred(host, global_position, broken)
	queue_free()


## Create the cosmetic effect under a still-live combat scene, outside pickup ownership.
## Deferred creation avoids adding children while the scene is releasing an enemy or pickup.
func _spawn_release_visual(host: Node, world_center: Vector2, broken: bool) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree() or host.is_queued_for_deletion():
		return
	var effect: ReleaseVisual = ReleaseVisual.new()
	host.add_child(effect)
	effect.begin(world_center, RADIUS, broken)


## Draw a compact, theme-matched health indicator below a damaged pickup shield.
## Its fill shows the smoothed fraction, while the actual shield HP remains immediate.
func _draw_health_bar() -> void:
	var background: Rect2 = Rect2(-18.0, RADIUS + 7.0, 36.0, 5.0)
	draw_rect(background, Color(Pixels.SHIELD_DARK, 0.90))
	var interior: Rect2 = background.grow(-1.0)
	draw_rect(interior, Color8(23, 15, 35, 235))
	interior.size.x *= displayed_health
	draw_rect(interior, Color(Pixels.SHIELD_LIGHT, 0.95))


## Render the tank-style shield. Its faint full-radius boundary is readable at capture;
## opposite streams of pixels join around the pickup before settling into the normal rim.
func _draw() -> void:
	if not active:
		return
	var progress: float = smoothstep(0.0, FORM_SECONDS, formation_elapsed)
	Pixels.draw_disk(self, Vector2.ZERO, RADIUS, GRID,
		Color(Pixels.SHIELD_LIGHT, 0.25 * progress),
		Color(Pixels.SHIELD_DARK, lerpf(0.20, 0.85, progress)))
	if progress < 1.0:
		var revealed: int = ceili(progress * RIM_SEGMENTS)
		for index: int in revealed:
			var step: float = float(index >> 1) / (float(RIM_SEGMENTS) * 0.5)
			var angle: float = -PI * 0.5 + PI * step * (-1.0 if index % 2 else 1.0)
			var point: Vector2 = Vector2.from_angle(angle) * (RADIUS - GRID)
			var snapped_point: Vector2 = point.snapped(Vector2.ONE * GRID)
			draw_rect(Rect2(snapped_point - Vector2.ONE * GRID * 0.5, Vector2.ONE * GRID),
				Color(Pixels.SHIELD_LIGHT, 0.92 - 0.4 * progress))
	if health < MAX_HEALTH:
		_draw_health_bar()
