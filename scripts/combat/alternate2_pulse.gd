extends Node2D

const Ability = preload("res://scripts/combat/secondary_ability.gd")
const LIFETIME: float = 0.3
const EXPANSION_FRACTION: float = 0.65
var elapsed: float = 0.0
var pulse_radius: float = Ability.PULSE_RADIUS

## Set the world-space origin before entering the tree; the pulse does not follow the player.
func configure(origin: Vector2) -> void:
	top_level = true
	position = origin
	z_index = 0

## Apply one outward impulse and a distance/size-scaled stun to living enemies without damage.
func _ready() -> void:
	pulse_radius = Ability.PULSE_RADIUS * Shopcontrol.increase("alternate2_radius", 0.1)
	for enemy: Node in get_tree().get_nodes_in_group("enemy_ai"):
		if enemy is Node2D and enemy.has_method("apply_repulsion"):
			var distance: float = global_position.distance_to(enemy.global_position)
			if distance <= pulse_radius:
				enemy.call("apply_repulsion", global_position,
					Ability.PULSE_SPEED * Shopcontrol.increase("alternate2_force", 0.1))
				if enemy.has_method("apply_stun"):
					var duration: float = Ability.pulse_stun_duration(
						distance * Ability.PULSE_RADIUS / pulse_radius
					) * Shopcontrol.increase("alternate2_duration", 0.1)
					if enemy.has_method("pulse_stun_multiplier"):
						duration *= float(enemy.call("pulse_stun_multiplier"))
					enemy.call("apply_stun", duration)

## Animate the expanding visual ring using elapsed render time, then remove it.
func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= LIFETIME:
		queue_free()
	else:
		queue_redraw()

## Return the visual radius at normalized lifetime progress, reaching the real pulse range
## before the fade completes so the expanded field edge is clearly visible.
static func radius_at(progress: float) -> float:
	return lerpf(20.0, Ability.PULSE_RADIUS, clampf(progress / EXPANSION_FRACTION, 0.0, 1.0))

## Draw a quickly fading blue ring matching the existing projectile palette.
func _draw() -> void:
	var progress: float = clampf(elapsed / LIFETIME, 0.0, 1.0)
	var radius: float = lerpf(20.0, pulse_radius,
		clampf(progress / EXPANSION_FRACTION, 0.0, 1.0))
	draw_arc(
		Vector2.ZERO, radius, 0.0, TAU, 64,
		Color(0.0, 0.45, 1.0, 0.65 * (1.0 - progress)), 2.0, true
	)
