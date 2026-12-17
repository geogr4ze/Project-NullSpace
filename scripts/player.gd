extends CharacterBody2D

# Use a local script type instead of a global class registration.
const WeaponCooldownScript = preload("res://scripts/combat/weapon_cooldown.gd")
const PlayerControlsScript = preload("res://scripts/combat/player_controls.gd")
const ShipGlowScript = preload("res://scripts/visuals/ship_glow.gd")
const Secondary = preload("res://scripts/combat/secondary_ability.gd")
const GravityAnchor = preload("res://scripts/combat/gravity_anchor.gd")
const RepulsionPulse = preload("res://scripts/combat/repulsion_pulse.gd")
const AimIndicator = preload("res://scripts/visuals/secondary_aim_indicator.gd")
const EnergyBall = preload("res://scripts/visuals/gravity_energy_ball.gd")
const DashBlades = preload("res://scripts/combat/dash_blades.gd")
const DashShipForm = preload("res://scripts/visuals/dash_ship_form.gd")

# Misc Variables
var death: bool = false
var energy: int = 100000000000000
var energy_cost: int
var screen_size: Vector2
var delay: float
var maxoverheat: float = 3.0
const DASH_COOLDOWN: float = 3.0
const DASH_SPEED: float = 900.0
const LASER_CHARGE_TIME: float = 1.25
const LASER_HEAT_PER_SECOND: float = 1.4
const LASER_COOL_PER_SECOND: float = 0.45
const LASER_MOVE_MULTIPLIER: float = 0.4
const LASER_RECOIL_SPEED: float = 135.0
const MODE1_CHARGE_TIME: float = 1.3

# Mobility Variables
@export var acceleration: float = PlayerControlsScript.GLIDE_ACCELERATION
@export var max_speed: float = 450.0

# Live health and shield values
var shield: int = 25
var health: int = 50
var health_vis_time: float = 5.0
var shield_vis_time: float = 5.0

# HP Variables
var healdelay: float = 1.5
var max_health: int = health
var max_shield: int = shield
var healing_amount: int = 1
var hit_timer: float = 0.0
enum{BASIC = 0, RAILGUN, EXPLOSIVE}
var rdtype: Dictionary = {
	BASIC: {"damage": 1, "recov": 10},
	RAILGUN: {"damage": 25, "recov": 25},
	EXPLOSIVE: {"damage": 40, "recov": 40}
}

# Shield Variables
var shield_act: bool = false
var shield_conf: bool = false

@onready var player_skin: AnimatedSprite2D = $PlayerSkin
@onready var ship_glow: ShipGlowScript = $GlowHalo
@onready var laser_beam: Node2D = $LaserBeam
@onready var muzzle: Marker2D = $Muzzle
@onready var dash_trail: CPUParticles2D = $DashTrail
@onready var shield_skin: AnimatedSprite2D = $ShieldSkin
@onready var overheat_bar: ProgressBar = $%Overheatbar
@onready var health_bar: ProgressBar = $%Healthbar
@onready var shield_bar: ProgressBar = $%Shieldbar
@onready var ui_anchor: Node2D = $Node2D
@onready var healing_timer: Timer = $HealingTimer
@onready var shield_regen_timer: Timer = $ShieldRegen
var wave_last_frame: int = 0
var laser_last_frame: int = 0
var laser_heat: float = 0.0
var laser_fired_this_tick: bool = false
var laser_recoil_applied: bool = false
# Keep accelerating after release until the aim almost catches the cursor.
var laser_aim_recovering: bool = false
var laser_release_elapsed: float = 0.0

# Accept presses only when they have not been consumed by the HUD.
var fire_held: bool = false
var fire_requested: bool = false
var secondary_alt_active: bool = false
var secondary_requested: bool = false
var secondary_held: bool = false
var secondary_released: bool = false
var secondary_charging: bool = false
var secondary_elapsed: float = 0.0
var secondary_mode: int = -1
var gravity_cooldown: float = 0.0
var pulse_cooldown: float = 0.0
var gravity_anchor: GravityAnchor
var aim_indicator: AimIndicator
var charge_ball: EnergyBall
var dash_blades: DashBlades
var dash_ship_form: DashShipForm
var charge_animation_elapsed: float = 0.0
var crosshair: ImageTexture
var alternate_crosshair: ImageTexture
var mode_requests: Array[StringName] = []

