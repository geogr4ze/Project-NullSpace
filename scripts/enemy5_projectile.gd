extends RigidBody2D

var attacker: Dictionary = {}
var tank_shot: bool = false
const TANK_SHOT_TEXTURE = preload("res://assets/projectiles/primary1_projectile.png")
static var tank_shot_material: ShaderMaterial

const PlayerShipScript = preload("res://scripts/player.gd")
const ProjectileBounds = preload("res://scripts/combat/projectile_bounds.gd")
const WavePixelTrail = preload("res://scripts/visuals/primary2_trail.gd")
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

## Select the ordinary Tank projectile variant before the projectile joins the tree.
## Retains the enemy collision layer and existing sandbox cleanup behavior.
func configure_tank_shot() -> void:
	tank_shot = true


## Initialize restrained purple glow and a world-space pixel wake for the SPEAR,
## or the ordinary Ion Blaster artwork and smaller hitbox for the Tank variant.
func _ready() -> void:
	var sprite: Sprite2D = $Sprite2D
	if tank_shot:
		_configure_tank_visual(sprite)
	cleanup_radius = maxf(cleanup_radius, ProjectileBounds.rect_radius(
		sprite.transform, sprite.get_rect()
	))
	cleanup_radius = maxf(cleanup_radius, ProjectileBounds.rect_radius(
		glow.transform, glow.get_rect()
	))
	if not tank_shot:
		var wake_radius: float = trail.position.length() + trail.emission_rect_extents.length()
		wake_radius += (linear_velocity.length() + TRAIL_DRIFT_MAX) * trail.lifetime + 5.0
		cleanup_radius = maxf(cleanup_radius, wake_radius)
		trail.start_emitting()
		_update_glow(0.0)


## Match the player's Ion Blaster texture, offset, size and collision, with a purple
## pixel palette and restrained halo. A shared material avoids per-shot shader compilation.
func _configure_tank_visual(sprite: Sprite2D) -> void:
	sprite.texture = TANK_SHOT_TEXTURE
	sprite.scale = Vector2(0.12, 0.12)
	sprite.offset = Vector2(-16, -16)
	if tank_shot_material == null:
		var shader: Shader = Shader.new()
		shader.code = """
shader_type canvas_item;
void fragment() {
	COLOR.rgb = vec3(0.592, 0.278, 1.0);
}
"""
		tank_shot_material = ShaderMaterial.new()
		tank_shot_material.shader = shader
	sprite.material = tank_shot_material
	glow.position = Vector2.ZERO
	glow.scale = Vector2(0.48, 0.84)
	glow.self_modulate = Color(1.0, 1.0, 1.0, 0.32)
	trail.hide()
	trail.emitting = false
	var hitbox: CollisionShape2D = $Area2D/CollisionShape2D
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(4.0, 26.3289)
	hitbox.shape = shape
	hitbox.position = Vector2(0.0, -0.5)
	hitbox.scale = Vector2(1.0, 1.02549)


## Advance only cosmetic glow intensity; the original sprite, hitbox and motion stay unchanged.
func _process(delta: float) -> void:
	if not tank_shot:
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
## Deal one enemy projectile hit. Tank shots disappear on contact; SPEAR shots
## are absorbed by an active shield or continue through an exposed hull unchanged.
func _on_area_2d_body_entered(body: Node2D) -> void:
	if not body is PlayerShipScript or not hit or body.death:
		return
	hit = false
	var absorbed: bool = body.shield_act and body.shield > 0
	var heading: Vector2 = linear_velocity.normalized()
	if heading.is_zero_approx():
		heading = Vector2.UP.rotated(global_rotation)
	if tank_shot:
		body.damage_taken(body.TANK_SHOT, global_position, heading, attacker)
		queue_free()
		return
	Signalbus.emit_contact(Signalbus.enemy_bullet_hit, global_position, heading, attacker)
	if absorbed:
		trail.emitting = false
		trail.free_after_burst = true
		trail.reparent(get_parent(), true)
		queue_free()
