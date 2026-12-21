extends RigidBody2D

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
## Emit a single enemy bullet hit when contacting the player, then queue deletion.
## Detach the non-colliding wake so already emitted pixels can finish fading.
func _on_area_2d_body_entered(body: Node2D) -> void:
	if body is PlayerShipScript and hit:
		hit = false
		trail.emitting = false
		trail.free_after_burst = true
		trail.reparent(get_parent(), true)
		var shield_before: int = body.shield if body.shield_act else 0
		Signalbus.enemy_bullet_hit.emit()
		if body.shield_act and body.shield > 0 and body.shield < shield_before:
			_spawn_shield_impact(body)
		queue_free()

## Attach a brief purple surface splash to the arena, independent of the deleted projectile.
## The collision point and outward shield normal determine the scatter direction.
func _spawn_shield_impact(body: Node2D) -> void:
	var normal: Vector2 = body.global_position.direction_to(global_position)
	if normal.is_zero_approx():
		normal = -linear_velocity.normalized()
	if normal.is_zero_approx():
		normal = Vector2.UP
	var splash: WavePixelTrail = WavePixelTrail.new()
	splash.name = "RailgunShieldImpact"
	splash.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	splash.pixel_tint = trail.pixel_tint
	splash.lifetime = 0.32
	splash.free_after_burst = true
	get_parent().add_child(splash)
	splash.surface_burst(global_position, normal)
