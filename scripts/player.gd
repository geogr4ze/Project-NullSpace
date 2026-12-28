extends CharacterBody2D

# Use a local script type instead of a global class registration.
const CombatAudioScript = preload("res://scripts/audio/combat_audio.gd")
const Primary1Flash = preload("res://scripts/visuals/primary1_muzzle_flash.gd")
const WeaponCooldownScript = preload("res://scripts/combat/weapon_cooldown.gd")
const PlayerControlsScript = preload("res://scripts/combat/player_controls.gd")
const ShipGlowScript = preload("res://scripts/visuals/ship_glow.gd")
const Secondary = preload("res://scripts/combat/secondary_ability.gd")
const GravityAnchor = preload("res://scripts/combat/alternate3_well.gd")
const RepulsionPulse = preload("res://scripts/combat/alternate2_pulse.gd")
const DamageNumber = preload("res://scripts/visuals/damage_number.gd")
var damage_readout: WeakRef
var dash_particles_default: int = 32
const AimIndicator = preload("res://scripts/visuals/secondary_aim_indicator.gd")
const EnergyBall = preload("res://scripts/visuals/alternate3_charge.gd")
const DashBlades = preload("res://scripts/combat/alternate1_blades.gd")
const DashShipForm = preload("res://scripts/visuals/alternate1_form.gd")
const Impact = preload("res://scripts/visuals/combat_impact.gd")
const Destruction = preload("res://scripts/visuals/ship_destruction.gd")
var destruction: ShipDestruction

# Misc Variables
var death: bool = false
var fatal_enemy: Dictionary = {}
var fatal_attack: String = ""
const CAMPAIGN_STARTING_ENERGY: int = 150
var energy: int = CAMPAIGN_STARTING_ENERGY
var energy_cost: int
var screen_size: Vector2
var delay: float
const BASE_HEAT_CAPACITY: float = 3.0
const BASE_MAX_SPEED: float = 450.0
const BASE_HULL: int = 50
const BASE_PICKUP_ENERGY: int = 40
var maxoverheat: float = BASE_HEAT_CAPACITY
const DASH_COOLDOWN: float = 3.0
const DASH_SPEED: float = 900.0
const LASER_CHARGE_TIME: float = 1.25
const LASER_HEAT_PER_SECOND: float = 1.4
const LASER_COOL_PER_SECOND: float = 0.45
const LASER_MOVE_MULTIPLIER: float = 0.3
const HULL_HIT_SLOW_SECONDS: float = 0.3
const HULL_HIT_SPEED_MULTIPLIER: float = 0.6
const SPEAR_KNOCKBACK_SPEED: float = 180.0
const SPEAR_KNOCKBACK_DECAY: float = 600.0
const SHIELD_REGEN_SECONDS: float = 20.0
const LASER_FIZZLE_LENGTH: float = 95.0
var hull_slow_remaining: float = 0.0
var spear_knockback: Vector2 = Vector2.ZERO
const HARVESTER_LASER_MOVE_MULTIPLIER: float = 0.6
const HARVESTER_LASER_RECOVERY: float = 0.25
const LASER_RECOIL_SPEED: float = 270.0
const ANCHOR_RECOIL_SPEED: float = 135.0
const WAVE_RECOIL_SPEED: float = 54.0
const PRIMARY1_RECOIL_SPEED: float = 27.0
const OVERHEAT_SHIELD_RECOVERY: float = 1.5
const MODE1_CHARGE_TIME: float = 1.3

# Mobility Variables
@export var acceleration: float = PlayerControlsScript.GLIDE_ACCELERATION
@export var max_speed: float = BASE_MAX_SPEED

# Live health and shield values
var shield: int = 0
var health: int = BASE_HULL

# HP Variables
var healdelay: float = 1.5
var max_health: int = health
var max_shield: int = shield
var healing_amount: int = 1
var hit_timer: float = 0.0
enum{BASIC = 0, RAILGUN, EXPLOSIVE, HARVESTER_LASER, TANK_SHOT, CHAOS_SHOT}
var rdtype: Dictionary = {
	BASIC: {"damage": 1, "recov": 10},
	RAILGUN: {"damage": 25, "recov": 25},
	EXPLOSIVE: {"damage": 40, "recov": 40},
	HARVESTER_LASER: {"damage": 5, "recov": 10},
	TANK_SHOT: {"damage": 3, "recov": 10},
	CHAOS_SHOT: {"damage": 1, "recov": 10}
}

# Shield Variables
var shield_act: bool = false
var shield_conf: bool = false
var shield_recovery_remaining: float = 0.0
# Track individual beams so overlapping sources never stack mobility penalties.
var tractor_pulls: Dictionary[int, Vector2] = {}
var harvester_laser_contacts: Dictionary[int, bool] = {}
var harvester_mobility: float = 1.0

@onready var player_skin: AnimatedSprite2D = $PlayerSkin
@onready var ship_glow: ShipGlowScript = $GlowHalo
@onready var laser_beam: Node2D = $LaserBeam
@onready var muzzle: Marker2D = $Muzzle
@onready var primary1_shot_audio: CombatAudioScript = $primary1_shot_audio
@onready var primary1_muzzle_flash: Primary1Flash = $Muzzle/primary1_muzzle_flash
@onready var dash_trail: CPUParticles2D = $DashTrail
@onready var shield_skin: AnimatedSprite2D = $ShieldSkin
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
var spawn_aim_pending: bool = false
var spawn_cursor: Vector2

# Accept presses only when they have not been consumed by the HUD.
var ui_mouse_press: bool = false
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
var skin_rest_position: Vector2
var glow_rest_position: Vector2
var dash_form_rest_position: Vector2
var dash_blades_rest_position: Vector2
var anchor_heat_added: bool = false
var crosshair: ImageTexture
var alternate_crosshair: ImageTexture
var mode_requests: Array[StringName] = []

## Connect damage, pickup, upgrade and weapon-mode signals; initialize the current mode and effects.
func _ready():
	skin_rest_position = player_skin.position
	glow_rest_position = ship_glow.position
	Signalbus.hit.connect(_on_hit)
	Signalbus.next_wave.connect(_resume_regeneration)
	Signalbus.wave_complete.connect(_pause_regeneration)
	if not Wavecontrol.wave_active:
		_pause_regeneration(0)
	Signalbus.energy.connect(_on_energy)
	Signalbus.mine_hit.connect(_on_mine)
	Signalbus.player_shield.connect(_on_shield)
	Signalbus.ship_upgraded.connect(_on_ship_upgraded)
	Signalbus.upgrades_reset.connect(_on_upgrades_reset)
	Signalbus.shop_open_changed.connect(_on_shop_open_changed)
	Signalbus.enemy_bullet_hit.connect(_on_enemy_bullet_hit)
	Modecontrol.mode_changed.connect(_change_mode)
	_change_mode(Modecontrol.mode)
	_update_screen_size()
	get_viewport().size_changed.connect(_update_screen_size)
	healing_timer.wait_time = healdelay
	wave_last_frame = maxi(0, player_skin.sprite_frames.get_frame_count(&"primary2") - 1)
	laser_last_frame = maxi(0, player_skin.sprite_frames.get_frame_count(&"primary3") - 1)
	_on_shield()
	_refresh_laser_geometry()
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
	dash_form_rest_position = dash_ship_form.position
	dash_blades = DashBlades.new()
	add_child(dash_blades)
	dash_blades_rest_position = dash_blades.position
	crosshair = AimIndicator.crosshair_texture()
	alternate_crosshair = AimIndicator.crosshair_texture(true)
	dash_particles_default = dash_trail.amount
	Settingscontrol.changed.connect(_refresh_visual_preferences)
	_refresh_visual_preferences("particles")
	_set_crosshair(true)


## Refresh cosmetic cursor and dash-trail preferences; never change gameplay or input.
func _refresh_visual_preferences(key: String) -> void:
	if key in ["crosshair", "all"]:
		_set_crosshair(not death and not get_tree().paused and not Shopcontrol.shop_open)
	if key in ["particles", "all"]:
		var count: int = Settingscontrol.particle_count(dash_particles_default)
		dash_trail.amount = maxi(1, count)
		dash_trail.visible = count > 0