## Connect damage, pickup, upgrade and weapon-mode signals; initialize the current mode and UI state.
func _ready():
	Signalbus.hit.connect(_on_hit)
	Signalbus.energy.connect(_on_energy)
	Signalbus.mine_hit.connect(_on_mine)
	Signalbus.player_shield.connect(_on_shield)
	Signalbus.ship_upgraded.connect(_on_ship_upgraded)
	Signalbus.enemy_bullet_hit.connect(_on_enemy_bullet_hit)
	Modecontrol.mode_changed.connect(_change_mode)
	_change_mode(Modecontrol.mode)
	health_bar.max_value = health
	health_bar.value = health
	shield_bar.max_value = shield
	shield_bar.value = shield
	_update_screen_size()
	get_viewport().size_changed.connect(_update_screen_size)
	healing_timer.wait_time = healdelay
	overheat_bar.max_value = maxoverheat
	overheat_bar.value = laser_heat
	wave_last_frame = maxi(0, player_skin.sprite_frames.get_frame_count(&"mode1") - 1)
	laser_last_frame = maxi(0, player_skin.sprite_frames.get_frame_count(&"mode2") - 1)
	_on_shield()
	aim_indicator = AimIndicator.new()
	add_child(aim_indicator)
	# Place the charging ball just ahead of the existing muzzle, not inside the hull.
	charge_ball = EnergyBall.new()
	charge_ball.position = Vector2(0, -14)
	charge_ball.z_index = 2
	charge_ball.hide()
	muzzle.add_child(charge_ball)
	dash_ship_form = DashShipForm.new()
	add_child(dash_ship_form)
	move_child(dash_ship_form, player_skin.get_index() + 1)
	dash_ship_form.configure(player_skin)
	dash_blades = DashBlades.new()
	add_child(dash_blades)
	crosshair = AimIndicator.crosshair_texture()
	alternate_crosshair = AimIndicator.crosshair_texture(true)
	_set_crosshair(true)

## Return the prebuilt crosshair for the selected primary or charged alternate firing mode.
func _selected_crosshair() -> ImageTexture:
	return alternate_crosshair if secondary_alt_active else crosshair

