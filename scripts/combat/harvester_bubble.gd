extends Area2D

const RADIUS: float = 25.0
const MAX_HEALTH: int = 10
const Projectile = preload("res://scripts/bullet.gd")
const Pixels = preload("res://scripts/visuals/harvester_pixels.gd")

var health: int = MAX_HEALTH
var active: bool = true

## Add an independently damageable shield sensor around the captured pickup.
func _ready() -> void:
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
	health -= projectile.damage
	if projectile.weapon_mode == Modecontrol.DEFAULT:
		projectile.spawn_shield_impact(global_position if impact == Vector2.INF else impact)
		projectile.queue_free()
	if health <= 0:
		get_parent().release_harvest(true)

## Route ordinary projectile overlaps through the same swept-hit handler.
func _on_body_entered(body: Node2D) -> void:
	if body is Projectile:
		intercept_projectile(body)

## Render a pixelated, translucent tank-style shield without changing its circular collider.
func _draw() -> void:
	Pixels.draw_disk(self, Vector2.ZERO, RADIUS, 2.5,
		Color(Pixels.SHIELD_LIGHT, 0.25), Color(Pixels.SHIELD_DARK, 0.85))