## Return the prebuilt crosshair for the selected primary or charged alternate firing mode.
func _selected_crosshair() -> ImageTexture:
	return alternate_crosshair if secondary_alt_active else crosshair

## Apply the selected gameplay cursor or restore the normal UI cursor; skip headless display calls.
func _set_crosshair(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if enabled and Settingscontrol.value("crosshair"):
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

## Place and show the ship facing screen-right until the first aiming or gameplay input.
func start(pos: Vector2) -> void:
	position = pos
	global_rotation = PI * 0.5
	spawn_cursor = get_global_mouse_position()
	spawn_aim_pending = true
	show()

## Apply mode-specific energy cost, delay and visuals; clear unequipped charge and flash state.
func _change_mode(mode: int) -> void:
	if mode != Modecontrol.PRIMARY1:
		primary1_muzzle_flash.stop()
	if mode != Modecontrol.PRIMARY1 and is_instance_valid(dash_ship_form):
		dash_ship_form.set_tucked(false)
	if secondary_charging and secondary_mode != mode:
		_cancel_secondary_charge()
	if mode == Modecontrol.PRIMARY2 and secondary_alt_active:
		# Wave uses an instantaneous right-click pulse, never a latched alternate mode.
		secondary_alt_active = false
		_cancel_secondary_charge()
		_set_crosshair(true)
	if mode != Modecontrol.PRIMARY2:
		charge_time_m1 = 0.0
		frameindex_m1 = 0
	if mode != Modecontrol.PRIMARY3:
		_reset_laser_charge()
	energy_cost = Modecontrol.modes[mode]["energy"]
	delay = Modecontrol.modes[mode]["delay"]
	player_skin.animation = Modecontrol.modes[mode]["skin"]
	shield_skin.animation = Modecontrol.modes[mode]["skin"]
	$Default.set_deferred("polygon", Modecontrol.modes[mode]["collision"])
	ship_glow.match_sprite(player_skin)
	if shield <= 0 or primary3_overheated or shield_recovery_remaining > 0.0 or !shield_conf:
		shield_skin.frame = 7

## Capture a mouse press before GUI callbacks can move, disable or hide its target.
## Also record combat releases over the HUD; a release never toggles alternate mode.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		ui_mouse_press = _mouse_over_combat_ui(event.position)
	if event.is_action_released("fire"):
		fire_held = false
		if secondary_held:
			secondary_held = false
			secondary_released = true

## Return whether a viewport-local point intersects any visible interactive control.
## Ignore decorative HUD elements; include disabled/retracting buttons until offscreen.
func _mouse_over_combat_ui(point: Vector2) -> bool:
	for node: Node in get_viewport().find_children("*", "Control", true, false):
		var control: Control = node as Control
		if control.get_viewport() != get_viewport() or not control.is_visible_in_tree():
			continue
		if not (control is BaseButton or control is Slider or control is ScrollBar
				or control is SpinBox or control is LineEdit or control is TextEdit
				or control is ItemList or control is Tree or control is TabBar):
			continue
		if _control_contains_point(control, point):
			return true
	return false

## Return whether the point lies in the transformed hitbox and every clipping ancestor.
## Account for scaled HUDs, animated tabs and clipped hologram panels.
static func _control_contains_point(control: Control, point: Vector2) -> bool:
	if not Rect2(Vector2.ZERO, control.size).has_point(
			control.get_global_transform_with_canvas().affine_inverse() * point):
		return false
	var ancestor: Node = control
	while ancestor != null and not ancestor is Viewport:
		if ancestor is CanvasItem and (ancestor.modulate.a <= 0.0
				or ancestor == control and ancestor.self_modulate.a <= 0.0):
			return false
		if ancestor is Control and ancestor.clip_contents:
			var local_point: Vector2 = ancestor.get_global_transform_with_canvas().affine_inverse() * point
			if not Rect2(Vector2.ZERO, ancestor.size).has_point(local_point):
				return false
		ancestor = ancestor.get_parent()
	return true


## Accept gameplay presses not handled by the HUD; ignore repeated keyboard events and dead players.
## Left-click drives the selected attack. Right-click toggles charged alternates or pulses in wave.
func _unhandled_input(event: InputEvent) -> void:
	if death or Shopcontrol.shop_open or event.is_echo():
		return
	if event is InputEventMouseButton and event.pressed and ui_mouse_press:
		return
	if event.is_action_pressed("fire"):
		if secondary_alt_active:
			if not secondary_held:
				secondary_held = true
				secondary_requested = true
		elif not secondary_charging and not secondary_requested and not fire_held:
			fire_held = true
			fire_requested = true
	elif event.is_action_pressed("secondary_ability"):
		if Modecontrol.mode == Modecontrol.PRIMARY2:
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
			&"select_primary1", &"select_primary2", &"select_primary3",
			&"next_weapon", &"previous_weapon"
		]:
			if event.is_action_pressed(action):
				# Queue each scroll notch, including multiple events before a physics tick.
				mode_requests.append(action)
				break

## Discard all uncommitted combat presses and charges without stopping a committed dash.
func _clear_combat_input() -> void:
	fire_held = false
	fire_requested = false
	secondary_alt_active = false
	secondary_requested = false
	secondary_held = false
	secondary_released = false
	mode_requests.clear()
	if is_node_ready():
		_cancel_secondary_charge()

## Isolate the shop's input from the still-running simulation and restore the cursor on close.
func _on_shop_open_changed(open: bool) -> void:
	if open:
		_clear_combat_input()
		primary1_shot_audio.stop_thruster()
		aim_indicator.hide()
	else:
		aim_indicator.show()
	_set_crosshair(not open and not death and not get_tree().paused)

## Return to primary mode and clear combat input when pausing or losing focus.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_combat_input()
		if is_node_ready():
			primary1_shot_audio.stop_thruster()
			_set_crosshair(what != NOTIFICATION_PAUSED and not death
				and not get_tree().paused and not Shopcontrol.shop_open)
	elif what == NOTIFICATION_UNPAUSED and is_node_ready() and not death:
		_set_crosshair(not Shopcontrol.shop_open)

## Update living player rotation, dash, movement, cooldown and weapon logic each physics tick.
func _physics_process(delta: float) -> void:
	if death:
		return
	_advance_shield_recovery(delta)
	if not Shopcontrol.shop_open:
		handle_rotation(delta)
	dash_control(delta)
	secondary_control(delta)
	handle_movement(delta)
	shot_timer.advance(delta)
	handle_fire_modes()
	laser_fired_this_tick = false
	if Modecontrol.mode == Modecontrol.PRIMARY3:
		primary3_control(delta)
	elif Modecontrol.mode == Modecontrol.PRIMARY2:
		primary2_control(delta)
	else:
		if fire_requested or (fire_held and Shopcontrol.upgrade_level("primary1_autofire") > 0):
			fire()
	fire_requested = false
	_update_laser_heat(delta)
	# Render one steady beam at the muzzle; moving projectiles still do damage.
	laser_beam.visible = (Modecontrol.mode == Modecontrol.PRIMARY3
		and primary3_firing and laser_fired_this_tick and !primary3_overheated)
	primary1_shot_audio.set_laser_active(Modecontrol.mode == Modecontrol.PRIMARY3
		and primary3_firing and laser_recoil_applied and not primary3_overheated
		and fire_held and (laser_fired_this_tick or energy >= Shopcontrol.laser_energy_cost(
			laser_heat / maxoverheat)), Vector2.UP.rotated(global_rotation))

## Update the contextual cursor and charge animation for a living player.
func _process(delta: float) -> void:
	if death or Shopcontrol.shop_open:
		return
	_update_aim_preview(delta)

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

## Return the maximum full-charge hold duration for the active charged ability.
## A dash holds for three seconds and the gravity anchor holds for five.
func _secondary_max_hold_seconds() -> float:
	return Secondary.DASH_MAX_HOLD_SECONDS if secondary_mode == Modecontrol.PRIMARY1 else (
		Secondary.ANCHOR_MAX_HOLD_SECONDS
	)


