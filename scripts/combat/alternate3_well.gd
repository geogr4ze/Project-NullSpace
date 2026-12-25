extends Node2D

const Ability = preload("res://scripts/combat/secondary_ability.gd")
const EnergyBall = preload("res://scripts/visuals/alternate3_charge.gd")
const PixelTrail = preload("res://scripts/visuals/primary2_trail.gd")
const LAUNCH_ACCELERATION_FRACTION: float = 0.15
const COLLAPSE_DURATION: float = 0.32

var destination: Vector2
var launch_origin: Vector2
var flight_duration: float = 0.0
var flight_elapsed: float = 0.0
var charge: float = 0.0
var initial_animation_time: float = 0.0
var deployed: bool = false
var field_duration: float = Ability.ANCHOR_DURATION
var field_radius: float = Ability.ANCHOR_RADIUS
var pull_speed: float = Ability.ANCHOR_PULL_SPEED
var remaining: float = Ability.ANCHOR_DURATION
var collapsing: bool = false
var collapse_elapsed: float = 0.0
var visual: EnergyBall
var trail: PixelTrail

## Configure world-space launch and landing positions before entering the scene.
## reference_distance preserves the prior center-to-target travel time when launched from a muzzle.
## charge_fraction and animation_time carry visual continuity from charging; neither affects pull.
func configure(
		origin: Vector2, target: Vector2, reference_distance: float = -1.0,
		charge_fraction: float = 1.0, animation_time: float = 0.0
	) -> void:
	top_level = true
	position = origin
	launch_origin = origin
	destination = target
	z_index = 0
	var distance: float = origin.distance_to(target)
	if reference_distance >= 0.0:
		distance = reference_distance
	flight_duration = maxf(distance / Ability.ANCHOR_THROW_SPEED, 0.00001)
	charge = clampf(charge_fraction, 0.0, 1.0)
	initial_animation_time = maxf(animation_time, 0.0)
	if not origin.is_equal_approx(target):
		rotation = (target - origin).angle() + PI * 0.5

## Create the world-space fading trail and the same pixel ball used at the player's muzzle.
func _ready() -> void:
	add_to_group("gravity_wells")
	field_duration *= Shopcontrol.increase("alternate3_duration", 0.1)
	field_radius *= Shopcontrol.increase("alternate3_radius", 0.1)
	pull_speed *= Shopcontrol.increase("alternate3_force", 0.1)
	remaining = field_duration
	trail = PixelTrail.new()
	trail.amount = 28
	trail.lifetime = 0.28
	trail.emission_rect_extents = Vector2(4, 4)
	add_child(trail)
	trail.start_emitting()
	visual = EnergyBall.new()
	visual.z_index = 1
	add_child(visual)
	visual.global_rotation = 0.0
	visual.show_flight(0.0, initial_animation_time, charge)

## Return distance fraction from time fraction for an accelerated launch and smooth deceleration.
## The piecewise quadratic is continuous with matching slopes; starts/ends at exact endpoints.
static func flight_progress(time_fraction: float) -> float:
	var time: float = clampf(time_fraction, 0.0, 1.0)
	var ramp: float = LAUNCH_ACCELERATION_FRACTION
	if time < ramp:
		return time * time / ramp
	var remaining_fraction: float = 1.0 - time
	return 1.0 - remaining_fraction * remaining_fraction / (1.0 - ramp)

## Advance launch, four-second active field or non-damaging visual collapse in physics time.
## Only the deployed, non-collapsing field applies attraction within the configured radius.
func _physics_process(delta: float) -> void:
	if collapsing:
		_advance_collapse(delta)
	elif not deployed:
		_advance_flight(delta)
	else:
		_advance_field(delta)

## Fly with curved-in-time speed while preserving landing and nominal travel time.
## Stop trail emission on landing; existing world-space pixels continue to fade.
func _advance_flight(delta: float) -> void:
	flight_elapsed = minf(flight_duration, flight_elapsed + maxf(delta, 0.0))
	var time_fraction: float = flight_elapsed / flight_duration
	global_position = launch_origin.lerp(destination, flight_progress(time_fraction))
	if flight_elapsed >= flight_duration:
		global_position = destination
		deployed = true
		trail.emitting = false
		visual.show_field(0.0, field_radius)
	else:
		visual.show_flight(time_fraction, initial_animation_time + flight_elapsed, charge)

## Decrement the active timer and pull eligible enemies and armed mines without damage.
## Upon expiration disable attraction immediately and start the visual implosion.
func _advance_field(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)
	var elapsed: float = field_duration - remaining
	if is_zero_approx(remaining):
		remaining = 0.0
		collapsing = true
		visual.show_collapse(0.0, elapsed, field_radius)
		return
	for group: StringName in [&"enemy_ai", &"armed_mines"]:
		for target: Node in get_tree().get_nodes_in_group(group):
			if target is Node2D and target.has_method("apply_gravity_pull"):
				if global_position.distance_squared_to(target.global_position) <= (
					field_radius * field_radius
				):
					target.call("apply_gravity_pull", global_position, pull_speed)
	visual.show_field(elapsed, field_radius)

## Collapse the remaining rings and ball into a fading point and then free the anchor.
## This extra visual phase does not apply gravity or extend the ability's active duration.
func _advance_collapse(delta: float) -> void:
	collapse_elapsed = minf(COLLAPSE_DURATION, collapse_elapsed + maxf(delta, 0.0))
	visual.show_collapse(
		collapse_elapsed / COLLAPSE_DURATION,
		field_duration + collapse_elapsed, field_radius
	)
	if collapse_elapsed >= COLLAPSE_DURATION:
		queue_free()

	
## Test actual active field geometry so launching and collapsing wells cannot award kill bonuses.
func contains_active_point(point: Vector2) -> bool:
	return deployed and not collapsing and remaining > 0.0 and (
		global_position.distance_squared_to(point) <= field_radius * field_radius)
