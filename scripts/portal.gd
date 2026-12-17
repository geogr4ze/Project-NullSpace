extends Node2D

const CLOSE_SECONDS: float = 0.8
const PARTICLE_COUNT: int = 18
const PORTAL_BLUE := Color(0.286, 0.608, 1.0)
const PORTAL_PALE := Color(0.612, 0.784, 1.0)

var energy_scene: PackedScene = preload("res://scenes/energy.tscn")
var elapsed: float = 0.0
var closing_elapsed: float = 0.0
var closing: bool = false
var sprite_base_scale: Vector2
@onready var spawn_marker: Marker2D = $Position
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

## Play the authored opening animation, cache its scale, and start the original spawn timer.
func _ready() -> void:
	sprite_base_scale = sprite.scale
	sprite.play("Appearing")
	$EnergyTimer.start()

## Animate the existing sprite and orbiting pixel energy without moving the pickup marker.
## After the pickup emerges, flash briefly and contract with the authored closing animation.
func _process(delta: float) -> void:
	elapsed += delta
	if closing:
		closing_elapsed += delta
	var surge: float = maxf(0.0, 1.0 - closing_elapsed / 0.18) if closing else 0.0
	var pulse: float = sin(elapsed * 9.0)
	sprite.scale = sprite_base_scale * Vector2(
		1.0 + 0.07 * pulse + 0.12 * surge,
		1.0 - 0.06 * pulse + 0.12 * surge
	)
	sprite.rotation = 0.09 * sin(elapsed * 4.0)
	sprite.self_modulate = Color(1.0 + surge * 0.25, 1.0 + surge * 0.25, 1.0 + surge * 0.25)
	queue_redraw()

## Draw rotating inward-flowing pixel sparks in the authored blue palette.
## A brief outward surge marks pickup release; particles then fade with the closing portal.
func _draw() -> void:
	var strength: float = clampf(elapsed / 0.4, 0.0, 1.0)
	if closing:
		strength *= 1.0 - clampf(closing_elapsed / CLOSE_SECONDS, 0.0, 1.0)
	for index: int in PARTICLE_COUNT:
		var phase: float = fposmod(elapsed * 1.65 + float(index) / PARTICLE_COUNT, 1.0)
		var angle: float = float(index) * TAU / PARTICLE_COUNT + elapsed * 2.1
		var radius: float = lerpf(56.0, 12.0, phase)
		if closing:
			radius += 30.0 * minf(closing_elapsed / 0.18, 1.0)
		var offset: Vector2 = (Vector2.from_angle(angle) * radius).snapped(Vector2(2, 2))
		var tint: Color = PORTAL_PALE if index % 3 == 0 else PORTAL_BLUE
		tint.a = sin(phase * PI) * strength * 0.8
		var pixel_size: float = 4.0 if index % 4 == 0 else 2.0
		draw_rect(Rect2(offset, Vector2.ONE * pixel_size), tint)

## Spawn exactly one energy pickup at the marker with the existing randomized motion.
## Run the original closing sequence and remove the portal after 0.8 seconds.
func _on_energy_timer_timeout() -> void:
	if closing:
		return
	closing = true
	$EnergyTimer.stop()
	var energy: RigidBody2D = energy_scene.instantiate() as RigidBody2D
	var direction: float = randf_range(0.0, TAU)
	energy.position = spawn_marker.global_position
	energy.rotation = direction
	energy.angular_velocity = randf_range(-20, 20)
	var velocity_energy: Vector2 = Vector2(randf_range(-100, 100), randf_range(-100, 100))
	energy.linear_velocity = velocity_energy.rotated(direction)
	Signalbus.spawn_energy.emit(energy)
	sprite.play("Disappearing")
	await get_tree().create_timer(CLOSE_SECONDS, false).timeout
	queue_free()