## Advance charge while held; after full charge dash holds for three seconds, anchor for five.
## End the dash charge cue when full, and attempt the selected ability once on release/timeout.
func secondary_control(delta: float) -> void:
	if secondary_requested:
		_begin_secondary()
	secondary_requested = false
	if secondary_charging:
		var charge_seconds: float = _secondary_charge_seconds()
		var limit: float = charge_seconds + _secondary_max_hold_seconds()
		if secondary_held and not secondary_released:
			secondary_elapsed = minf(secondary_elapsed + delta, limit)
		if secondary_mode == Modecontrol.PRIMARY1 and secondary_elapsed >= charge_seconds:
			primary1_shot_audio.stop_dash_charge()
		var timed_out: bool = secondary_elapsed >= limit or is_equal_approx(secondary_elapsed, limit)
		if secondary_released or timed_out:
			_finish_secondary()
	secondary_released = false


## End the charge cue and attempt the ability, restoring the shield/input when eligible.
## Successful abilities return to primary; unsuccessful attempts retain the alternate selection.
func _finish_secondary() -> void:
	var fraction: float = clampf(secondary_elapsed / _secondary_charge_seconds(), 0.0, 1.0)
	var selected_mode: int = secondary_mode
	var cursor: Vector2 = get_global_mouse_position()
	secondary_charging = false
	secondary_held = false
	secondary_mode = -1
	var activated: bool = false
	if selected_mode == Modecontrol.PRIMARY1:
		primary1_shot_audio.stop_dash_charge()
		activated = _try_start_dash(cursor, fraction)
		if not activated:
			_shield_act()
	elif selected_mode == Modecontrol.PRIMARY3:
		activated = _try_launch_anchor(cursor, fraction)
		_shield_act()
	if activated:
		secondary_alt_active = false
		_set_crosshair(true)
	secondary_elapsed = 0.0
	charge_animation_elapsed = 0.0
	_reset_charge_shake()
	charge_ball.hide()
	_update_aim_preview()


## Begin an eligible mode-specific secondary; ignore requests during primary fire or cooldown.
## Dash and anchor suppress the shield; Dash also starts its visual configuration and charge cue.
func _begin_secondary() -> void:
	if death or secondary_charging or dashing or fire_held or fire_requested:
		return
	match Modecontrol.mode:
		Modecontrol.PRIMARY1:
			if dash_cooldown or energy < Secondary.DASH_ENERGY_COST:
				return
			secondary_mode = Modecontrol.PRIMARY1
			secondary_charging = true
			secondary_elapsed = 0.0
			charge_animation_elapsed = 0.0
			_shield_deact()
			dash_ship_form.set_tucked(true)
			primary1_shot_audio.start_dash_charge()
			if Shopcontrol.bought_blades:
				dash_blades.show_charge(0.0)
		Modecontrol.PRIMARY3:
			if (not Shopcontrol.bought_primary3 or primary3_overheated or gravity_cooldown > 0.0
					or is_instance_valid(gravity_anchor)):
				return
			if not _can_afford_secondary(_anchor_energy_cost()):
				return
			secondary_mode = Modecontrol.PRIMARY3
			secondary_charging = true
			secondary_elapsed = 0.0
			charge_animation_elapsed = 0.0
			_shield_deact()

## Check available energy without spending it; signal the existing HUD warning if insufficient.
## Requires a nonnegative ability cost; returns true only when that cost is affordable.
func _can_afford_secondary(cost: int) -> bool:
	if energy < cost:
		Signalbus.energy_low.emit()
		return false
	return true


## Deduct a validated secondary activation cost and notify the HUD (not the pickup signal).
## Requires sufficient energy and a nonnegative cost; only call on committed activations.
func _spend_secondary_energy(cost: int) -> void:
	energy -= cost
	Savecontrol.add_stat("energy_consumed", cost)
	Savecontrol.add_stat(Savecontrol.ALTERNATE_STATS[Modecontrol.mode], 1)
	Signalbus.secondary_energy_spent.emit()


## Activate one wave-mode pulse if ready and affordable; leave primary fire and movement unchanged.
## Returns false without spending energy, creating an effect or starting cooldown when unavailable.
func _try_repulsion_pulse() -> bool:
	if (death or not Shopcontrol.bought_primary2 or Modecontrol.mode != Modecontrol.PRIMARY2
			or pulse_cooldown > 0.0 or dashing):
		return false
	if not _can_afford_secondary(_pulse_energy_cost()):
		return false
	_spend_secondary_energy(_pulse_energy_cost())
	pulse_cooldown = Secondary.PULSE_COOLDOWN * Shopcontrol.reduction("alternate2_cooldown", 0.1)
	var pulse: RepulsionPulse = RepulsionPulse.new()
	pulse.configure(global_position)
	add_child(pulse)
	Signalbus.combat_sound.emit(&"alternate2", global_position, self)
	return true

## Cancel unfinished or queued secondary input without spending energy or starting cooldown.
## Stop charge audio, restore shield/ship form, hide visuals and require a new left-click.
func _cancel_secondary_charge() -> void:
	if is_instance_valid(primary1_shot_audio):
		primary1_shot_audio.stop_dash_charge()
	var dropped_shield: bool = secondary_charging
	secondary_requested = false
	secondary_held = false
	secondary_released = false
	secondary_charging = false
	secondary_mode = -1
	secondary_elapsed = 0.0
	charge_animation_elapsed = 0.0
	if is_instance_valid(charge_ball):
		_reset_charge_shake()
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
	var multiplier: float = Shopcontrol.increase("alternate1_distance", 0.1)
	var minimum: float = Secondary.DASH_MIN_DISTANCE * multiplier
	var maximum: float = Secondary.DASH_MAX_DISTANCE * multiplier
	if mode == Modecontrol.PRIMARY3:
		multiplier = Shopcontrol.increase("alternate3_distance", 0.1)
		minimum = Secondary.ANCHOR_MIN_DISTANCE * multiplier
		maximum = Secondary.ANCHOR_MAX_DISTANCE * multiplier
	return Secondary.destination(
		global_position, direction, Secondary.charge_distance(fraction, minimum, maximum),
		screen_size
	)

## Return remaining/total cooldown seconds for the selected mode, independent of other modes.
func _current_secondary_cooldown() -> Vector2:
	match Modecontrol.mode:
		Modecontrol.PRIMARY1:
			return Vector2(dash_cooldown_remaining, DASH_COOLDOWN * Shopcontrol.reduction("alternate1_cooldown", 0.1))
		Modecontrol.PRIMARY2:
			return Vector2(pulse_cooldown, Secondary.PULSE_COOLDOWN * Shopcontrol.reduction("alternate2_cooldown", 0.1))
		Modecontrol.PRIMARY3:
			return Vector2(gravity_cooldown, Secondary.ANCHOR_COOLDOWN * Shopcontrol.reduction("alternate3_cooldown", 0.1))
	return Vector2.ZERO

## Update a charged ability preview or the selected secondary's cooldown around the cursor.
## Animate both charging ships; visual shake grows during the full-charge hold.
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
	var fraction: float = clampf(secondary_elapsed / _secondary_charge_seconds(), 0.0, 1.0)
	var target: Vector2 = secondary_destination(cursor, fraction, secondary_mode)
	var radius: float = 0.0
	if secondary_mode == Modecontrol.PRIMARY3:
		radius = Secondary.ANCHOR_RADIUS * Shopcontrol.increase("alternate3_radius", 0.1)
	var preview_origin: Vector2 = global_position
	charge_animation_elapsed += delta
	_update_charge_shake(fraction)
	if secondary_mode == Modecontrol.PRIMARY3:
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

