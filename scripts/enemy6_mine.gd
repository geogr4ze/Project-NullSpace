extends RigidBody2D

var attacker: Dictionary = {}

const PlayerShipScript = preload("res://scripts/player.gd")
const PlayerProjectileScript = preload("res://scripts/player_projectile.gd")
const ShipGlowScript = preload("res://scripts/visuals/ship_glow.gd")
const VoidExplosion = preload("res://scripts/visuals/enemy6_explosion.gd")
const HealthBarMotion = preload("res://scripts/visuals/health_bar_motion.gd")
const GRAVITY_RESPONSE: float = 6.0
const BLAST_HOLD_SECONDS: float = 1.0
const ENEMY_BLAST_DAMAGE: int = 2
var damaged_enemies: Dictionary[int, bool] = {}
const BLAST_COLLAPSE_SECONDS: float = 0.97
const BLAST_FADE_SECONDS: float = 0.4
const BLAST_END_SCALE: Vector2 = Vector2(0.001, 0.001)
@onready var mine_glow: ShipGlowScript = $GlowHalo
@onready var blast_collision: CollisionShape2D = $%ExplisionCollision

var blast_visual: VoidExplosion
var blast_start_scale: Vector2
var blast_tween: Tween

var health: int = 10
var primed: bool = true
var hpbar: ProgressBar
var hpvis_time: float = 0.0

## Initialize mine skin, matching glow, health display and armed gravity registration.
func _ready():
	add_to_group("armed_mines")
	$Skin.play("default")
	mine_glow.match_sprite($Skin)
	hpbar = get_node("%Healthbar") as ProgressBar
	hpbar.step = 0.0
	hpbar.max_value = health
	hpbar.value = health

## Keep the display upright, animate its armed-mine hull fill and advance the fade timer.
func _process(delta: float) -> void:
	$Node2D.global_rotation = 0
	if primed and not is_equal_approx(hpbar.value, float(health)):
		hpbar.ratio = HealthBarMotion.advance(hpbar.ratio, health, hpbar.max_value, delta)
	if hpvis_time > 0.0:
		hpvis_time = maxf(0.0, hpvis_time - delta)
	elif hpbar.self_modulate.a > 0.0:
		hpbar.self_modulate.a = maxf(0.0, hpbar.self_modulate.a - delta)

## Show the health bar and reset its five-second visibility timer.
func _show_health_bar() -> void:
	hpbar.self_modulate.a = 1.0
	hpvis_time = 5.0

## Apply one tick's attraction to a live, armed mine towards a world-space center.
## Force uses velocity feedback for smooth acceleration and brakes near the center.
## Unaffected mines keep their ordinary momentum; no detonation or damage is triggered.
func apply_gravity_pull(center: Vector2, pull_speed: float) -> void:
	if not primed or is_queued_for_deletion() or pull_speed <= 0.0:
		return
	var offset: Vector2 = center - global_position
	var target_velocity: Vector2 = offset.normalized() * minf(pull_speed, offset.length() * 8.0)
	var acceleration: Vector2 = (target_velocity - linear_velocity) * GRAVITY_RESPONSE
	apply_central_force(acceleration.limit_length(pull_speed * GRAVITY_RESPONSE) * mass)


## Trigger a primed mine once, hide its armed art, enable the original explosion collision,
## emit positional audio, and start a hold/collapse sequence; momentum and damage are retained.
func explosion() -> void:
	if not primed:
		return
	primed = false
	Signalbus.combat_sound.emit(&"enemy6_explosion", global_position, self)
	remove_from_group("armed_mines")
	mine_glow.hide()
	$Node2D.visible = false
	blast_collision.set_deferred("disabled", false)
	$%MineCollision.set_deferred("disabled", true)
	$Skin.stop()
	$Skin.hide()
	angular_velocity = randi_range(-25, 25)
	blast_start_scale = blast_collision.scale
	blast_visual = VoidExplosion.new()
	add_child(blast_visual)
	_show_blast_hold(0.0)

	# A single clock drives the collision and the visual footprint together.
	blast_tween = create_tween()
	blast_tween.tween_method(_show_blast_hold, 0.0, BLAST_HOLD_SECONDS, BLAST_HOLD_SECONDS)
	blast_tween.tween_method(_collapse_blast, 0.0, 1.0, BLAST_COLLAPSE_SECONDS)
	blast_tween.tween_callback(fadeout)


## Return the active circular collider radius in mine-local pixels.
func blast_radius() -> float:
	var circle: CircleShape2D = blast_collision.shape as CircleShape2D
	return circle.radius * absf(blast_collision.scale.x)


## Damage each live enemy inside the current circular blast at most once.
## This runs during the active collision window only; entering enemies can be hit too.
func _damage_enemies_in_blast() -> void:
	var radius: float = blast_radius()
	for node: Node in get_tree().get_nodes_in_group("enemy_ai"):
		var enemy: EnemyShip = node as EnemyShip
		if enemy == null or not enemy.alive or enemy.is_queued_for_deletion():
			continue
		var enemy_id: int = enemy.get_instance_id()
		if damaged_enemies.has(enemy_id):
			continue
		if blast_collision.global_position.distance_to(enemy.global_position) <= radius:
			damaged_enemies[enemy_id] = true
			enemy.receive_mine_damage(ENEMY_BLAST_DAMAGE)


## Render the full-sized blast and apply deduplicated enemy damage during its hold.
func _show_blast_hold(seconds: float) -> void:
	blast_visual.show_blast(blast_radius(), seconds)
	_damage_enemies_in_blast()


## Shrink the original collision scale linearly and redraw the matching danger radius.
## Fraction is the tween's progress in [0, 1].
func _collapse_blast(fraction: float) -> void:
	blast_collision.scale = blast_start_scale.lerp(BLAST_END_SCALE, fraction)
	var seconds: float = BLAST_HOLD_SECONDS + fraction * BLAST_COLLAPSE_SECONDS
	blast_visual.show_blast(blast_radius(), seconds)
	_damage_enemies_in_blast()


## Disable the original explosion collision, fade a harmless ember and free the mine.
## This preserves the previous 0.4-second cleanup interval.
func fadeout() -> void:
	blast_collision.set_deferred("disabled", true)
	blast_visual.show_fade(0.0)
	blast_tween = create_tween()
	blast_tween.tween_method(blast_visual.show_fade, 0.0, 1.0, BLAST_FADE_SECONDS)
	blast_tween.tween_callback(queue_free)

var hitflag: bool = true

## Remove a still-primed mine when it leaves the screen.
func _on_visibility_screen_exited() -> void:
	if primed:
		queue_free()

## Handle player overlap by detonating if primed and emitting at most one mine-hit event.
func _on_area_2d_body_entered(body: Node2D) -> void:
	if body is PlayerShipScript:
		if primed:
			explosion()
		if !hitflag:
			return
		hitflag = false
		Signalbus.emit_contact(Signalbus.mine_hit, global_position, Vector2.ZERO, attacker)
	elif body is PlayerProjectileScript:
		intercept_projectile(body)


## Damage a primed mine once per projectile; detonate when health reaches zero.
## Shared by ordinary projectile overlaps and the wave's swept strip collision queries.
func intercept_projectile(projectile: PlayerProjectileScript) -> void:
	if primed and projectile.register_hit(self):
		projectile.spawn_hull_impact(projectile.global_position)
		health = maxi(0, health - projectile.damage)
		_show_health_bar()
		if health == 0:
			explosion()