## Apply the selected gameplay cursor or restore the normal UI cursor; skip headless display calls.
func _set_crosshair(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if enabled:
		Input.set_custom_mouse_cursor(
			_selected_crosshair(), Input.CURSOR_ARROW, AimIndicator.CURSOR_HOTSPOT
		)
	else:
		Input.set_custom_mouse_cursor(null, Input.CURSOR_ARROW)

## Restore the default desktop pointer when leaving gameplay or restarting a run.
func _exit_tree() -> void:
	_set_crosshair(false)

## Cache the current viewport size for movement bounds.
func _update_screen_size() -> void:
	screen_size = get_viewport_rect().size

## Place the ship at the supplied starting position and show it.
func start(pos: Vector2) -> void:
	position = pos
	show()

## Apply mode-specific energy cost, delay and visuals; clear charge state for weapons being unequipped.
func _change_mode(mode: int) -> void:
	if mode != Modecontrol.DEFAULT and is_instance_valid(dash_ship_form):
		dash_ship_form.set_tucked(false)
	if secondary_charging and secondary_mode != mode:
		_cancel_secondary_charge()
	if mode == Modecontrol.MODE1 and secondary_alt_active:
		# Wave uses an instantaneous right-click pulse, never a latched alternate mode.
		secondary_alt_active = false
		_cancel_secondary_charge()
		_set_crosshair(true)
	if mode != Modecontrol.MODE1:
		charge_time_m1 = 0.0
		frameindex_m1 = 0
	if mode != Modecontrol.MODE2:
		_reset_laser_charge()
	energy_cost = Modecontrol.modes[mode]["energy"]
	delay = Modecontrol.modes[mode]["delay"]
	player_skin.animation = Modecontrol.modes[mode]["skin"]
	shield_skin.animation = Modecontrol.modes[mode]["skin"]
	$Default.set_deferred("polygon", Modecontrol.modes[mode]["collision"])
	overheat_bar.visible = mode == Modecontrol.MODE2
	ship_glow.match_sprite(player_skin)
	if shield <= 0 or m2_kill or !shield_conf:
		shield_skin.frame = 7

## Record combat-button releases even over the HUD. Releasing right-click leaves mode unchanged.
func _input(event: InputEvent) -> void:
	if event.is_action_released("Fire"):
		fire_held = false
		if secondary_held:
			secondary_held = false
			secondary_released = true

## Accept gameplay presses not handled by the HUD; ignore repeated keyboard events and dead players.
## Left-click drives the selected attack. Right-click toggles charged alternates or pulses in wave.
func _unhandled_input(event: InputEvent) -> void:
	if death or event.is_echo():
		return
	if event.is_action_pressed("Fire"):
		if secondary_alt_active:
			if not secondary_held:
				secondary_held = true
				secondary_requested = true
		elif not secondary_charging and not secondary_requested:
			fire_held = true
			fire_requested = true
	elif event.is_action_pressed("secondary_ability"):
		if Modecontrol.mode == Modecontrol.MODE1:
			_try_repulsion_pulse()
			return
		secondary_alt_active = not secondary_alt_active
		_set_crosshair(true)
		fire_held = false
		fire_requested = false
		if not secondary_alt_active:
			# A left-button release already accepted is committed to the next physics tick.
			if not secondary_released and (secondary_charging or secondary_requested):
				_cancel_secondary_charge()
			secondary_held = false
	else:
		for action: StringName in [
			&"default_shooting", &"mode1_shooting", &"mode2_shooting",
			&"next_weapon", &"previous_weapon"
		]:
			if event.is_action_pressed(action):
				# Queue each scroll notch, including multiple events before a physics tick.
				mode_requests.append(action)
				break

## Return to primary mode and clear combat input when pausing or losing focus.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		fire_held = false
		fire_requested = false
		secondary_alt_active = false
		secondary_requested = false
		secondary_held = false
		secondary_released = false
		mode_requests.clear()
		if is_node_ready():
			_cancel_secondary_charge()
			_set_crosshair(what != NOTIFICATION_PAUSED and not death and not get_tree().paused)
	elif what == NOTIFICATION_UNPAUSED and is_node_ready() and not death:
		_set_crosshair(true)

## Update living player rotation, dash, movement, cooldown and weapon logic each physics tick.
func _physics_process(delta: float) -> void:
	if death:
		return
	handle_rotation(delta)
	dash_control(delta)
	secondary_control(delta)
	handle_movement(delta)
	ui_anchor.global_rotation = 0
	shot_timer.advance(delta)
	handle_fire_modes()
	laser_fired_this_tick = false
	if Modecontrol.mode == Modecontrol.MODE2:
		mode2_control(delta)
	elif Modecontrol.mode == Modecontrol.MODE1:
		mode1_control(delta)
	else:
		if fire_held and Shopcontrol.autofire:
			fire()
		elif fire_requested:
			fire()
	fire_requested = false
	_update_laser_heat(delta)
	# Render one steady beam at the muzzle; moving projectiles still do damage.
	laser_beam.visible = (Modecontrol.mode == Modecontrol.MODE2
		and firing_m2 and laser_fired_this_tick and !m2_kill)

## Fade health/shield bars and update the contextual cursor and charge animation.
func _process(delta: float) -> void:
	if death:
		return
	health_vis_time = _fade_bar(health_bar, health_vis_time, delta)
	shield_vis_time = _fade_bar(shield_bar, shield_vis_time, delta)
	_update_aim_preview(delta)

## Decrease a bar's display timer by delta, then fade opacity when expired; returns the updated timer.
func _fade_bar(progress: ProgressBar, remaining: float, delta: float) -> float:
	if remaining > 0.0:
		return maxf(0.0, remaining - delta)
	if progress.modulate.a > 0.0:
		progress.modulate.a = maxf(0.0, progress.modulate.a - delta)
	return 0.0

var dash_cooldown: bool = false
var dashing: bool = false
var dash_time_remaining: float = 0.0
var dash_cooldown_remaining: float = 0.0
var dash_direction: Vector2 = Vector2.UP

## Advance independent ability cooldowns in physics time; no cooldown changes laser heat.
func dash_control(delta: float) -> void:
	dash_cooldown_remaining = maxf(0.0, dash_cooldown_remaining - delta)
	dash_cooldown = not is_zero_approx(dash_cooldown_remaining)
	gravity_cooldown = maxf(0.0, gravity_cooldown - delta)
	pulse_cooldown = maxf(0.0, pulse_cooldown - delta)

## Consume accepted alternate left-click presses/releases; taps use minimum charge.
## Dash and anchor execute on release and return to primary only on success.
## Restore the shield when eligible (after dash travel for the default ship).
func secondary_control(delta: float) -> void:
	if secondary_requested:
		_begin_secondary()
	secondary_requested = false
	if secondary_charging:
		if secondary_released:
			var fraction: float = Secondary.charge_fraction(secondary_elapsed)
			var selected_mode: int = secondary_mode
			var cursor: Vector2 = get_global_mouse_position()
			secondary_charging = false
			secondary_mode = -1
			var activated: bool = false
			if selected_mode == Modecontrol.DEFAULT:
				activated = _try_start_dash(cursor, fraction)
				if not activated and shield_conf:
					_shield_act()
			elif selected_mode == Modecontrol.MODE2:
				activated = _try_launch_anchor(cursor, fraction)
				_shield_act()
			if activated:
				secondary_alt_active = false
				_set_crosshair(true)
			secondary_elapsed = 0.0
			charge_animation_elapsed = 0.0
			charge_ball.hide()
			_update_aim_preview()
		elif secondary_held:
			secondary_elapsed = minf(secondary_elapsed + delta, Secondary.CHARGE_SECONDS)
	secondary_released = false

## Begin an eligible mode-specific secondary; ignore requests during primary fire or cooldown.
## Dash and anchor suppress the shield; the dash also shows its compact visual configuration.
func _begin_secondary() -> void:
	if death or secondary_charging or dashing or fire_held or fire_requested:
		return
	match Modecontrol.mode:
		Modecontrol.DEFAULT:
			if dash_cooldown or energy < 2:
				return
			secondary_mode = Modecontrol.DEFAULT
			secondary_charging = true
			secondary_elapsed = 0.0
			_shield_deact()
			dash_ship_form.set_tucked(true)
			if Shopcontrol.bought_blades:
				dash_blades.show_charge(0.0)
		Modecontrol.MODE2:
			if gravity_cooldown > 0.0 or is_instance_valid(gravity_anchor):
				return
			secondary_mode = Modecontrol.MODE2
			secondary_charging = true
			secondary_elapsed = 0.0
			charge_animation_elapsed = 0.0
			_shield_deact()

## Activate one wave-mode pulse if ready; leaves primary firing and movement unchanged.
## Returns false without creating an effect or changing cooldown when unavailable.
func _try_repulsion_pulse() -> bool:
	if death or Modecontrol.mode != Modecontrol.MODE1 or pulse_cooldown > 0.0 or dashing:
		return false
	pulse_cooldown = Secondary.PULSE_COOLDOWN
	var pulse: RepulsionPulse = RepulsionPulse.new()
	pulse.configure(global_position)
	add_child(pulse)
	return true

## Cancel unfinished or queued secondary input without spending energy or starting cooldown.
## Restore a suppressed shield and normal ship form, hide visuals and require a fresh left-click.
func _cancel_secondary_charge() -> void:
	var dropped_shield: bool = secondary_charging
	secondary_requested = false
	secondary_held = false
	secondary_released = false
	secondary_charging = false
	secondary_mode = -1
	secondary_elapsed = 0.0
	charge_animation_elapsed = 0.0
	if is_instance_valid(charge_ball):
		charge_ball.hide()
	if not dashing:
		if is_instance_valid(dash_blades):
			dash_blades.end_dash()
		if is_instance_valid(dash_ship_form):
			dash_ship_form.set_tucked(false)
	if is_instance_valid(aim_indicator):
		aim_indicator.clear_preview()
	if dropped_shield and shield_conf and not death:
		_shield_act()

## Return the world-space destination for a charge and direction using the same arena bounds as movement.
func secondary_destination(cursor: Vector2, fraction: float, mode: int) -> Vector2:
	var direction: Vector2 = Secondary.aim_direction(global_position, cursor, global_rotation)
	var minimum: float = Secondary.DASH_MIN_DISTANCE
	var maximum: float = Secondary.DASH_MAX_DISTANCE
	if mode == Modecontrol.MODE2:
		minimum = Secondary.ANCHOR_MIN_DISTANCE
		maximum = Secondary.ANCHOR_MAX_DISTANCE
	return Secondary.destination(
		global_position, direction, Secondary.charge_distance(fraction, minimum, maximum),
		screen_size
	)

## Return remaining/total cooldown seconds for the selected mode, independent of other modes.
func _current_secondary_cooldown() -> Vector2:
	match Modecontrol.mode:
		Modecontrol.DEFAULT:
			return Vector2(dash_cooldown_remaining, DASH_COOLDOWN)
		Modecontrol.MODE1:
			return Vector2(pulse_cooldown, Secondary.PULSE_COOLDOWN)
		Modecontrol.MODE2:
			return Vector2(gravity_cooldown, Secondary.ANCHOR_COOLDOWN)
	return Vector2.ZERO

## Update a charged ability preview or the selected secondary's cooldown around the cursor.
## Animate the muzzle ball continuously while the laser secondary is held at any charge.
func _update_aim_preview(delta: float = 0.0) -> void:
	var cursor: Vector2 = get_global_mouse_position()
	if not secondary_charging:
		charge_ball.hide()
		if not dashing:
			dash_blades.end_dash()
			dash_ship_form.set_tucked(false)
		var cooldown: Vector2 = _current_secondary_cooldown()
		aim_indicator.update_cooldown(cursor, cooldown.x, cooldown.y)
		return
	var fraction: float = Secondary.charge_fraction(secondary_elapsed)
	var target: Vector2 = secondary_destination(cursor, fraction, secondary_mode)
	var radius: float = Secondary.ANCHOR_RADIUS if secondary_mode == Modecontrol.MODE2 else 0.0
	var preview_origin: Vector2 = global_position
	if secondary_mode == Modecontrol.MODE2:
		charge_animation_elapsed += delta
		charge_ball.global_rotation = 0.0
		charge_ball.show_charge(fraction, charge_animation_elapsed)
		preview_origin = charge_ball.global_position
	else:
		charge_ball.hide()
		if Shopcontrol.bought_blades:
			dash_blades.show_charge(fraction)
		else:
			dash_blades.end_dash()
	aim_indicator.update_preview(preview_origin, cursor, target, fraction, radius)

## Start a cursor-directed dash with the tucked ship form, charged range and optional blade damage.
## Returns false without consuming energy if unavailable; blades do not gate mobility.
func _try_start_dash(cursor_position: Vector2, fraction: float = 1.0) -> bool:
	if death or Modecontrol.mode != Modecontrol.DEFAULT or dashing or dash_cooldown or energy < 2:
		return false
	dash_direction = Secondary.aim_direction(global_position, cursor_position, global_rotation)
	var distance: float = Secondary.charge_distance(
		fraction, Secondary.DASH_MIN_DISTANCE, Secondary.DASH_MAX_DISTANCE
	)
	energy -= 2
	dashing = true
	dash_cooldown = true
	dash_time_remaining = distance / DASH_SPEED
	dash_cooldown_remaining = DASH_COOLDOWN
	_shield_deact()
	dash_ship_form.set_tucked(true)
	if Shopcontrol.bought_blades:
		dash_blades.begin_dash(fraction)
	else:
		dash_blades.end_dash()
	Signalbus.dash.emit()
	return true

## Move the committed dash and sweep the active blades; restore the normal ship form and shield.
## Clamp travel before the sweep; no target is damaged twice per burst.
func _move_dash(delta: float) -> void:
	var time_step: float = minf(delta, dash_time_remaining)
	velocity = dash_direction * DASH_SPEED
	var previous_position: Vector2 = global_position
	move_and_collide(velocity * time_step)
	position = position.clamp(Vector2.ZERO, screen_size)
	dash_blades.sweep(previous_position, global_position, global_rotation)
	dash_time_remaining = maxf(0.0, dash_time_remaining - time_step)
	dash_trail.emitting = true
	var local_backward: Vector2 = -dash_direction.rotated(-global_rotation)
	dash_trail.position = local_backward * 18.0
	dash_trail.direction = local_backward
	if is_zero_approx(dash_time_remaining):
		dashing = false
		dash_blades.end_dash()
		dash_ship_form.set_tucked(false)
		dash_trail.emitting = false
		velocity = velocity.limit_length(max_speed)
		if shield_conf:
			_shield_act()

## Launch one non-damaging gravity anchor toward the charged destination; reject unavailable launches.
## The persistent field does not interact with laser heat or reset weapon cooldowns.
func _try_launch_anchor(cursor_position: Vector2, fraction: float) -> bool:
	if death or Modecontrol.mode != Modecontrol.MODE2 or gravity_cooldown > 0.0:
		return false
	if is_instance_valid(gravity_anchor):
		return false
	var target: Vector2 = secondary_destination(cursor_position, fraction, Modecontrol.MODE2)
	gravity_anchor = GravityAnchor.new()
	# Start at the visibly charged ball, but preserve the original center-based range and timing.
	gravity_anchor.configure(
		charge_ball.global_position, target, global_position.distance_to(target),
		fraction, charge_animation_elapsed
	)
	charge_ball.hide()
	add_child(gravity_anchor)
	gravity_cooldown = Secondary.ANCHOR_COOLDOWN
	return true

## Apply the named ship upgrade to player stats and associated displays.
func _on_ship_upgraded(id: String) -> void:
	match id:
		"hull":
			max_health += 10
			health += 10
			health_bar.max_value = max_health
			_update_health_bar()
		"shield":
			max_shield += 5
			shield += 5
			shield_bar.max_value = max_shield
			_update_shield_bar()

## Activate the purchased shield configuration once when available.
func _on_shield() -> void:
	if Shopcontrol.bought_shield and !shield_conf:
		shield_conf = true
		_shield_act()

## Deactivate an active nonempty shield and play its animation.
func _shield_deact() -> void:
	if shield_act and shield > 0:
		shield_act = false
		shield_skin.play()

## Restore a configured, nonempty shield unless dashing, charging a secondary or overheated.
## This also guards automatic recharge and the primary laser's idle shield recovery.
func _shield_act() -> void:
	if shield_conf and !shield_act and shield > 0 and !m2_kill and !dashing and !secondary_charging:
		shield_act = true
		shield_skin.play_backwards()

## Add pickup energy scaled by the current shop energy multiplier.
func _on_energy() -> void:
	energy += int(25 * Shopcontrol.energy_multi)

## Apply the basic enemy contact damage type.
func _on_hit() -> void:
	damage_taken(BASIC)

## Apply railgun projectile damage.
func _on_enemy_bullet_hit() -> void:
	damage_taken(RAILGUN)

## Apply explosive mine damage.
func _on_mine() -> void:
	damage_taken(EXPLOSIVE)

## Apply damage for the registered type to shield or hull; update regeneration, visuals and health state. Ignore damage after death.
func damage_taken(type: int) -> void:
	if death:
		return
	var damage: int = rdtype[type]["damage"]
	if shield > 0 and shield_act:
		shield = maxi(0, shield - damage)
		shield_regen_timer.start()
		if shield == 0:
			shield_act = false
			shield_skin.play()
		_update_shield_bar()
	else:
		health = maxi(0, health - damage)
		hit_timer = maxf(hit_timer, float(rdtype[type]["recov"]))
		healing_timer.start()
		_update_health_bar()

## Show the updated hull health and emit player death once when health reaches zero.
func _update_health_bar() -> void:
	health_bar.modulate.a = 1.0
	health_vis_time = 5.0
	health_bar.value = health
	if health <= 0 and not death:
		death = true
		_cancel_secondary_charge()
		dash_blades.end_dash()
		dash_ship_form.set_tucked(false)
		_set_crosshair(false)
		dash_trail.emitting = false
		laser_beam.visible = false
		Signalbus.player_death.emit()

## Show updated shield points and attempt to activate the shield when nonempty.
func _update_shield_bar() -> void:
	shield_bar.modulate.a = 1.0
	shield_vis_time = 5.0
	shield_bar.value = shield
	if shield > 0:
		_shield_act()

## Advance the damage-delay timer or heal hull toward maximum; stop healing timer at full health and update the bar.
func _on_healing_timer_timeout() -> void:
	if hit_timer > 0:
		hit_timer -= 1
	elif health < max_health:
		health += healing_amount
	if health >= health_bar.max_value:
		health = int(health_bar.max_value)
		healing_timer.stop()
	_update_health_bar()

## Regenerate shield points toward the maximum, stop timer at full charge and update the display.
func _on_shield_regen_timeout() -> void:
	if shield < shield_bar.max_value:
		shield += 5
	if shield >= shield_bar.max_value:
		shield = int(shield_bar.max_value)
		shield_regen_timer.stop()
	_update_shield_bar()

# Mobility functions -------------------------------------------------------------------
## Aim toward the mouse, with mode-specific laser turn caps and recovery after release. delta is elapsed seconds.
func handle_rotation(delta: float) -> void:
	var cursor_heading: float = PlayerControlsScript.aim_rotation(
		global_position, get_global_mouse_position(), global_rotation
	)
	if Modecontrol.mode != Modecontrol.MODE2:
		# Default and wave weapons retain immediate cursor aiming.
		laser_aim_recovering = false
		laser_release_elapsed = 0.0
		global_rotation = cursor_heading
	elif fire_held and !m2_kill:
		# Keep the laser's deliberately heavy turning during charge and fire.
		laser_aim_recovering = true
		laser_release_elapsed = 0.0
		var charge_fraction: float = charge_time_m2 / LASER_CHARGE_TIME
		var max_turn_rate: float = PlayerControlsScript.laser_turn_rate(
			charge_fraction
		)
		global_rotation = PlayerControlsScript.capped_aim_rotation(
			global_rotation, cursor_heading, max_turn_rate, delta
		)
	elif laser_aim_recovering:
		# Slowly accelerate out of the firing turn limit rather
		# than instantly snapping to the cursor when the left mouse button is released.
		laser_release_elapsed += delta
		var return_rate: float = PlayerControlsScript.laser_release_turn_rate(
			laser_release_elapsed
		)
		global_rotation = PlayerControlsScript.capped_aim_rotation(
			global_rotation, cursor_heading, return_rate, delta
		)
		# Hand off to normal aiming only after closing the angle.
		if absf(wrapf(cursor_heading - global_rotation, -PI, PI)) <= deg_to_rad(1.0):
			global_rotation = cursor_heading
			laser_aim_recovering = false
	else:
		global_rotation = cursor_heading

## Apply relative WASD motion, committed dash travel or a stationary secondary charge.
## Laser primary charge/fire reduces target speed; glide preserves momentum and recoil.
func handle_movement(delta: float) -> void:
	if dashing:
		_move_dash(delta)
	elif secondary_charging:
		velocity = Vector2.ZERO
	else:
		# W/S move forward/back relative to the cursor-facing ship; A/D strafe.
		var input_vector: Vector2 = Input.get_vector(
			"strafe_left", "strafe_right", "move_forward", "move_backward"
		)
		var movement_direction: Vector2 = PlayerControlsScript.relative_move_direction(
			input_vector, global_rotation
		)
		var movement_speed: float = max_speed
		if Modecontrol.mode == Modecontrol.MODE2 and fire_held and not m2_kill:
			movement_speed *= LASER_MOVE_MULTIPLIER
		var target_velocity: Vector2 = movement_direction * movement_speed
		velocity = PlayerControlsScript.glide_velocity(
			velocity, target_velocity, acceleration, delta
		)
		move_and_slide()
	position = position.clamp(Vector2.ZERO, screen_size)

# Mode functions -------------------------------------------------------------------
## Consume queued mode inputs unless firing, dashing or animating the shield.
## Number keys select directly; each wheel notch cycles among unlocked modes in order.
func handle_fire_modes() -> void:
	if mode_requests.is_empty():
		return
	if (
		fire_held or fire_requested or shield_skin.is_playing()
		or dashing or secondary_charging
	):
		mode_requests.clear()
		return
	var available: Array[int] = [Modecontrol.DEFAULT]
	if Shopcontrol.bought_mode1:
		available.append(Modecontrol.MODE1)
	if Shopcontrol.bought_mode2:
		available.append(Modecontrol.MODE2)
	for action: StringName in mode_requests:
		var selected: int = Modecontrol.mode
		match action:
			&"default_shooting":
				selected = Modecontrol.DEFAULT
			&"mode1_shooting":
				selected = Modecontrol.MODE1
			&"mode2_shooting":
				selected = Modecontrol.MODE2
			&"next_weapon":
				selected = PlayerControlsScript.cycle_mode(available, selected, 1)
			&"previous_weapon":
				selected = PlayerControlsScript.cycle_mode(available, selected, -1)
		if selected in available:
			Modecontrol.set_mode(selected)
	mode_requests.clear()

var frameindex_m2: int = 0
var firing_m2: bool = false
var m2_kill: bool = false
var charge_time_m2: float = 0.0

## Hide the laser and reset firing, charge, recoil and animation-frame state.
func _reset_laser_charge() -> void:
	laser_beam.visible = false
	firing_m2 = false
	laser_recoil_applied = false
	charge_time_m2 = 0.0
	frameindex_m2 = 0

# Heat and cooling run independently of the currently equipped weapon.
## Accumulate heat during laser firing and cool otherwise; enter overheat lockout at the limit and update cooldown visuals.
func _update_laser_heat(delta: float) -> void:
	if laser_fired_this_tick:
		laser_heat = minf(maxoverheat, laser_heat + LASER_HEAT_PER_SECOND * delta)
		if laser_heat >= maxoverheat:
			m2_kill = true
			_reset_laser_charge()
			if Modecontrol.mode == Modecontrol.MODE2:
				player_skin.play("CD_mode2")
	else:
		laser_heat = maxf(0.0, laser_heat - LASER_COOL_PER_SECOND * delta)
	if m2_kill and laser_heat <= 0.0:
		m2_kill = false
		_reset_laser_charge()
		if Modecontrol.mode == Modecontrol.MODE2:
			player_skin.animation = "mode2"
			player_skin.frame = 0
		if shield_conf:
			_shield_act()
	overheat_bar.value = laser_heat

## Advance laser charge/fire and shield state, respecting overheat lockout.
## Apply one backward impulse on the first successful shot of each firing cycle.
func mode2_control(delta: float) -> void:
	if m2_kill:
		if player_skin.animation != "CD_mode2":
			player_skin.play("CD_mode2")
		return
	if fire_held:
		if shield > 0:
			_shield_deact()
		charge_time_m2 = minf(LASER_CHARGE_TIME, charge_time_m2 + delta)
		frameindex_m2 = mini(laser_last_frame,
			roundi(charge_time_m2 / LASER_CHARGE_TIME * float(laser_last_frame)))
		if !firing_m2:
			player_skin.frame = frameindex_m2
		if charge_time_m2 >= LASER_CHARGE_TIME:
			if !firing_m2:
				player_skin.play("Stage2_mode2")
			firing_m2 = true
			laser_fired_this_tick = fire()
			if laser_fired_this_tick and not laser_recoil_applied:
				velocity += Vector2.DOWN.rotated(global_rotation) * LASER_RECOIL_SPEED
				laser_recoil_applied = true
		return
	_reset_laser_charge()
	player_skin.animation = "mode2"
	player_skin.frame = 0
	if shield_conf:
		_shield_act()

var frameindex_m1: int = 0
var charge_time_m1: float = 0.0

## Advance wave-shot charge using elapsed seconds, update its animation and fire when fully charged and allowed.
func mode1_control(delta: float) -> void:
	if fire_held:
		charge_time_m1 = minf(MODE1_CHARGE_TIME, charge_time_m1 + delta)
		frameindex_m1 = mini(wave_last_frame,
			roundi(charge_time_m1 / MODE1_CHARGE_TIME * float(wave_last_frame)))
		player_skin.frame = frameindex_m1
		# Fire based on elapsed time, never on an animation frame index.
		if charge_time_m1 >= MODE1_CHARGE_TIME and fire():
			charge_time_m1 = 0.0
			frameindex_m1 = 0
			player_skin.frame = 0
	else:
		charge_time_m1 = 0.0
		frameindex_m1 = 0
		player_skin.frame = 0
		player_skin.animation = "mode1"

var shot_timer: WeaponCooldownScript = WeaponCooldownScript.new()

## Attempt a shot when cooldown and energy permit; returns false on either restriction, otherwise consumes energy, starts cooldown and signals a shot.
func fire() -> bool:
	if !shot_timer.is_ready():
		return false
	if energy < energy_cost:
		Signalbus.energy_low.emit()
		return false
	energy -= energy_cost
	var cooldown: float = delay
	if Modecontrol.mode != Modecontrol.MODE2:
		cooldown *= Shopcontrol.firerate_multi
	shot_timer.start(cooldown)
	Signalbus.shot.emit()
	return true