## Offset the charging ship art, glow and ability visuals as the full-charge hold progresses.
## The muzzle, ship collision, aiming preview and physical position remain unchanged.
func _update_charge_shake(fraction: float) -> void:
	var held: float = clampf(
		(secondary_elapsed - _secondary_charge_seconds()) / _secondary_max_hold_seconds(),
		0.0, 1.0
	)
	var amplitude: float = fraction * (2.0 + held * 3.0)
	var jitter: Vector2 = Vector2(
		sin(charge_animation_elapsed * 78.0), cos(charge_animation_elapsed * 93.0)
	) * amplitude
	player_skin.position = skin_rest_position + jitter
	ship_glow.position = glow_rest_position + jitter
	if secondary_mode == Modecontrol.PRIMARY1:
		# The blades are cosmetic during charge, and reset before the swept hitbox is active.
		dash_ship_form.position = dash_form_rest_position + jitter
		dash_blades.position = dash_blades_rest_position + jitter
	else:
		charge_ball.charge_shake = jitter.rotated(global_rotation)


## Restore the original visual positions after release or cancellation; no physical nodes move.
func _reset_charge_shake() -> void:
	player_skin.position = skin_rest_position
	ship_glow.position = glow_rest_position
	if is_instance_valid(dash_ship_form):
		dash_ship_form.position = dash_form_rest_position
	if is_instance_valid(dash_blades):
		dash_blades.position = dash_blades_rest_position
	charge_ball.charge_shake = Vector2.ZERO


## Start a cursor-directed dash with the launch sound, tucked form, range and optional blade damage.
## Returns false without consuming energy if unavailable; blades do not gate mobility.
func _try_start_dash(cursor_position: Vector2, fraction: float = 1.0) -> bool:
	if (death or Modecontrol.mode != Modecontrol.PRIMARY1 or dashing or dash_cooldown
			or energy < Secondary.DASH_ENERGY_COST):
		return false
	dash_direction = Secondary.aim_direction(global_position, cursor_position, global_rotation)
	var distance: float = Secondary.charge_distance(
		fraction, Secondary.DASH_MIN_DISTANCE, Secondary.DASH_MAX_DISTANCE
	) * Shopcontrol.increase("alternate1_distance", 0.1)
	_spend_secondary_energy(Secondary.DASH_ENERGY_COST)
	dashing = true
	dash_cooldown = true
	dash_time_remaining = distance / _dash_speed()
	dash_cooldown_remaining = DASH_COOLDOWN * Shopcontrol.reduction("alternate1_cooldown", 0.1)
	_shield_deact()
	dash_ship_form.set_tucked(true)
	if Shopcontrol.bought_blades:
		dash_blades.begin_dash(fraction)
	else:
		dash_blades.end_dash()
	primary1_shot_audio.play_dash_launch(dash_direction, fraction)
	Signalbus.dash.emit()
	return true

## Move the committed dash and sweep the active blades; restore the normal ship form and shield.
## Clamp travel before the sweep; no target is damaged twice per burst.
## Clamp exit velocity to the current normal mobility cap, without weakening the dash itself.
func _move_dash(delta: float) -> void:
	var time_step: float = minf(delta, dash_time_remaining)
	velocity = dash_direction * _dash_speed()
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
		velocity = velocity.limit_length(max_speed * harvester_mobility)
		if shield_conf:
			_shield_act()

## Launch one non-damaging gravity anchor toward the charged destination; reject unavailable launches.
## Reject insufficient energy, heat capacity or lockout without costs.
## Successful throws consume energy once and add heat and recoil.
func _try_launch_anchor(cursor_position: Vector2, fraction: float) -> bool:
	if (death or not Shopcontrol.bought_primary3 or Modecontrol.mode != Modecontrol.PRIMARY3
			or gravity_cooldown > 0.0 or primary3_overheated):
		return false
	if is_instance_valid(gravity_anchor):
		return false
	if not _can_afford_secondary(_anchor_energy_cost()):
		return false
	var heat_cost: float = maxoverheat * Secondary.ANCHOR_HEAT_FRACTION * Shopcontrol.reduction("alternate3_heat", 0.08)
	var new_heat: float = laser_heat + heat_cost
	if new_heat > maxoverheat and not is_equal_approx(new_heat, maxoverheat):
		return false
	_spend_secondary_energy(_anchor_energy_cost())
	var target: Vector2 = secondary_destination(cursor_position, fraction, Modecontrol.PRIMARY3)
	var launch_direction: Vector2 = charge_ball.global_position.direction_to(target)
	if launch_direction.is_zero_approx():
		launch_direction = Secondary.aim_direction(global_position, cursor_position, global_rotation)
	gravity_anchor = GravityAnchor.new()
	# Start at the visibly charged ball, but preserve the original center-based range and timing.
	gravity_anchor.configure(
		charge_ball.global_position, target, global_position.distance_to(target),
		fraction, charge_animation_elapsed
	)
	charge_ball.hide()
	add_child(gravity_anchor)
	Signalbus.combat_sound.emit(&"alternate3", global_position, self)
	gravity_cooldown = Secondary.ANCHOR_COOLDOWN * Shopcontrol.reduction("alternate3_cooldown", 0.1)
	velocity -= launch_direction * ANCHOR_RECOIL_SPEED
	laser_heat = minf(maxoverheat, new_heat)
	anchor_heat_added = true
	if is_equal_approx(laser_heat, maxoverheat):
		laser_heat = maxoverheat
		_enter_overheat()
	return true

## Apply a purchased upgrade to the live player; other tracks use catalogue values at activation.
func _on_ship_upgraded(id: String) -> void:
	match id:
		"unlock_shield":
			_on_shield()
		"move_speed":
			max_speed = BASE_MAX_SPEED * Shopcontrol.increase(id, 0.08)
		"acceleration":
			acceleration = PlayerControlsScript.GLIDE_ACCELERATION * Shopcontrol.increase(id, 0.12)
		"hull_regen":
			healing_timer.wait_time = healdelay / Shopcontrol.increase(id, 0.15)
		"heat_capacity":
			maxoverheat = BASE_HEAT_CAPACITY * Shopcontrol.increase(id, 0.1)
		"primary3_range":
			_refresh_laser_geometry()
		"hull":
			max_health += 10
			health += 10
			_check_hull_death()
		"shield":
			max_shield += 5
			shield += 5
			_shield_act()

## Restore the affected cached live stats after sandbox refunds; preserve unrelated state.
## Capacity reductions clamp current resources rather than healing or refilling the ship.
func _on_upgrades_reset(ids: Array[String]) -> void:
	if "hull" in ids:
		max_health = BASE_HULL
		health = mini(health, max_health)
	if "unlock_shield" in ids:
		shield_conf = false
		shield_act = false
		shield = 0
		max_shield = 0
		shield_skin.hide()
		shield_regen_timer.stop()
	elif "shield" in ids:
		max_shield = 25
		shield = mini(shield, max_shield)
	if "move_speed" in ids:
		max_speed = BASE_MAX_SPEED
	if "acceleration" in ids:
		acceleration = PlayerControlsScript.GLIDE_ACCELERATION
	if "hull_regen" in ids:
		healing_timer.wait_time = healdelay
		if not healing_timer.is_stopped():
			healing_timer.start()
	if "heat_capacity" in ids:
		maxoverheat = BASE_HEAT_CAPACITY
		laser_heat = minf(laser_heat, maxoverheat)
		if laser_heat >= maxoverheat and not primary3_overheated:
			_enter_overheat()
	if "primary3_range" in ids:
		_refresh_laser_geometry()
	if "unlock_primary2" in ids:
		pulse_cooldown = 0.0
		for child: Node in get_children():
			if child is RepulsionPulse:
				child.process_mode = Node.PROCESS_MODE_DISABLED
				child.queue_free()
	if "unlock_primary3" in ids:
		gravity_cooldown = 0.0
		if is_instance_valid(gravity_anchor):
			gravity_anchor.process_mode = Node.PROCESS_MODE_DISABLED
			gravity_anchor.queue_free()
		gravity_anchor = null
		laser_heat = 0.0
		primary3_overheated = false
		shield_recovery_remaining = 0.0
		_reset_laser_charge()
		_shield_act()
	if "unlock_blades" in ids:
		dash_blades.end_dash()

## Activate the purchased shield configuration once when available.
func _on_shield() -> void:
	if Shopcontrol.bought_shield and not shield_conf:
		shield_conf = true
		max_shield = 25 + 5 * Shopcontrol.upgrade_level("shield")
		shield = max_shield
		shield_skin.show()
		_shield_act()
	elif not Shopcontrol.bought_shield:
		shield_skin.hide()

