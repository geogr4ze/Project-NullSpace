extends RigidBody2D

var attacker: Dictionary = {}

const PlayerShipScript = preload("res://scripts/player.gd")
const ProjectileBounds = preload("res://scripts/combat/projectile_bounds.gd")
const WavePixelTrail = preload("res://scripts/visuals/wave_pixel_trail.gd")
const GLOW_PERIOD: float = 0.24
const GLOW_ALPHA_MIN: float = 0.17
const GLOW_ALPHA_MAX: float = 0.36
const TRAIL_DRIFT_MAX: float = 26.0

@onready var glow: Sprite2D = $RailgunGlow
@onready var trail: WavePixelTrail = $RailgunTrail
var glow_elapsed: float = 0.0

var hit: bool = true

# Keep the entire railgun sprite on screen until it has actually cleared it.
var cleanup_radius: float = 32.0

## Initialize restrained purple glow and a world-space pixel wake; include it in cleanup bounds.
func _ready() -> void:
	var sprite: Sprite2D = $Sprite2D
	cleanup_radius = maxf(cleanup_radius, ProjectileBounds.rect_radius(
		sprite.transform, sprite.get_rect()
	))
	cleanup_radius = maxf(cleanup_radius, ProjectileBounds.rect_radius(
		glow.transform, glow.get_rect()
	))
	var wake_radius: float = trail.position.length() + trail.emission_rect_extents.length()
	wake_radius += (linear_velocity.length() + TRAIL_DRIFT_MAX) * trail.lifetime + 5.0
	cleanup_radius = maxf(cleanup_radius, wake_radius)
	trail.start_emitting()
	_update_glow(0.0)


## Advance only cosmetic glow intensity; the original sprite, hitbox and motion stay unchanged.
func _process(delta: float) -> void:
	_update_glow(delta)


## Update the cyclic glow alpha in real elapsed time while preserving a subtle upper limit.
func _update_glow(delta: float) -> void:
	glow_elapsed = fposmod(glow_elapsed + delta, GLOW_PERIOD)
	var pulse: float = 0.5 - 0.5 * cos(TAU * glow_elapsed / GLOW_PERIOD)
	glow.self_modulate.a = lerpf(GLOW_ALPHA_MIN, GLOW_ALPHA_MAX, pulse)

## Return whether this projectile is beyond the viewport cleanup margin.
func is_outside_playfield() -> bool:
	return ProjectileBounds.is_outside(self, cleanup_radius)

## Queue the projectile for deletion once outside the playfield.
func _physics_process(_delta: float) -> void:
	if is_outside_playfield():
		queue_free()

# Player detection
## Deal a single railgun hit. An active shield absorbs the projectile even when broken;
## an exposed hull lets it continue along its unchanged trajectory without hitting twice.
func _on_area_2d_body_entered(body: Node2D) -> void:
	if not body is PlayerShipScript or not hit or body.death:
		return
	hit = false
	var absorbed: bool = body.shield_act and body.shield > 0
	var heading: Vector2 = linear_velocity.normalized()
	if heading.is_zero_approx():
		heading = Vector2.UP.rotated(global_rotation)
	Signalbus.emit_contact(Signalbus.enemy_bullet_hit, global_position, heading, attacker)
	if absorbed:
		trail.emitting = false
		trail.free_after_burst = true
		trail.reparent(get_parent(), true)
		queue_free()
