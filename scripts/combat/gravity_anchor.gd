extends Node2D

const Ability = preload("res://scripts/combat/secondary_ability.gd")
const FIELD_COLOR: Color = Color8(76, 142, 255)

var destination: Vector2
var deployed: bool = false
var remaining: float = Ability.ANCHOR_DURATION

## Configure the world-space launch and landing positions before entering the arena.
func configure(origin: Vector2, target: Vector2) -> void:
	top_level = true
	position = origin
	destination = target
	z_index = 0

## Fly to the landing point, then apply resistance-aware attraction for four seconds.
## delta is physics time; enemies outside the field or lacking the effect method are ignored.
func _physics_process(delta: float) -> void:
	if not deployed:
		global_position = global_position.move_toward(
			destination, Ability.ANCHOR_THROW_SPEED * delta
		)
		if global_position.is_equal_approx(destination):
			deployed = true
		queue_redraw()
		return
	remaining = maxf(0.0, remaining - delta)
	if is_zero_approx(remaining):
		queue_free()
		return
	for enemy: Node in get_tree().get_nodes_in_group("enemy_ai"):
		if enemy is Node2D and enemy.has_method("apply_gravity_pull"):
			if global_position.distance_squared_to(enemy.global_position) <= (
				Ability.ANCHOR_RADIUS * Ability.ANCHOR_RADIUS
			):
				enemy.call("apply_gravity_pull", global_position, Ability.ANCHOR_PULL_SPEED)
	queue_redraw()

## Draw a compact projectile in flight or a restrained blue field at the destination.
func _draw() -> void:
	if deployed:
		var alpha: float = minf(remaining / 0.35, 1.0)
		draw_circle(Vector2.ZERO, Ability.ANCHOR_RADIUS, Color(FIELD_COLOR, 0.045 * alpha))
		draw_arc(
			Vector2.ZERO, Ability.ANCHOR_RADIUS, 0.0, TAU, 64,
			Color(FIELD_COLOR, 0.42 * alpha), 1.5, true
		)
		draw_arc(
			Vector2.ZERO, Ability.ANCHOR_RADIUS * 0.58, 0.0, TAU, 48,
			Color(FIELD_COLOR, 0.18 * alpha), 1.0, true
		)
	var size: Vector2 = Vector2(12, 12)
	draw_rect(Rect2(-size * 0.5, size), Color8(8, 35, 80))
	draw_rect(Rect2(-size * 0.5, size), FIELD_COLOR, false, 2.0)
	draw_rect(Rect2(-Vector2(2, 2), Vector2(4, 4)), Color8(181, 213, 255))