## Deactivate an active nonempty shield and play its animation.
func _shield_deact() -> void:
	if shield_act and shield > 0:
		shield_act = false
		shield_skin.play()

## Restore a configured, nonempty shield unless dashing, charging a secondary or overheated.
## This also guards automatic recharge and the primary laser's idle shield recovery.
func _shield_act() -> void:
	if Modecontrol.mode == Modecontrol.PRIMARY3 and fire_held:
		return
	if (shield_conf and not shield_act and shield > 0 and not primary3_overheated
		and shield_recovery_remaining <= 0.0 and not dashing and not secondary_charging):
		shield_act = true
		shield_skin.play_backwards()

## Add pickup energy scaled by the current shop energy multiplier.
func _on_energy() -> void:
	var amount: int = int(BASE_PICKUP_ENERGY * Shopcontrol.energy_multi)
	energy += amount
	Savecontrol.add_stat("energy_collected", amount)
	Signalbus.combat_sound.emit(&"energy", global_position, self)

## Apply the basic enemy contact damage type.
func _on_hit() -> void:
	damage_taken(BASIC, Signalbus.contact_position, Signalbus.contact_direction,
		Signalbus.contact_enemy)

## Apply railgun projectile damage.
func _on_enemy_bullet_hit() -> void:
	damage_taken(RAILGUN, Signalbus.contact_position, Signalbus.contact_direction,
		Signalbus.contact_enemy)

## Apply explosive mine damage.
func _on_mine() -> void:
	damage_taken(EXPLOSIVE, Signalbus.contact_position, Signalbus.contact_direction,
		Signalbus.contact_enemy)

## Apply the registered damage type to the active shield or hull, updating recovery and visuals.
## Hard campaigns double incoming damage. A Harvester laser still consumes the entire
## active shield in its first hit, without spillover.
## Ignore damage after death; a retracted shield provides no protection. Optional world
## source and travel vectors position audio, visual effects and additive SPEAR knockback.
## Hull damage alone refreshes a short slowdown; shield impacts never change thrust.
## Beam and mine audio cues are handled by their owning effects.
func damage_taken(type: int, source: Vector2 = Vector2.INF,
		travel: Vector2 = Vector2.ZERO, attacker: Dictionary = {}) -> void:
	if death:
		return
	var damage: int = int(rdtype[type]["damage"]) * Savecontrol.damage_multiplier()
	if shield > 0 and shield_act:
		var actual_damage: int = shield if type == HARVESTER_LASER else mini(shield, damage)
		shield = 0 if type == HARVESTER_LASER else maxi(0, shield - damage)
		Savecontrol.add_stat("damage_taken", actual_damage)
		damage_readout = DamageNumber.record(self, damage_readout, actual_damage, true)
		var outward: Vector2 = _impact_normal(source, travel)
		var color: Color = Impact.SHIELD_BLUE
		if type in [RAILGUN, EXPLOSIVE, HARVESTER_LASER, TANK_SHOT, CHAOS_SHOT]:
			color = Impact.RAILGUN_VIOLET
		Impact.spawn(get_parent(), _surface_point(outward, 5.0), outward, color,
			maxi(damage, actual_damage), true, shield == 0, true)
		Signalbus.combat_sound.emit(&"shield_break" if shield == 0 else &"shield_impact",
			_surface_point(outward, 5.0), self)
		shield_regen_timer.start(SHIELD_REGEN_SECONDS * Shopcontrol.reduction("shield_delay", 0.1))
		if shield == 0:
			shield_act = false
			shield_skin.play()
	else:
		var previous_health: int = health
		health = maxi(0, health - damage)
		if health < previous_health:
			if (hull_slow_remaining <= 0.0 and not dashing
					and harvester_mobility > HULL_HIT_SPEED_MULTIPLIER):
				velocity *= HULL_HIT_SPEED_MULTIPLIER / harvester_mobility
			hull_slow_remaining = HULL_HIT_SLOW_SECONDS
		Savecontrol.add_stat("damage_taken", previous_health - health)
		if health == 0:
			fatal_enemy = attacker.duplicate()
			fatal_attack = ["Contact Kill", "Railgun projectile", "Void bomb",
				"Energy laser", "Tank projectile", "Chaos Mine projectile"][type]
		damage_readout = DamageNumber.record(self, damage_readout, previous_health - health, false)
		if type in [BASIC, TANK_SHOT, CHAOS_SHOT]:
			Signalbus.combat_sound.emit(&"contact" if type == BASIC else &"impact",
				_surface_point(_impact_normal(source, travel), 2.0), self)
		if type == RAILGUN:
			var heading: Vector2 = travel.normalized()
			if heading.is_zero_approx():
				heading = -_impact_normal(source, travel)
			Signalbus.combat_sound.emit(&"penetration", _penetration_exit(source, heading), self)
			Impact.spawn(get_parent(), _penetration_exit(source, heading), heading,
				Impact.RAILGUN_VIOLET, damage, false, false, true)
		hit_timer = maxf(hit_timer, float(rdtype[type]["recov"]))
		healing_timer.start()
		_check_hull_death()
	if type == RAILGUN and not death:
		var heading: Vector2 = travel.normalized()
		if heading.is_zero_approx():
			heading = -_impact_normal(source, travel)
		spear_knockback += heading * SPEAR_KNOCKBACK_SPEED

## Determine the outward direction from a world damage source, falling back to the
## incoming trajectory or ship's forward direction when no contact location is available.
func _impact_normal(source: Vector2, travel: Vector2) -> Vector2:
	var normal: Vector2 = global_position.direction_to(source) if source.is_finite() else Vector2.ZERO
	if normal.is_zero_approx():
		normal = -travel.normalized()
	return normal if not normal.is_zero_approx() else Vector2.UP.rotated(global_rotation)


## Locate the outermost boundary of the current authored hull along a world-space ray.
## Offset slightly beyond the hull for the shield or penetration exit art, not collision.
func _surface_point(outward: Vector2, margin: float) -> Vector2:
	var polygon: PackedVector2Array = Modecontrol.modes[Modecontrol.mode]["collision"]
	var direction: Vector2 = outward.rotated(-global_rotation)
	var finish: Vector2 = direction * 200.0
	var distance: float = 0.0
	for index: int in polygon.size():
		var point: Variant = Geometry2D.segment_intersects_segment(Vector2.ZERO, finish,
			polygon[index], polygon[(index + 1) % polygon.size()])
		if point != null:
			distance = maxf(distance, point.length())
	return global_position + outward * (maxf(12.0, distance) + margin)


## Find the furthest hull-boundary intersection on the projectile's actual travel line.
## A grazing capsule contact may miss the centerline; use the directional hull edge then.
func _penetration_exit(source: Vector2, travel: Vector2) -> Vector2:
	if not source.is_finite():
		return _surface_point(travel, 1.0)
	var segment_start: Vector2 = to_local(source - travel * 250.0)
	var finish: Vector2 = to_local(source + travel * 250.0)
	var polygon: PackedVector2Array = Modecontrol.modes[Modecontrol.mode]["collision"]
	var exit_point: Vector2 = Vector2.INF
	var furthest: float = -1.0
	for index: int in polygon.size():
		var point: Variant = Geometry2D.segment_intersects_segment(segment_start, finish,
			polygon[index], polygon[(index + 1) % polygon.size()])
		if point != null and segment_start.distance_squared_to(point) > furthest:
			furthest = segment_start.distance_squared_to(point)
			exit_point = point
	if exit_point.is_finite():
		return to_global(exit_point) + travel
	return _surface_point(travel, 1.0)


## If hull health is depleted, snapshot the visible hull, stop active effects and audio, hide its
## live artwork, then emit player death exactly once. The detached wreck is cosmetic.
func _check_hull_death() -> void:
	if health <= 0 and not death:
		death = true
		primary1_shot_audio.stop()
		primary1_muzzle_flash.stop()
		if dash_ship_form.visible and dash_ship_form.texture != null:
			var texture: Texture2D = dash_ship_form.texture
			var origin: Vector2 = dash_ship_form.offset - texture.get_size() * 0.5
			destruction = Destruction.from_texture(get_parent(), texture,
				dash_ship_form.global_transform, origin, velocity, Impact.SHIELD_BLUE, true)
		else:
			destruction = Destruction.from_sprite(get_parent(), player_skin, velocity,
				Impact.SHIELD_BLUE, true)
		harvester_laser_contacts.clear()
		tractor_pulls.clear()
		harvester_mobility = 1.0
		_cancel_secondary_charge()
		dash_blades.end_dash()
		dash_ship_form.set_tucked(false)
		_set_crosshair(false)
		dash_trail.emitting = false
		laser_beam.visible = false
		player_skin.hide()
		ship_glow.hide()
		shield_skin.hide()
		dash_ship_form.hide()
		healing_timer.stop()
		shield_regen_timer.stop()
		Signalbus.player_death.emit()

## Cancel any active gravity well or pulse and release its references, without changing cooldowns.
## Used by sandbox cleanup; normal combat effects finish through their existing lifecycles.
func clear_active_secondary_effects() -> void:
	for child: Node in get_children():
		if child is GravityAnchor or child is RepulsionPulse:
			child.process_mode = Node.PROCESS_MODE_DISABLED
			child.queue_free()
	gravity_anchor = null


## Restore stock live stats after the sandbox shop has cleared all progression.
## Reset mode, combat state and test energy while preserving the ship and arena.
func reset_progression_for_sandbox(energy_amount: int) -> void:
	max_health = BASE_HULL
	max_shield = 0
	max_speed = BASE_MAX_SPEED
	acceleration = PlayerControlsScript.GLIDE_ACCELERATION
	maxoverheat = BASE_HEAT_CAPACITY
	healing_timer.wait_time = healdelay
	shield_regen_timer.wait_time = SHIELD_REGEN_SECONDS
	_refresh_laser_geometry()
	Modecontrol.set_mode(Modecontrol.PRIMARY1)
	reset_for_sandbox(energy_amount)

## Restore a sandbox ship in place, including a destroyed ship, without replacing its live node.
## Keeps the selected weapon, position, capacities and enemy/HUD references; resets combat state
## and stops any remaining shot audio and muzzle flash.
func reset_for_sandbox(energy_amount: int) -> void:
	primary1_shot_audio.stop()
	primary1_muzzle_flash.stop()
	if is_instance_valid(destruction):
		destruction.queue_free()
		destruction = null
	death = false
	player_skin.show()
	ship_glow.show()
	dash_ship_form.set_tucked(false)
	harvester_laser_contacts.clear()
	tractor_pulls.clear()
	harvester_mobility = 1.0
	hull_slow_remaining = 0.0
	spear_knockback = Vector2.ZERO
	fire_held = false
	fire_requested = false
	secondary_alt_active = false
	mode_requests.clear()
	dashing = false
	dash_time_remaining = 0.0
	dash_cooldown = false
	dash_cooldown_remaining = 0.0
	gravity_cooldown = 0.0
	pulse_cooldown = 0.0
	primary3_overheated = false
	shield_recovery_remaining = 0.0
	_cancel_secondary_charge()
	clear_active_secondary_effects()
	dash_trail.emitting = false
	velocity = Vector2.ZERO
	laser_heat = 0.0
	laser_fired_this_tick = false
	anchor_heat_added = false
	laser_aim_recovering = false
	laser_release_elapsed = 0.0
	_reset_laser_charge()
	charge_time_m1 = 0.0
	frameindex_m1 = 0
	shot_timer.remaining = 0.0
	health = max_health
	shield = max_shield
	energy = maxi(0, energy_amount)
	hit_timer = 0.0
	healing_timer.stop()
	shield_regen_timer.stop()
	shield_conf = Shopcontrol.bought_shield
	shield_act = shield_conf and shield > 0
	shield_skin.visible = shield_conf
	player_skin.stop()
	player_skin.animation = Modecontrol.modes[Modecontrol.mode]["skin"]
	player_skin.frame = 0
	shield_skin.stop()
	shield_skin.animation = Modecontrol.modes[Modecontrol.mode]["skin"]
	shield_skin.frame = 0 if shield_act else 7
	_set_crosshair(true)
	_update_aim_preview()


## Advance the damage-delay timer or heal hull toward max_health.
## Stop the healing timer at capacity and check the live hull for death.
func _on_healing_timer_timeout() -> void:
	if not Wavecontrol.wave_active and not Wavecontrol.sandbox_mode:
		return
	var before: int = health
	# A restored timer can have a shorter first interval than its normal cadence.
	healing_timer.wait_time = healdelay / Shopcontrol.increase("hull_regen", 0.15)
	if hit_timer > 0:
		hit_timer -= 1
	elif health < max_health:
		health += healing_amount
	if health >= max_health:
		health = max_health
		healing_timer.stop()
	Savecontrol.add_stat("hull_healed", health - before)
	_check_hull_death()

## Regenerate shield toward max_shield, stop the timer at capacity and attempt activation.
func _on_shield_regen_timeout() -> void:
	if not Wavecontrol.wave_active and not Wavecontrol.sandbox_mode:
		return
	var before: int = shield
	if not shield_conf:
		shield_regen_timer.stop()
		return
	if shield < max_shield:
		shield += 5
	if shield >= max_shield:
		shield = max_shield
		shield_regen_timer.stop()
	else:
		shield_regen_timer.start(SHIELD_REGEN_SECONDS / Shopcontrol.increase("shield_regen", 0.15))
	Savecontrol.add_stat("shield_recovered", shield - before)
	if before == 0 and shield > 0:
		Signalbus.combat_sound.emit(&"shield_recharge", global_position, self)
	_shield_act()

# Mobility functions -------------------------------------------------------------------
## Keep the initial right-facing heading until the player moves the cursor, moves or attacks.
## Thereafter aim at the cursor, preserving the laser turn cap and recovery. Delta is elapsed time.
func handle_rotation(delta: float) -> void:
	if spawn_aim_pending:
		var moving: bool = not Input.get_vector(
			"strafe_left", "strafe_right", "move_forward", "move_backward").is_zero_approx()
		var attacking: bool = fire_held or fire_requested or secondary_alt_active or secondary_requested
		if not moving and not attacking and get_global_mouse_position().is_equal_approx(spawn_cursor):
			return
		spawn_aim_pending = false
	var cursor_heading: float = PlayerControlsScript.aim_rotation(
		global_position, get_global_mouse_position(), global_rotation
	)
	if Modecontrol.mode != Modecontrol.PRIMARY3:
		# Default and wave weapons retain immediate cursor aiming.
		laser_aim_recovering = false
		laser_release_elapsed = 0.0
		global_rotation = cursor_heading
	elif fire_held and !primary3_overheated:
		# Keep the laser's deliberately heavy turning during charge and fire.
		laser_aim_recovering = true
		laser_release_elapsed = 0.0
		var charge_fraction: float = charge_time_m2 / _laser_charge_seconds()
		var max_turn_rate: float = PlayerControlsScript.laser_turn_rate(
			charge_fraction
		) * Shopcontrol.increase("primary3_turn", 0.1)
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

## Register or release one touching Harvester beam by instance ID; multiple beams do not stack.
## Entering contact immediately reduces existing normal movement in the same proportion as thrust.
## Dashes are unaffected; no new contact can be registered after death.
func set_harvester_laser_contact(source: Node, touching: bool) -> void:
	var source_id: int = source.get_instance_id()
	if not touching or death:
		harvester_laser_contacts.erase(source_id)
		return
	harvester_laser_contacts[source_id] = true
	if harvester_mobility > HARVESTER_LASER_MOVE_MULTIPLIER:
		if not dashing:
			var current_mobility: float = harvester_mobility
			if hull_slow_remaining > 0.0:
				current_mobility = minf(current_mobility, HULL_HIT_SPEED_MULTIPLIER)
			velocity *= minf(current_mobility, HARVESTER_LASER_MOVE_MULTIPLIER) / current_mobility
		harvester_mobility = HARVESTER_LASER_MOVE_MULTIPLIER


## Update the nonstacking contact penalty; recover linearly to full speed in 0.25 seconds.
## Delta is nonnegative active physics time. Never changes committed dash speed.
func _advance_harvester_mobility(delta: float) -> void:
	if not harvester_laser_contacts.is_empty():
		harvester_mobility = HARVESTER_LASER_MOVE_MULTIPLIER
	else:
		var recovery_rate: float = (1.0 - HARVESTER_LASER_MOVE_MULTIPLIER) / (
			HARVESTER_LASER_RECOVERY
		)
		harvester_mobility = move_toward(harvester_mobility, 1.0, recovery_rate * delta)


## Register or remove a live DREADNAUGHT's separate world-space tractor velocity.
## Multiple beams combine without replacing movement input or committed Dash travel.
func set_tractor_pull(source: Node, pull: Vector2) -> void:
	if not is_instance_valid(source):
		return
	var id: int = source.get_instance_id()
	if pull.is_zero_approx():
		tractor_pulls.erase(id)
	else:
		tractor_pulls[id] = pull


## Return the sum of live tractor forces and discard freed source IDs.
func _tractor_velocity() -> Vector2:
	var combined: Vector2 = Vector2.ZERO
	for id: int in tractor_pulls.keys():
		if is_instance_id_valid(id):
			combined += tractor_pulls[id]
		else:
			tractor_pulls.erase(id)
	return combined.limit_length(320.0)


## Apply screen-axis WASD motion, committed dash travel or a stationary secondary charge.
## Laser charge/fire, hull hits and Harvester contact reduce normal thrust. Glide
## preserves momentum; a SPEAR impulse adds a decaying world-space displacement
## independently of the player's steering, even during a dash or stationary charge.
func handle_movement(delta: float) -> void:
	_advance_harvester_mobility(delta)
	var thrust_level: float = 0.0
	if dashing:
		_move_dash(delta)
	elif secondary_charging:
		velocity = Vector2.ZERO
	else:
		# Movement follows the arena axes independently of cursor-facing rotation.
		var input_vector: Vector2 = Vector2.ZERO
		if not Shopcontrol.shop_open:
			input_vector = Input.get_vector(
				"strafe_left", "strafe_right", "move_forward", "move_backward"
			)
		var movement_direction: Vector2 = PlayerControlsScript.screen_move_direction(input_vector)
		var movement_speed: float = max_speed * harvester_mobility
		if hull_slow_remaining > 0.0:
			movement_speed = max_speed * minf(harvester_mobility, HULL_HIT_SPEED_MULTIPLIER)
		if Modecontrol.mode == Modecontrol.PRIMARY3 and fire_held and not primary3_overheated:
			movement_speed *= LASER_MOVE_MULTIPLIER
		var target_velocity: Vector2 = movement_direction * movement_speed
		# Propulsion sound follows commanded thrust and builds with the normal glide speed.
		# External force and dash travel cannot activate the normal engine cue.
		var speed_fraction: float = clampf(velocity.length() / maxf(movement_speed, 1.0),
			0.0, 1.0)
		thrust_level = movement_direction.length() * lerpf(0.45, 1.0, speed_fraction)
		velocity = PlayerControlsScript.glide_velocity(
			velocity, target_velocity, acceleration, delta
		)
		move_and_slide()
	primary1_shot_audio.set_thrust_level(thrust_level)
	if not dashing and not tractor_pulls.is_empty():
		move_and_collide(_tractor_velocity() * delta)
	if not spear_knockback.is_zero_approx():
		# This adds displacement without replacing the existing steering velocity.
		move_and_collide(spear_knockback * delta)
		spear_knockback = spear_knockback.move_toward(Vector2.ZERO, SPEAR_KNOCKBACK_DECAY * delta)
	hull_slow_remaining = maxf(0.0, hull_slow_remaining - delta)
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
	var available: Array[int] = [Modecontrol.PRIMARY1]
	if Shopcontrol.bought_primary2:
		available.append(Modecontrol.PRIMARY2)
	if Shopcontrol.bought_primary3:
		available.append(Modecontrol.PRIMARY3)
	for action: StringName in mode_requests:
		var selected: int = Modecontrol.mode
		match action:
			&"select_primary1":
				selected = Modecontrol.PRIMARY1
			&"select_primary2":
				selected = Modecontrol.PRIMARY2
			&"select_primary3":
				selected = Modecontrol.PRIMARY3
			&"next_weapon":
				selected = PlayerControlsScript.cycle_mode(available, selected, 1)
			&"previous_weapon":
				selected = PlayerControlsScript.cycle_mode(available, selected, -1)
		if selected in available:
			Modecontrol.set_mode(selected)
	mode_requests.clear()

var frameindex_m2: int = 0
var primary3_firing: bool = false
var primary3_overheated: bool = false
var charge_time_m2: float = 0.0

## Hide the laser and reset firing, charge, recoil and animation-frame state.
func _reset_laser_charge() -> void:
	laser_beam.visible = false
	if is_instance_valid(primary1_shot_audio):
		primary1_shot_audio.set_laser_active(false, Vector2.UP.rotated(global_rotation))
	primary3_firing = false
	laser_recoil_applied = false
	charge_time_m2 = 0.0
	frameindex_m2 = 0

## Enter thermal lockout for any source of heat; suppress the shield until recovery completes.
func _enter_overheat() -> void:
	primary3_overheated = true
	shield_recovery_remaining = 0.0
	_shield_deact()
	_reset_laser_charge()
	if Modecontrol.mode == Modecontrol.PRIMARY3:
		player_skin.play("primary3_cooldown")


## Advance the shield-only post-overheat delay; restore the shield when otherwise eligible.
func _advance_shield_recovery(delta: float) -> void:
	if shield_recovery_remaining <= 0.0:
		return
	shield_recovery_remaining = maxf(0.0, shield_recovery_remaining - delta)
	if shield_recovery_remaining <= 0.0:
		_shield_act()


## Accumulate laser heat and cool otherwise, independent of equipped mode.
## Ending lockout immediately unlocks weapons, but shield recovery takes another 1.5 seconds.
func _update_laser_heat(delta: float) -> void:
	if laser_fired_this_tick:
		var heat_rate: float = LASER_HEAT_PER_SECOND * Shopcontrol.reduction("heat_generation", 0.08)
		laser_heat = minf(maxoverheat, laser_heat + heat_rate * delta)
		if laser_heat >= maxoverheat:
			_enter_overheat()
	elif not anchor_heat_added:
		var cooling_rate: float = LASER_COOL_PER_SECOND * Shopcontrol.increase("cooling", 0.12)
		laser_heat = maxf(0.0, laser_heat - cooling_rate * delta)
	anchor_heat_added = false
	if primary3_overheated and laser_heat <= 0.0:
		primary3_overheated = false
		shield_recovery_remaining = OVERHEAT_SHIELD_RECOVERY
		_reset_laser_charge()
		if Modecontrol.mode == Modecontrol.PRIMARY3:
			player_skin.animation = "primary3"
			player_skin.frame = 0

## Advance laser charge/fire and shield state, respecting overheat lockout.
## Apply one backward impulse on the first successful shot of each firing cycle.
func primary3_control(delta: float) -> void:
	if primary3_overheated:
		if player_skin.animation != "primary3_cooldown":
			player_skin.play("primary3_cooldown")
		return
	if fire_held:
		if shield > 0:
			_shield_deact()
		charge_time_m2 = minf(_laser_charge_seconds(), charge_time_m2 + delta)
		frameindex_m2 = mini(laser_last_frame,
			roundi(charge_time_m2 / _laser_charge_seconds() * float(laser_last_frame)))
		if !primary3_firing:
			player_skin.frame = frameindex_m2
		if charge_time_m2 >= _laser_charge_seconds():
			if !primary3_firing:
				player_skin.play("primary3_stage2")
			primary3_firing = true
			laser_fired_this_tick = fire()
			if laser_fired_this_tick and not laser_recoil_applied:
				velocity += Vector2.DOWN.rotated(global_rotation) * LASER_RECOIL_SPEED
				laser_recoil_applied = true
		return
	_reset_laser_charge()
	player_skin.animation = "primary3"
	player_skin.frame = 0
	if shield_conf:
		_shield_act()

var frameindex_m1: int = 0
var charge_time_m1: float = 0.0

## Advance wave-shot charge using elapsed seconds, update its animation and fire when fully charged and allowed.
func primary2_control(delta: float) -> void:
	if fire_held:
		charge_time_m1 = minf(_wave_charge_seconds(), charge_time_m1 + delta)
		frameindex_m1 = mini(wave_last_frame,
			roundi(charge_time_m1 / _wave_charge_seconds() * float(wave_last_frame)))
		player_skin.frame = frameindex_m1
		# Fire based on elapsed time, never on an animation frame index.
		if charge_time_m1 >= _wave_charge_seconds() and fire():
			velocity += Vector2.DOWN.rotated(global_rotation) * WAVE_RECOIL_SPEED
			charge_time_m1 = 0.0
			frameindex_m1 = 0
			player_skin.frame = 0
	else:
		charge_time_m1 = 0.0
		frameindex_m1 = 0
		player_skin.frame = 0
		player_skin.animation = "primary2"

var shot_timer: WeaponCooldownScript = WeaponCooldownScript.new()

## Attempt a permitted shot, spending energy and starting cooldown only on success.
## Open shop, locked modes, insufficient energy, and unfinished cooldown return false.
## Successful primary1 shots start directional audio and a muzzle flash, then add a backward
## velocity impulse except during committed dashes or stationary secondary charges.
func fire() -> bool:
	if Shopcontrol.shop_open or not _mode_unlocked(Modecontrol.mode) or not shot_timer.is_ready():
		return false
	var shot_cost: int = energy_cost
	if Modecontrol.mode == Modecontrol.PRIMARY3:
		shot_cost = Shopcontrol.laser_energy_cost(laser_heat / maxoverheat)
	if energy < shot_cost:
		Signalbus.energy_low.emit()
		return false
	energy -= shot_cost
	Savecontrol.add_stat("energy_consumed", shot_cost)
	Savecontrol.add_stat(Savecontrol.PRIMARY_STATS[Modecontrol.mode], 1)
	var cooldown: float = delay
	if Modecontrol.mode == Modecontrol.PRIMARY1:
		cooldown /= Shopcontrol.increase("primary1_fire_rate", 0.1)
	elif Modecontrol.mode == Modecontrol.PRIMARY2:
		cooldown *= 0.05
	shot_timer.start(cooldown)
	if Modecontrol.mode == Modecontrol.PRIMARY1:
		primary1_shot_audio.play(Vector2.UP.rotated(global_rotation))
		primary1_muzzle_flash.start()
		if not dashing and not secondary_charging:
			velocity += Vector2.DOWN.rotated(global_rotation) * PRIMARY1_RECOIL_SPEED
	elif Modecontrol.mode == Modecontrol.PRIMARY2:
		primary1_shot_audio.play_shockwave(Vector2.UP.rotated(global_rotation))
	Signalbus.shot.emit()
	return true


## Return whether the requested combat configuration has been unlocked for this run.
func _mode_unlocked(mode: int) -> bool:
	return (mode == Modecontrol.PRIMARY1 or (mode == Modecontrol.PRIMARY2 and Shopcontrol.bought_primary2)
		or (mode == Modecontrol.PRIMARY3 and Shopcontrol.bought_primary3))

## Return the full-charge time of the current dash or anchor, including upgrades.
func _secondary_charge_seconds() -> float:
	var track: String = "alternate3_charge" if secondary_mode == Modecontrol.PRIMARY3 else "alternate1_charge"
	return Secondary.CHARGE_SECONDS / Shopcontrol.increase(track, 0.12)

## Return the upgraded dash speed; its travel distance is separately controlled.
func _dash_speed() -> float:
	return DASH_SPEED * Shopcontrol.increase("alternate1_speed", 0.1)

## Return the upgraded wave primary charge time in seconds.
func _wave_charge_seconds() -> float:
	return MODE1_CHARGE_TIME / Shopcontrol.increase("primary2_charge", 0.12)

## Return the upgraded laser primary charge time in seconds.
func _laser_charge_seconds() -> float:
	return LASER_CHARGE_TIME / Shopcontrol.increase("primary3_charge", 0.12)

## Return required energy for a pulse; reductions never make the activation free.
func _pulse_energy_cost() -> int:
	return maxi(1, Secondary.PULSE_ENERGY_COST - Shopcontrol.upgrade_level("alternate2_energy"))

## Return required energy for a gravity well, bounded below by one unit.
func _anchor_energy_cost() -> int:
	return maxi(1, Secondary.ANCHOR_ENERGY_COST - Shopcontrol.upgrade_level("alternate3_energy"))

## Match the continuous beam and particles to purchased range. Retain the authored
## widths and colors until the final 95 pixels, which taper and fade to the range limit.
func _refresh_laser_geometry() -> void:
	var length: float = Shopcontrol.projectile_range(Modecontrol.PRIMARY3)
	var base_widths: Dictionary = {"OuterGlow": 46.0, "BlueBand": 24.0, "Core": 10.0}
	for part_name: String in base_widths:
		var part: Line2D = laser_beam.get_node(part_name)
		part.width = float(base_widths[part_name])
		var fade_start: float = clampf(1.0 - LASER_FIZZLE_LENGTH / length, 0.0, 1.0)
		# Line2D samples the width/color at its vertices. Keep a vertex at the
		# beginning of the fizzle so the long body remains a rigid, solid beam.
		part.points = PackedVector2Array([
			Vector2.ZERO, Vector2(0, -length * fade_start), Vector2(0, -length)
		])
		var gradient: Gradient = Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, fade_start, 1.0])
		gradient.colors = PackedColorArray([
			part.default_color, part.default_color, Color(part.default_color, 0.0)])
		part.gradient = gradient
		var taper: Curve = Curve.new()
		taper.add_point(Vector2(0.0, 1.0))
		taper.add_point(Vector2(fade_start, 1.0))
		taper.add_point(Vector2(1.0, 0.0))
		part.width_curve = taper
	var pixels: Node2D = laser_beam.get_node("BeamPixels")
	pixels.beam_length = length
	pixels.beam_width = 24.0
	pixels.fizzle_length = LASER_FIZZLE_LENGTH

	
## Freeze regeneration timers during campaign preparation, retaining remaining delay.
func _pause_regeneration(_wave: int) -> void:
	if not Wavecontrol.sandbox_mode:
		healing_timer.paused = true
		shield_regen_timer.paused = true

## Resume regeneration only once combat starts.
func _resume_regeneration(_wave: int) -> void:
	healing_timer.paused = false
	shield_regen_timer.paused = false

## Rebuild cached ship capacities and movement from restored levels, then restore exact points.
func restore_campaign_resources(snapshot: Dictionary) -> void:
	max_health = BASE_HULL + 10 * Shopcontrol.upgrade_level("hull")
	max_speed = BASE_MAX_SPEED * Shopcontrol.increase("move_speed", 0.08)
	acceleration = PlayerControlsScript.GLIDE_ACCELERATION * Shopcontrol.increase("acceleration", 0.12)
	maxoverheat = BASE_HEAT_CAPACITY * Shopcontrol.increase("heat_capacity", 0.1)
	healing_timer.wait_time = healdelay / Shopcontrol.increase("hull_regen", 0.15)
	_on_shield()
	health = clampi(snapshot.health, 1, max_health)
	shield = clampi(snapshot.shield, 0, max_shield)
	energy = snapshot.energy
	hit_timer = maxf(0.0, float(snapshot.get("hit_delay", 0.0)))
	if shield == 0:
		shield_act = false
		shield_skin.frame = 7
	if health < max_health:
		healing_timer.start(maxf(0.001, float(snapshot.get("hull_wait", healdelay))))
	if shield < max_shield:
		var delay_seconds: float = SHIELD_REGEN_SECONDS * Shopcontrol.reduction("shield_delay", 0.1)
		shield_regen_timer.start(maxf(0.001, float(snapshot.get("shield_wait", delay_seconds))))
	_pause_regeneration(0)
	_refresh_laser_geometry()
