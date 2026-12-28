class_name EnemyShip
extends Area2D

const PlayerShipScript = preload("res://scripts/player.gd")
const PlayerProjectileScript = preload("res://scripts/player_projectile.gd")
const HullBounds = preload("res://scripts/combat/enemy_hull_bounds.gd")
const TacticsScript = preload("res://scripts/ai/enemy_tactics.gd")
const ShipGlowScript = preload("res://scripts/visuals/ship_glow.gd")
const PlayerControlsScript = preload("res://scripts/combat/player_controls.gd")
const StunSparks = preload("res://scripts/visuals/stun_sparks.gd")
const Primary1Flash = preload("res://scripts/visuals/primary1_muzzle_flash.gd")
const RailgunMuzzleFlash = preload("res://scripts/visuals/enemy5_muzzle_flash.gd")
const Dreadnaught = preload("res://scripts/ai/enemy8.gd")
const Harvester = preload("res://scripts/ai/enemy7.gd")
const EnhancedTankShield = preload("res://scripts/visuals/enemy4_enhanced_shield.gd")
const BuffParticles = preload("res://scripts/visuals/enemy7_buff_particles.gd")
const HealthBarMotion = preload("res://scripts/visuals/health_bar_motion.gd")
const Impact = preload("res://scripts/visuals/combat_impact.gd")
const LaserFeedback = preload("res://scripts/visuals/primary3_contact.gd")
const DamageNumber = preload("res://scripts/visuals/damage_number.gd")
var damage_readout: WeakRef
const Destruction = preload("res://scripts/visuals/ship_destruction.gd")
const HarvesterVisual = preload("res://scripts/visuals/enemy7_visual.gd")

const ENHANCEMENT_SECONDS: float = 15.0
const ENHANCEMENT_TRANSITION: float = 0.75
const ENHANCED_HEAL_INTERVAL: float = 0.75
const ENHANCED_HEAL_AMOUNT: int = 5
const ENHANCED_HEALTH: float = 1.5
const ENHANCED_SPEED: float = 1.3
const ENHANCED_SUPPORT: float = 1.5
const ENHANCED_RAILGUN_SPEED: float = 1.5
const ENHANCED_SHIELD_HEALTH: float = 1.5

var harvester: Harvester
var dreadnaught: Dreadnaught
var enhancement_active: bool = false
var enhancement_remaining: float = 0.0
var enhancement_base_health: int = 0
var enhanced_shots_remaining: int = 0
var enhanced_attack_delay: float = 0.0
var enhanced_shield_collision: CollisionPolygon2D
var enhanced_shield_visual: Node2D
var enhancement_particles: BuffParticles
var tank_shield_transition_managed: bool = false
var normal_shield_progress: float = 0.0
var enhanced_shield_progress: float = 0.0


var bullet_scene: PackedScene = preload("res://scenes/enemy5_projectile.tscn")
var mine_scene: PackedScene = preload("res://scenes/enemy6_mine.tscn")
@onready var player: PlayerShipScript = $"../Player"
@onready var hpbar: ProgressBar = $Node2D/ProgressBar
@onready var skin: AnimatedSprite2D = $Skin
@onready var skin_rest_position: Vector2 = skin.position
var laser_contact: LaserFeedback
@onready var ship_glow: ShipGlowScript = $GlowHalo
const RAILGUN_WARNING_LENGTH: float = 200.0
const RAILGUN_DASH_LENGTH: float = 8.0
const RAILGUN_DASH_SPACING: float = 16.0
const RAILGUN_WARNING_GAP: float = 8.0
const RAILGUN_SPACING: float = 240.0
const RAILGUN_SEPARATION_WEIGHT: float = 1.65
const SPEED_DIRECT_RANGE: float = 150.0
const MINE_COOLDOWN_MIN: float = 12.0
const MINE_COOLDOWN_MAX: float = 30.0
const MINE_PATROL_ARRIVAL: float = 50.0
const TANK_SHOT_INTERVAL: float = 8.0
var tank_attack_remaining: float = TANK_SHOT_INTERVAL
var mine_patrol_goal: Vector2 = Vector2.INF
# The largest visible warning frame is centered in a 480 x 480 px art region.
const RAILGUN_GLYPH_HALF_EXTENT := Vector2(240.0, 240.0)
const EDGE_BRAKE_DISTANCE: float = 90.0
var warning_clearance: float = 0.0
var railgun_warning_line: Node2D
@onready var warning_sign: AnimatedSprite2D = $%Warning_Sign
@onready var railgun_muzzle: Marker2D = $RGMuzzle
@onready var mine_spawn: Marker2D = $MineSpawn
@onready var tank_muzzles: Array[Marker2D] = [$TankMuzzleLeft, $TankMuzzleRight]
var tank_muzzle_flashes: Array[Primary1Flash] = []
var hpvis_time: float = 0.0

var health: int
var speed: float
var type: int = -1
var campaign_generation: int = -1
var campaign_spawn_id: int = -1
var score_amount: int
var reward_amount: int

var tank_shield_hp: int = 25
var max_tank_shield_hp: int = tank_shield_hp
var tank_shield_deployed: bool = false
var RGbullet_speed: float = -1000.0

# Decision-making is intentionally slower than physics movement: nearby enemies
# are sampled five times per second, with a small stagger between ships.
const AI_DECISION_INTERVAL: float = 0.2
const AI_COMMITMENT: float = 0.5
const SUPPORT_TARGET_DISTANCE: float = 420.0
const SUPPORT_RETRACTION_DELAY: float = 3.0
const SUPPORT_HEAL_INTERVAL: float = 1.0
const SUPPORT_FIELD_TRANSITION: float = 0.25
const STUN_RECOVERY_SECONDS: float = 0.55
const SHIELD_STUN_RECOVERY_SECONDS: float = 2.0
const AVOIDANCE_WEIGHT: float = 0.75
const PROJECTILE_DODGE_WEIGHT: float = 2.3
const TURN_RESPONSE_NEAR: float = 8.0
const TURN_RESPONSE_FAR: float = 4.0
const TURN_DISTANCE_REFERENCE: float = 750.0
const SPEED_TURN_MULTIPLIER: float = 1.25
const TANK_PURSUIT_WEIGHT: float = 0.70
const TANK_SCREENING_DISTANCE: float = 150.0
const RAILGUN_MIN_RANGE: float = 650.0
# Reduce the original 110/190 px/s movement caps by 20%, including evasive steering.
const RAILGUN_ENTRY_SPEED: float = 88.0
const RAILGUN_RETREAT_SPEED: float = 152.0
const RAILGUN_RECOIL_SPEED: float = 150.0
const RAILGUN_RECOIL_KICK_SECONDS: float = 0.12
const RAILGUN_RECOIL_STEERING_RECOVERY: float = 0.18
const RAILGUN_SCREEN_MARGIN: float = 155.0
const RAILGUN_MOVEMENT_EXPANSION: float = 20.0
const RAILGUN_RETURN_INSET: float = 20.0
var railgun_entered: bool = false
var railgun_margin: float = RAILGUN_SCREEN_MARGIN
var railgun_recoil_velocity: Vector2 = Vector2.ZERO
var railgun_recoil_lock_remaining: float = 0.0

var ai_elapsed: float = 0.0
var decision_timer: float = 0.0
var cover_commit_until: float = 0.0
var cover_reacquire_after: float = 0.0
var cover_tank: EnemyShip
var healing_target: EnemyShip
var protection_target: EnemyShip
var separation: Vector2 = Vector2.ZERO
var cover_lane: int = 0
var strafe_direction: float = 1.0
var motion_velocity: Vector2 = Vector2.ZERO
var incoming_dodge: Vector2 = Vector2.ZERO
var gravity_velocity: Vector2 = Vector2.ZERO
var repulsion_velocity: Vector2 = Vector2.ZERO
var stun_remaining: float = 0.0
var shield_stun_recovery_remaining: float = 0.0
var stun_recovery_elapsed: float = STUN_RECOVERY_SECONDS
var stun_sparks: StunSparks
var support_field_active: bool = false
var support_field_progress: float = 0.0
var support_retraction_remaining: float = 0.0
var support_resize_progress: float = 0.0
# Each provider tracks time toward its next healing pulse separately for each ally.
var support_heal_progress: Dictionary[int, float] = {}
@onready var support_field: Sprite2D = $%AoeSkin
@onready var support_detection: CollisionShape2D = $%AoeSCollision
@onready var support_field_scale: Vector2 = support_field.scale
@onready var support_field_alpha: float = support_field.self_modulate.a

# Controlled by EnemySquadManager when five or more Speed enemies are visible.
# State 0: individual intercept, 1: move to assigned edge, 2: pincer strike.
var flank_state: int = 0
var flank_side: int = 0
var flank_lane: int = 0
var flank_group_size: int = 1

## Store the registered type and optional campaign spawn identity before entering the tree.
## Untracked/test enemies use -1 and cannot contribute to campaign completion.
func configure_enemy(enemy_type: int, generation: int = -1, spawn_id: int = -1) -> void:
	type = enemy_type
	campaign_generation = generation
	campaign_spawn_id = spawn_id

## Initialize the enemy's type-specific collisions, visuals, stats and behavior when it enters the scene.
func _ready():
	if type < 0:
		type = Wavecontrol.selection
	if type == Wavecontrol.ENEMY3:
		# Keep the authored radius, but determine demand from current ally positions.
		# No cached physics overlap is needed while the visual expands or retracts.
		_retract_support_field()
	if type == Wavecontrol.ENEMY4:
		tank_shield_deployed = true
		$%ShieldCollision.set_deferred("disabled", false)
		$%Shield.self_modulate = Color(1.0, 1.0, 1.0, 0.3)
		$%Shield.visible = true
	if type == Wavecontrol.ENEMY5:
		$RGShootTimer.wait_time = randf_range(15.0, 30.0)
	if type == Wavecontrol.ENEMY6:
		$MineTimer.wait_time = randf_range(MINE_COOLDOWN_MIN, MINE_COOLDOWN_MAX)
		$MineTimer.start()
	if !Wavecontrol.enemies.has(type):
		push_error("Unknown enemy type: " + str(type))
		queue_free()
		return
	_apply_enemy_stats(type)
	var shapes: Array[Shape2D] = [
		$BasicCollision.shape,
		$SpeedCollision.shape,
		$SupportCollision.shape,
		$TankCollision.shape,
		$RailgunCollision.shape,
		$MineShipCollision.shape
	]
	if type == Wavecontrol.ENEMY8:
		skin.hide()
		ship_glow.hide()
		dreadnaught = Dreadnaught.new()
		add_child(dreadnaught)
		add_to_group("enemy_bosses")
	elif type == Wavecontrol.ENEMY7:
		skin.hide()
		ship_glow.hide()
		harvester = Harvester.new()
		add_child(harvester)
		_configure_harvester_collision()
	else:
		skin.animation = Wavecontrol.enemies[type]["enemy_skin"]
		ship_glow.match_sprite(skin)
		$CollisionShape2D.shape = shapes[type]
	# Large hulls need a wider but equally faint halo. No sprite scaling.
	if type == Wavecontrol.ENEMY4 or type == Wavecontrol.ENEMY5 or type == Wavecontrol.ENEMY6:
		ship_glow.scale = Vector2(1.65, 1.05)
	if type == Wavecontrol.ENEMY5:
		# Center the upright glyph ahead of the barrel; the line leaves a gap for it.
		railgun_margin = _railgun_visual_margin()
		warning_clearance = (RAILGUN_GLYPH_HALF_EXTENT * warning_sign.scale).length() + RAILGUN_WARNING_GAP
		warning_sign.position = railgun_muzzle.position + Vector2(
			warning_clearance + RAILGUN_DASH_LENGTH, 0.0).rotated(railgun_muzzle.rotation)
		railgun_margin = maxf(railgun_margin, _railgun_visual_margin())
		railgun_warning_line = Node2D.new()
		railgun_warning_line.name = "RailgunWarningLine"
		railgun_warning_line.position = railgun_muzzle.position
		railgun_warning_line.rotation = railgun_muzzle.rotation
		railgun_warning_line.draw.connect(_draw_railgun_warning)
		railgun_warning_line.hide()
		add_child(railgun_warning_line)
	if type not in [Wavecontrol.ENEMY6, Wavecontrol.ENEMY7, Wavecontrol.ENEMY8]:
		skin.play()
	hpbar.self_modulate.a = 0
	cover_lane = int(get_instance_id() % 5) - 2
	strafe_direction = -1.0 if randf() < 0.5 else 1.0
	decision_timer = randf_range(0.0, AI_DECISION_INTERVAL)
	add_to_group("enemy_ai")
	if type == Wavecontrol.ENEMY4:
		add_to_group("enemy_tanks")
		_prepare_tank_muzzle_flashes()

# Convert original per-frame speed values into pixels/second (at 60 FPS).
## Load registered score, reward, health and movement values for the enemy type and update its health bar.
func _apply_enemy_stats(enemy: int) -> void:
	score_amount = Wavecontrol.enemies[enemy]["score"]
	reward_amount = Wavecontrol.enemies[enemy]["reward"]
	health = Wavecontrol.enemies[enemy]["health"]
	if campaign_generation >= 0 and Wavecontrol.wave > Wavecontrol.max_wave:
		health = mini(1000000, roundi(health * (1.0 + 0.035 * (Wavecontrol.wave - 50))))
	hpbar.step = 0.0
	hpbar.max_value = health
	hpbar.value = health
	speed = (Wavecontrol.enemies[enemy]["enemy_speed"] + randf_range(0.01, 0.3)) * 60.0
	# Multiplying after the random variation makes each Speed enemy precisely
	# 1.5x as fast as the same spawn would have been previously.
	speed *= float(Wavecontrol.enemies[enemy].get("speed_multiplier", 1.0))
	if enemy in [Wavecontrol.ENEMY7, Wavecontrol.ENEMY8]:
		# Use the registered fixed speed for consistent Harvester balance.
		speed = float(Wavecontrol.enemies[enemy]["enemy_speed"]) * 60.0

## Advance enhancements, stunned drift/knockback or normal enemy AI, movement and aim.
## A stun consumes only its remaining physics time; the rest of a tick permits normal recovery.
func _physics_process(delta: float) -> void:
	if !alive or !is_instance_valid(player):
		return
	if enhancement_active:
		_update_enhancement(delta)
	if is_stunned():
		var stun_step: float = minf(delta, stun_remaining)
		if is_instance_valid(harvester):
			harvester.advance_harvest_cooldown(stun_step)
		# Stun removes thrust, not momentum. Coast using exactly the player's glide response.
		motion_velocity = PlayerControlsScript.glide_velocity(
			motion_velocity, Vector2.ZERO, player.acceleration, stun_step
		)
		_apply_external_motion(stun_step)
		_advance_tank_shield_transition(stun_step)
		_update_support_field(stun_step)
		stun_remaining = maxf(0.0, stun_remaining - stun_step)
		if is_stunned():
			return
		_finish_stun()
		delta -= stun_step
		if delta <= 0.0:
			return
	var shield_delay_step: float = minf(delta, shield_stun_recovery_remaining)
	if shield_delay_step > 0.0:
		_advance_tank_shield_transition(shield_delay_step)
		shield_stun_recovery_remaining = maxf(0.0, shield_stun_recovery_remaining - delta)
		if is_zero_approx(shield_stun_recovery_remaining):
			shield_stun_recovery_remaining = 0.0
			_sync_tank_shield()
	_advance_tank_shield_transition(delta - shield_delay_step)
	if is_instance_valid(harvester):
		harvester.tick(delta)
		return
	if is_instance_valid(dreadnaught):
		dreadnaught.tick(delta)
		return
	_update_support_field(delta)
	ai_elapsed += delta
	decision_timer -= delta
	if decision_timer <= 0.0:
		_update_ai_decision()
		decision_timer = AI_DECISION_INTERVAL + randf_range(0.0, 0.06)

	# Even during the 0.5 s formation commitment, an enemy that overtakes its
	# tank immediately returns to its own attack behavior.
	var goal: Vector2 = _movement_goal()
	var arena: Rect2 = _railgun_arena() if type == Wavecontrol.ENEMY5 else _hull_arena()
	if type != Wavecontrol.ENEMY5:
		goal = _bounded_goal(goal, arena)
	var movement_speed: float = speed
	if type == Wavecontrol.ENEMY5:
		movement_speed = RAILGUN_ENTRY_SPEED
		if railgun_entered and global_position.distance_to(player.global_position) < RAILGUN_MIN_RANGE:
			movement_speed = RAILGUN_RETREAT_SPEED
	if enhancement_active:
		movement_speed *= ENHANCED_SPEED
	var direction_to_goal: Vector2 = goal - global_position
	var preferred_velocity: Vector2 = Vector2.ZERO
	if direction_to_goal.length() > (0.5 if type == Wavecontrol.ENEMY5 and not railgun_entered else 12.0):
		preferred_velocity = direction_to_goal.normalized() * movement_speed
		preferred_velocity *= clampf(direction_to_goal.length() / 65.0, 0.0, 1.0)
	# ProjectileThreatManager supplies an evasive direction only when an
	# existing bullet is predicted to intersect this enemy soon. Steering
	# remains combined with normal AI movement and separation.
	var avoidance_weight: float = (
		RAILGUN_SEPARATION_WEIGHT if type == Wavecontrol.ENEMY5 else AVOIDANCE_WEIGHT
	)
	var desired_velocity: Vector2 = (
		preferred_velocity + separation * movement_speed * avoidance_weight
		+ incoming_dodge * movement_speed * PROJECTILE_DODGE_WEIGHT
	).limit_length(movement_speed)
	if type == Wavecontrol.ENEMY5 and (not railgun_entered
			or not _railgun_inside_movement_box(arena)):
		# Recoil may carry the ship outside its steering box. Neither dodge nor
		# separation should prevent its gradual return, or its initial entry.
		desired_velocity = preferred_velocity
	else:
		desired_velocity = _brake_at_edge(desired_velocity, arena)
	# Use the player's inertial response while preserving each role's desired speed.
	motion_velocity = PlayerControlsScript.glide_velocity(
		motion_velocity, desired_velocity, player.acceleration, delta
	)
	# Non-damaging secondary forces add to self-propelled movement.
	_apply_external_motion(delta)

	# Razor Wings and ORBs face their movement; SPEARs face their predicted shot target.
	# Other ships preserve player-facing attacks.
	var desired_heading: float = (player.global_position - global_position).angle()
	if type in [Wavecontrol.ENEMY2, Wavecontrol.ENEMY6] and motion_velocity.length_squared() > 4.0:
		desired_heading = motion_velocity.angle()
	elif type == Wavecontrol.ENEMY5:
		desired_heading = _railgun_aim_heading()
	var distance_to_player: float = global_position.distance_to(player.global_position)
	var distance_ratio: float = clampf(
		distance_to_player / TURN_DISTANCE_REFERENCE, 0.0, 1.0
	)
	var response: float = lerpf(
		TURN_RESPONSE_NEAR, TURN_RESPONSE_FAR, distance_ratio
	)
	if type == Wavecontrol.ENEMY2:
		response *= SPEED_TURN_MULTIPLIER
	# Ramp turn responsiveness in after stun, then retain the usual exponential easing
	# toward the moving target. This accelerates from rest and slows as aim converges.
	stun_recovery_elapsed = minf(STUN_RECOVERY_SECONDS, stun_recovery_elapsed + delta)
	var recovery: float = smoothstep(0.0, 1.0, stun_recovery_elapsed / STUN_RECOVERY_SECONDS)
	rotation = TacticsScript.smooth_heading(rotation, desired_heading, response * recovery, delta)
	$Node2D.global_rotation = 0
	if type == Wavecontrol.ENEMY5:
		warning_RG()
		warning_sign.global_rotation = 0
	elif type == Wavecontrol.ENEMY4:
		_update_tank_attack(delta)

## Advance self-propelled and external motion for delta seconds and consume one gravity tick.
## Railgun recoil coasts beyond the steering box, independently of steering and gravity.
## The hull-safe outer boundary still applies to recoil, including during stun.
func _apply_external_motion(delta: float) -> void:
	var previous_position: Vector2 = global_position
	var movement: Vector2 = motion_velocity
	var recoil_displacement: Vector2 = Vector2.ZERO
	if type == Wavecontrol.ENEMY5:
		var steering_weight: float = 1.0 - smoothstep(
			0.0, RAILGUN_RECOIL_STEERING_RECOVERY, railgun_recoil_lock_remaining
		)
		railgun_recoil_velocity = PlayerControlsScript.glide_velocity(
			railgun_recoil_velocity, Vector2.ZERO, player.acceleration, delta
		)
		movement *= steering_weight
		recoil_displacement = railgun_recoil_velocity * delta
		railgun_recoil_lock_remaining = maxf(0.0, railgun_recoil_lock_remaining - delta)
	global_position = previous_position + (movement + gravity_velocity + repulsion_velocity) * delta
	gravity_velocity = Vector2.ZERO
	repulsion_velocity = repulsion_velocity.move_toward(Vector2.ZERO, 1400.0 * delta)
	if type == Wavecontrol.ENEMY5 and (railgun_entered or not is_stunned()):
		_update_railgun_bounds(previous_position, recoil_displacement)
	elif is_instance_valid(harvester):
		_constrain_motion(previous_position, harvester.defensive_arena())
	elif type != Wavecontrol.ENEMY5:
		_constrain_motion(previous_position, _hull_arena())

## Keep an ordinary steering target inside the visible hull-safe arena.
## When retreat is blocked by a boundary, find a lateral route that adds separation.
func _bounded_goal(goal: Vector2, arena: Rect2) -> Vector2:
	var current: Vector2 = global_position
	if not current.is_equal_approx(_clamp_hull_goal(current, arena)):
		# Let reinforcements glide inward rather than snapping them onto the screen.
		var entry_margin: float = minf(20.0, minf(arena.size.x, arena.size.y) * 0.25)
		var entry: Rect2 = arena.grow(-entry_margin)
		return _clamp_hull_goal(goal.clamp(entry.position, entry.end), arena)
	var bounded: Vector2 = _clamp_hull_goal(goal, arena)
	if bounded.is_equal_approx(goal):
		return bounded
	var player_position: Vector2 = player.global_position
	var current_distance: float = current.distance_to(player_position)
	if goal.distance_to(player_position) > current_distance and (
			bounded.distance_to(player_position) < current_distance + 25.0):
		return _clamp_hull_goal(
			TacticsScript.railgun_target(current, player_position, arena, INF, strafe_direction), arena)
	return bounded

## Attenuate outward thrust within the edge braking band; leave tangential/inward thrust intact.
## This changes only the desired velocity, so the normal glide still determines acceleration.
func _brake_at_edge(desired: Vector2, arena: Rect2) -> Vector2:
	var current: Vector2 = global_position
	var distance_x: float = arena.end.x - current.x if desired.x > 0.0 else current.x - arena.position.x
	var distance_y: float = arena.end.y - current.y if desired.y > 0.0 else current.y - arena.position.y
	desired.x *= clampf(distance_x / EDGE_BRAKE_DISTANCE, 0.0, 1.0)
	desired.y *= clampf(distance_y / EDGE_BRAKE_DISTANCE, 0.0, 1.0)
	return desired

## Prevent motion beyond the side and corner hull limits, including external forces.
## Offscreen spawns/resize may enter continuously but never drift farther out.
## For the SPEAR steering box, disable the hull bevel; its separate kick uses the full limit.
func _constrain_motion(previous: Vector2, arena: Rect2, hull_corners: bool = true) -> void:
	var current: Vector2 = global_position
	var bounded: Vector2 = current.clamp(arena.position.min(previous), arena.end.max(previous))
	for axis: int in 2:
		if not is_equal_approx(bounded[axis], current[axis]):
			if motion_velocity[axis] * (current[axis] - bounded[axis]) > 0.0:
				motion_velocity[axis] = 0.0
			if repulsion_velocity[axis] * (current[axis] - bounded[axis]) > 0.0:
				repulsion_velocity[axis] = 0.0
	if hull_corners:
		var corner_safe: Vector2 = HullBounds.constrain_corners(
			bounded, previous, arena, HullBounds.bevel(type, arena))
		var correction: Vector2 = corner_safe - bounded
		if not correction.is_zero_approx():
			var inward: Vector2 = correction.normalized()
			motion_velocity -= inward * minf(0.0, motion_velocity.dot(inward))
			repulsion_velocity -= inward * minf(0.0, repulsion_velocity.dot(inward))
		bounded = corner_safe
	global_position = bounded

## Return whether a living ship is currently unable to move under its own power or attack.
func is_stunned() -> bool:
	return alive and stun_remaining > 0.0

## Return the pulse duration multiplier for the authored hull size class.
## Basic is small, Speed and Support are medium, Mine is large, Tank/Railgun are extra large.
func pulse_stun_multiplier() -> float:
	match type:
		Wavecontrol.ENEMY1:
			return 0.75
		Wavecontrol.ENEMY6, Wavecontrol.ENEMY7:
			return 1.5
		Wavecontrol.ENEMY8:
			return 2.5
		Wavecontrol.ENEMY4, Wavecontrol.ENEMY5:
			return 2.0
	return 1.0

## Begin or extend a non-damaging stun for positive seconds; never shortens an existing stun.
## Preserve momentum and knockback; freeze AI/attacks, retract defenses and cancel mine windup.
func apply_stun(duration: float) -> void:
	if not alive or duration <= 0.0:
		return
	var was_stunned: bool = is_stunned()
	stun_remaining = maxf(stun_remaining, duration)
	if was_stunned:
		return
	incoming_dodge = Vector2.ZERO
	decision_timer = 0.0
	$RGShootTimer.paused = true
	$MineTimer.paused = true
	warning_sign.hide()
	if is_instance_valid(railgun_warning_line):
		railgun_warning_line.hide()
	warning_sign.stop()
	warning_sign.frame = 0
	_cancel_mine_attack()
	if is_instance_valid(harvester):
		harvester.interrupt()
	if is_instance_valid(dreadnaught):
		dreadnaught.interrupt_tractor()
	if type == Wavecontrol.ENEMY3:
		_retract_support_field()
	_sync_tank_shield()
	if not is_instance_valid(stun_sparks):
		stun_sparks = StunSparks.new()
		add_child(stun_sparks)
		var hull: CollisionShape2D = $CollisionShape2D
		stun_sparks.configure(hull.shape.get_rect().size.length() * 0.25)
	stun_sparks.emitting = true

## Resume normal attacks and AI after the stun expires, but start with zero turn response.
## Tank shields remain suppressed for two additional seconds; other attacks resume normally.
func _finish_stun() -> void:
	stun_recovery_elapsed = 0.0
	if type == Wavecontrol.ENEMY4:
		shield_stun_recovery_remaining = SHIELD_STUN_RECOVERY_SECONDS
	decision_timer = 0.0
	$RGShootTimer.paused = false
	$MineTimer.paused = false
	_sync_tank_shield()
	if is_instance_valid(stun_sparks):
		stun_sparks.emitting = false

## Return whether this living tank is allowed to deploy a shield, regardless of its animation.
## Stored HP survives stun; broken or recovering shields cannot block attacks.
func _tank_shield_available() -> bool:
	return (
		type == Wavecontrol.ENEMY4 and alive and tank_shield_hp > 0
		and not is_stunned() and shield_stun_recovery_remaining <= 0.0
	)


## Return actual logical shield protection, excluding the swap's exposed intervals.
## Ordinary unenhanced tanks retain their original immediate logical shield behavior.
func is_tank_shield_active() -> bool:
	if not _tank_shield_available():
		return false
	if not tank_shield_transition_managed:
		return true
	return enhanced_shield_progress > 0.0 or (
		not enhancement_active and normal_shield_progress >= 1.0
	)


## Update the logical shield and its current animation. Active enhancement swaps are
## mediated by the transition controller; ordinary tanks keep their authored behavior.
func _sync_tank_shield() -> void:
	if type != Wavecontrol.ENEMY4:
		return
	if tank_shield_transition_managed:
		_sync_transition_shield_geometry()
		return
	var should_deploy: bool = is_tank_shield_active()
	if should_deploy == tank_shield_deployed:
		return
	tank_shield_deployed = should_deploy
	$%ShieldCollision.set_deferred("disabled", not should_deploy)
	if shield_flash != null and shield_flash.is_valid():
		shield_flash.kill()
	$%Shield.self_modulate = Color(1.0, 1.0, 1.0, 0.3)
	if should_deploy:
		$%Shield.visible = true
		$%Shield.rotation_degrees = -90.0
		$%Shield.play_backwards("default")
	else:
		$%Shield.rotation_degrees = 90.0
		$%Shield.play("default")


## Return the secondary-force multiplier; heavy ships resist displacement.
func _secondary_force_multiplier() -> float:
	if type in [Wavecontrol.ENEMY4, Wavecontrol.ENEMY5, Wavecontrol.ENEMY6]:
		return 0.45
	return 1.0

## Schedule one physics tick of attraction toward a field center without changing health.
## The near-center speed cap prevents large overshoots; ignores dead or entering railguns.
func apply_gravity_pull(center: Vector2, pull_speed: float) -> void:
	if not alive or (type == Wavecontrol.ENEMY5 and not railgun_entered):
		return
	var offset: Vector2 = center - global_position
	gravity_velocity = offset.normalized() * minf(
		pull_speed * _secondary_force_multiplier(), offset.length() * 8.0
	)

## Apply outward knockback decaying over subsequent physics ticks; does not inflict damage.
## Dead enemies and railguns still entering the arena ignore external displacement.
func apply_repulsion(center: Vector2, push_speed: float) -> void:
	if not alive or (type == Wavecontrol.ENEMY5 and not railgun_entered):
		return
	var offset: Vector2 = global_position - center
	repulsion_velocity = offset.normalized() * push_speed * _secondary_force_multiplier()

## Return whether the candidate is a live registered tank positioned to cover this enemy; rejects invalid references.
func _tank_in_front(candidate: EnemyShip) -> bool:
	if candidate == null or !is_instance_valid(candidate):
		return false
	if !candidate.is_inside_tree() or candidate.is_queued_for_deletion():
		return false
	if !candidate.is_in_group("enemy_ai"):
		return false
	if !candidate.alive or candidate.type != Wavecontrol.ENEMY4:
		return false
	# An unshielded tank no longer provides reliable cover.
	if not candidate.is_tank_shield_active():
		return false
	if !get_viewport().get_visible_rect().has_point(
		candidate.get_global_transform_with_canvas().origin
	):
		return false
	return TacticsScript.tank_is_in_front(
		player.global_position, candidate.global_position, global_position
	)

## Reevaluate nearby enemies, tank cover, healing priorities and avoidance to update the AI's current decision.
func _update_ai_decision() -> void:
	var new_tank: EnemyShip
	var closest_tank_distance: float = INF
	var new_healing_target: EnemyShip
	var most_urgent_heal: float = INF
	var avoidance: Vector2 = Vector2.ZERO

	for node: Node in get_tree().get_nodes_in_group("enemy_ai"):
		if node == self or !is_instance_valid(node):
			continue
		var ally: EnemyShip = node as EnemyShip
		if ally == null or !ally.is_inside_tree() or ally.is_queued_for_deletion():
			continue
		if !ally.alive:
			continue
		var ally_type: int = ally.type
		var offset: Vector2 = global_position - ally.global_position
		var distance: float = offset.length()

		# Sample neighboring ships for collision-free spacing. This runs once
		# per AI decision instead of scanning all enemies every physics tick.
		var minimum_spacing: float = 75.0
		if type == Wavecontrol.ENEMY4 or ally_type == Wavecontrol.ENEMY4:
			minimum_spacing = 115.0
		if type == Wavecontrol.ENEMY5 and ally_type == Wavecontrol.ENEMY5:
			minimum_spacing = RAILGUN_SPACING
		if distance < minimum_spacing:
			if distance > 0.1:
				avoidance += offset / distance * (1.0 - distance / minimum_spacing)
			elif type == Wavecontrol.ENEMY5 and ally_type == Wavecontrol.ENEMY5:
				# Opposite deterministic directions even for exactly overlapping spawns.
				avoidance += Vector2.DOWN if get_instance_id() > ally.get_instance_id() else Vector2.UP

		if type not in [Wavecontrol.ENEMY4, Wavecontrol.ENEMY6] and ally_type == Wavecontrol.ENEMY4:
			if distance < closest_tank_distance and _tank_in_front(ally):
				new_tank = ally
				closest_tank_distance = distance

		if type == Wavecontrol.ENEMY3:
			var max_ally_health: int = int(ally.hpbar.max_value)
			var ally_health: int = ally.health
			var missing_health: int = max_ally_health - ally_health
			if missing_health > 0 and distance < SUPPORT_TARGET_DISTANCE:
				# Missing health outweighs slight differences in distance.
				var urgency: float = distance - float(missing_health) * 4.0
				if urgency < most_urgent_heal:
					new_healing_target = ally
					most_urgent_heal = urgency

	separation = avoidance.limit_length(1.0)
	healing_target = new_healing_target

	# Losing positional cover always cancels the formation immediately.
	# A short re-entry delay prevents border oscillation without forcing
	# enemies that have overtaken the tank to backtrack to it.
	if not is_instance_valid(cover_tank):
		cover_tank = null
	elif !_tank_in_front(cover_tank):
		cover_tank = null
		cover_reacquire_after = ai_elapsed + AI_COMMITMENT
	if new_tank != null:
		if cover_tank == null and ai_elapsed >= cover_reacquire_after:
			cover_tank = new_tank
			cover_commit_until = ai_elapsed + AI_COMMITMENT
		elif cover_tank != null and cover_tank != new_tank:
			if ai_elapsed >= cover_commit_until:
				cover_tank = new_tank
				cover_commit_until = ai_elapsed + AI_COMMITMENT

## Return the role-specific world-space movement target. ORBs patrol independently;
## close Razor Wings and committed flanks ignore tank formations. SPEARs retain range.
func _movement_goal() -> Vector2:
	# Railgunners do not follow tanks into close-quarters combat.
	if type == Wavecontrol.ENEMY5:
		var arena: Rect2 = _railgun_arena()
		if railgun_entered and not _railgun_inside_movement_box(arena):
			# Aim slightly inside, not right at the border where the ordinary
			# stopping distance could leave the ship hovering outside.
			var inset: float = minf(RAILGUN_RETURN_INSET, minf(arena.size.x, arena.size.y) * 0.25)
			return TacticsScript.clamp_to_arena(global_position, arena.grow(-inset))
		return TacticsScript.railgun_target(global_position, player.global_position,
			arena, RAILGUN_MIN_RANGE, strafe_direction)
	if type == Wavecontrol.ENEMY6:
		return _mine_patrol_target()
	if type == Wavecontrol.ENEMY2:
		if global_position.distance_to(player.global_position) <= SPEED_DIRECT_RANGE:
			return player.global_position
		if flank_state == 1 and flank_side != 0:
			return TacticsScript.speed_flank_target(
				player.global_position, get_viewport().get_visible_rect().size,
				flank_side, flank_lane, flank_group_size
			)
		if flank_state == 2:
			return TacticsScript.predicted_intercept(
				global_position, player.global_position, player.velocity, speed
			)
	# Formation is prioritized only if the tank is currently *in front* of
	# this enemy from the player's perspective. Enemies closer than the tank
	# always pursue their normal role, even inside the commitment window.
	if type != Wavecontrol.ENEMY4 and is_instance_valid(cover_tank) and _tank_in_front(cover_tank):
		return TacticsScript.formation_target(
			player.global_position, cover_tank.global_position, cover_lane
		)

	match type:
		Wavecontrol.ENEMY2:
			return TacticsScript.predicted_intercept(
				global_position, player.global_position, player.velocity, speed
			)
		Wavecontrol.ENEMY3:
			if is_instance_valid(healing_target):
				var ally_position: Vector2 = healing_target.global_position
				var away_from_player: Vector2 = (
					ally_position - player.global_position
				).normalized()
				return ally_position + away_from_player * 90.0
			return TacticsScript.ranged_target(
				global_position, player.global_position, 290.0, 425.0, strafe_direction
			)
		Wavecontrol.ENEMY4:
			# Supports bias pursuit; ORB escorts instead stay between the ally and player.
			if is_instance_valid(protection_target) and protection_target.alive:
				if protection_target.type == Wavecontrol.ENEMY6:
					var to_player: Vector2 = protection_target.global_position.direction_to(
						player.global_position)
					return protection_target.global_position + to_player * TANK_SCREENING_DISTANCE
				return TacticsScript.tank_defense_target(
					global_position,
					player.global_position,
					protection_target.global_position,
					TANK_SCREENING_DISTANCE,
					TANK_PURSUIT_WEIGHT
				)
			return player.global_position
		_:
			return player.global_position

## Choose and retain a world-space mine patrol waypoint. Favor unmined cells,
## penalize other ORBs' destinations and avoid ordering the ORB toward the player.
## Recalculate on arrival or resize; does not change mine deployment timing.
func _mine_patrol_target() -> Vector2:
	var arena: Rect2 = _hull_arena()
	if mine_patrol_goal != Vector2.INF and arena.has_point(mine_patrol_goal):
		if global_position.distance_to(mine_patrol_goal) > MINE_PATROL_ARRIVAL:
			return mine_patrol_goal
	var occupied: Array[Vector2] = []
	for node: Node2D in get_tree().get_nodes_in_group("armed_mines"):
		occupied.append(node.global_position)
	for node: Node in get_tree().get_nodes_in_group("enemy_ai"):
		var orb: EnemyShip = node as EnemyShip
		if orb == null or orb == self or not orb.alive or orb.type != Wavecontrol.ENEMY6:
			continue
		occupied.append(orb.global_position)
		if orb.mine_patrol_goal != Vector2.INF:
			occupied.append(orb.mine_patrol_goal)
	mine_patrol_goal = TacticsScript.mine_patrol_target(arena, global_position, occupied)
	return mine_patrol_goal


## Ease the displayed hull fill toward real HP and preserve the original visibility timer.
## The bar's maximum remains the immediate gameplay capacity.
func _process(delta: float) -> void:
	if is_instance_valid(laser_contact):
		var offset: Vector2 = laser_contact.vibration()
		skin.position = skin_rest_position + offset
		if is_instance_valid(harvester):
			harvester.visual.impact_offset = offset
			harvester.visual.queue_redraw()
	if not is_equal_approx(hpbar.value, float(health)):
		hpbar.ratio = HealthBarMotion.advance(hpbar.ratio, health, hpbar.max_value, delta)
	if hpvis_time > 0.0:
		hpvis_time = maxf(0.0, hpvis_time - delta)
	elif hpbar.self_modulate.a > 0.0:
		hpbar.self_modulate.a = maxf(0.0, hpbar.self_modulate.a - delta)

## Show health bar at full opacity and reset its five-second display timer.
func _show_health_bar() -> void:
	hpbar.self_modulate.a = 1.0
	hpvis_time = 5.0

## Return whether the support field has fully deployed and can actually heal an ally.
func support_field_can_heal() -> bool:
	return (
		type == Wavecontrol.ENEMY3 and alive and not is_queued_for_deletion()
		and not is_stunned() and support_field_active and support_field_progress >= 1.0
	)

## Return the eased size multiplier of a field at a normalized enhancement resize value.
static func support_radius_multiplier(progress: float) -> float:
	return lerpf(1.0, ENHANCED_SUPPORT, smoothstep(0.0, 1.0, progress))


## Return living allies inside the given multiplier of the authored sensing radius.
## Read current transforms even while retracted; exclude the provider and pending deletions.
func _support_allies(multiplier: float = 1.0) -> Array[EnemyShip]:
	var allies: Array[EnemyShip] = []
	var radius: float = (support_detection.shape as CircleShape2D).radius * multiplier
	for node: Node in get_tree().get_nodes_in_group("enemy_ai"):
		var ally: EnemyShip = node as EnemyShip
		if ally == null or ally == self or not ally.alive or ally.is_queued_for_deletion():
			continue
		var offset: Vector2 = support_detection.to_local(ally.global_position)
		if offset.length_squared() <= radius * radius:
			allies.append(ally)
	return allies


## Return resize progress after elapsed seconds from a given start, toward the live buff state.
func _support_resize_after(start: float, seconds: float) -> float:
	var target: float = 1.0 if enhancement_active else 0.0
	return move_toward(start, target, seconds / ENHANCEMENT_TRANSITION)


## Update the field's demand, existing deployment/retraction and eased enhancement resizing.
## The target range can trigger deployment, but only the actually visible range can heal.
## Stun cancels deployment and all pending healing immediately.
func _update_support_field(delta: float) -> void:
	if type != Wavecontrol.ENEMY3:
		return
	var previous_resize: float = support_resize_progress
	support_resize_progress = _support_resize_after(previous_resize, delta)
	if not alive or is_stunned() or is_queued_for_deletion():
		_retract_support_field()
		return

	var demand_multiplier: float = maxf(support_radius_multiplier(previous_resize),
		ENHANCED_SUPPORT if enhancement_active else 1.0)
	var injured_allies: Array[EnemyShip] = []
	for ally: EnemyShip in _support_allies(demand_multiplier):
		if ally.health < int(ally.hpbar.max_value):
			injured_allies.append(ally)

	var deployment_time: float = (1.0 - support_field_progress) * SUPPORT_FIELD_TRANSITION
	var deployed_step: float = delta
	if not injured_allies.is_empty():
		if not support_field_active:
			Signalbus.combat_sound.emit(&"enemy3_heal", global_position, self)
		support_retraction_remaining = SUPPORT_RETRACTION_DELAY
		support_field_active = true
	else:
		deployed_step = minf(delta, support_retraction_remaining)
		support_retraction_remaining = maxf(0.0, support_retraction_remaining - delta)
		if is_zero_approx(support_retraction_remaining):
			support_retraction_remaining = 0.0
		support_field_active = support_retraction_remaining > 0.0

	support_field_progress = move_toward(
		support_field_progress, 1.0, deployed_step / SUPPORT_FIELD_TRANSITION
	)
	support_field_progress = move_toward(
		support_field_progress, 0.0, (delta - deployed_step) / SUPPORT_FIELD_TRANSITION
	)
	_update_support_visual()

	if support_field_can_heal():
		_heal_support_allies(injured_allies, deployment_time, deployed_step, previous_resize)
	else:
		support_heal_progress.clear()


## Immediately retract the field and discard this provider's incomplete healing progress.
## Other providers and their healing progress are unaffected.
func _retract_support_field() -> void:
	support_field_active = false
	support_field_progress = 0.0
	support_retraction_remaining = 0.0
	support_heal_progress.clear()
	_update_support_visual()


## Apply the eased ordinary deployment and independent enhancement resize to the artwork.
func _update_support_visual() -> void:
	var eased: float = smoothstep(0.0, 1.0, support_field_progress)
	support_field.visible = support_field_progress > 0.0
	support_field.scale = support_field_scale * eased * support_radius_multiplier(
		support_resize_progress
	)
	support_field.self_modulate.a = support_field_alpha * eased


## Return the seconds an ally was within the visible radius during the full-deployment
## subinterval. A monotonic resize can cross its center at most once; bisect only that case.
func _support_coverage_seconds(
	required_multiplier: float, start: float, finish: float, previous_resize: float
) -> float:
	if finish <= start:
		return 0.0
	var start_inside: bool = required_multiplier <= support_radius_multiplier(
		_support_resize_after(previous_resize, start)
	)
	var end_inside: bool = required_multiplier <= support_radius_multiplier(
		_support_resize_after(previous_resize, finish)
	)
	if start_inside == end_inside:
		return finish - start if start_inside else 0.0
	var low: float = start
	var high: float = finish
	for step: int in 16:
		var midpoint: float = (low + high) * 0.5
		var inside: bool = required_multiplier <= support_radius_multiplier(
			_support_resize_after(previous_resize, midpoint)
		)
		if inside == start_inside:
			low = midpoint
		else:
			high = midpoint
	return low - start if start_inside else finish - high


## Accumulate independent healing pulse timers for injured allies inside the actual visible
## field. Ordinary support grants 1 HP per second; enhanced support grants 5 HP per 0.75 s.
## Leaving coverage, suppression, full health or a change of healing mode discards progress.
func _heal_support_allies(
	allies: Array[EnemyShip], start: float, finish: float, previous_resize: float
) -> void:
	var next_progress: Dictionary[int, float] = {}
	var interval: float = ENHANCED_HEAL_INTERVAL if enhancement_active else SUPPORT_HEAL_INTERVAL
	var amount: int = ENHANCED_HEAL_AMOUNT if enhancement_active else 1
	var base_radius: float = (support_detection.shape as CircleShape2D).radius
	for ally: EnemyShip in allies:
		var ally_id: int = ally.get_instance_id()
		var required: float = support_detection.to_local(ally.global_position).length() / base_radius
		var seconds: float = _support_coverage_seconds(required, start, finish, previous_resize)
		var progress: float = support_heal_progress.get(ally_id, 0.0) + seconds
		var pulses: int = floori((progress + 0.000001) / interval)
		var missing_hp: int = int(ally.hpbar.max_value) - ally.health
		var healed_hp: int = mini(pulses * amount, missing_hp)
		if healed_hp > 0:
			ally.health += healed_hp
			ally._show_health_bar()
		if (ally.health < int(ally.hpbar.max_value)
			and required <= support_radius_multiplier(support_resize_progress)):
			next_progress[ally_id] = maxf(0.0, progress - float(pulses) * interval)
	support_heal_progress = next_progress

var contact_damage_active: bool = false

## Emit contact damage once per second while overlapping the player, except during stun.
func detect_player() -> void:
	if contact_damage_active:
		return
	contact_damage_active = true
	while alive and is_instance_valid(player) and overlaps_body(player):
		if not is_stunned():
			Signalbus.emit_contact(Signalbus.hit, global_position, Vector2.ZERO, death_identity())
		await get_tree().create_timer(1.0, false).timeout
	contact_damage_active = false

## Return muzzle-local dashes spaced from zero to 200 px, omitting only dashes
## whose rectangles would overlap the centered upright warning glyph.
func _railgun_warning_dots() -> Array[Rect2]:
	var dots: Array[Rect2] = []
	for distance: int in range(0, int(RAILGUN_WARNING_LENGTH), int(RAILGUN_DASH_SPACING)):
		var length: float = minf(RAILGUN_DASH_LENGTH, RAILGUN_WARNING_LENGTH - distance)
		var dot: Rect2 = Rect2(distance, -2.0, length, 4.0)
		var center: Vector2 = Vector2(warning_clearance + RAILGUN_DASH_LENGTH, 0.0)
		if center.distance_to(center.clamp(dot.position, dot.end)) >= warning_clearance:
			dots.append(dot)
	return dots

## Draw the muzzle-aligned warning, leaving the upright glyph clear of every dash.
func _draw_railgun_warning() -> void:
	for dot: Rect2 in _railgun_warning_dots():
		railgun_warning_line.draw_rect(dot, Color("#cb8eff"))


## Show the warning and aligned dotted line only when entered, unstunned and nearing fire.
func warning_RG() -> void:
	if not railgun_entered or is_stunned():
		if is_instance_valid(railgun_warning_line):
			railgun_warning_line.hide()
		return
	if $RGShootTimer.time_left <= 3.0:
		if !warning_sign.visible:
			warning_sign.visible = true
			warning_sign.play()
	elif warning_sign.visible:
		warning_sign.hide()
		warning_sign.stop()
		warning_sign.frame = 0
	if is_instance_valid(railgun_warning_line):
		railgun_warning_line.visible = warning_sign.visible

var alive: bool = true
var hit_flash: Tween
var shield_flash: Tween
var mine_attack_active: bool = false
var mine_attack_tween: Tween
var mine_attack_base_speed: float = 0.0
const MINE_SLOW_FACTOR: float = 0.59049

## Route player contact or incoming player-projectile collision to the appropriate handler; railgunners skip contact damage.
func _on_body_entered(body: Node2D) -> void:
	if body == player:
		if type != Wavecontrol.ENEMY5:
			detect_player()
	elif body is PlayerProjectileScript:
		intercept_projectile(body as PlayerProjectileScript)

# Both the tank hull and shield area report here. One shared entry point
# prevents callback ordering from changing the result of a projectile hit.
# Player bullets also use this for high-speed swept collision checks.
## Route a valid projectile to shield or hull; enhanced shields protect only the forward arc.
## Optional world impact comes from a swept ray or wave section.
## A body overlap without a swept contact uses the projectile's current world position.
func intercept_projectile(
		projectile: PlayerProjectileScript, impact: Vector2 = Vector2.INF
	) -> void:
	if !alive or !is_instance_valid(projectile) or projectile.is_queued_for_deletion():
		return
	var point: Vector2 = projectile.global_position if impact == Vector2.INF else impact
	if is_instance_valid(dreadnaught):
		dreadnaught.intercept(projectile, point)
		return
	if shield_blocks_at(point) or (impact == Vector2.INF and
			_segment_crosses_enhanced_shield(projectile.previous_position, point)):
		_absorb_shield_hit(projectile, impact)
	elif projectile.register_hit(self):
		var laser_hit: bool = projectile.weapon_mode == Modecontrol.PRIMARY3
		if laser_hit:
			_record_laser_hit(projectile, impact, false)
		else:
			projectile.spawn_hull_impact(point)
		_take_damage(projectile.damage, laser_hit)

## Refresh the target-local laser effect after a unique shield or hull hit.
## Overlap-only hits use the nearest active collider's incoming edge for their hotspot.
func _record_laser_hit(projectile: PlayerProjectileScript, impact: Vector2, shield: bool) -> void:
	var point: Vector2 = projectile.global_position if impact == Vector2.INF else impact
	var direction: Vector2 = projectile.linear_velocity.normalized()
	if impact == Vector2.INF and not (shield and has_enhanced_shield_geometry()):
		if shield:
			point = LaserFeedback.entry_point(point, direction, $%ShieldCollision)
		else:
			var nearest: float = INF
			for child: Node in get_children():
				if child is CollisionShape2D and not child.disabled:
					var candidate: Vector2 = LaserFeedback.entry_point(point, direction, child)
					if candidate != point and candidate.distance_squared_to(point) < nearest:
						nearest = candidate.distance_squared_to(point)
						impact = candidate
			if impact != Vector2.INF:
				point = impact
	if not is_instance_valid(laser_contact):
		laser_contact = LaserFeedback.new()
		add_child(laser_contact)
	laser_contact.strike(point, direction, shield)


## Apply a previously deduplicated blade strike to live enemy hulls.
## Ordinary active shields preserve their legacy protection; an expanded shield only
## blocks a dash if its real arc collider was intersected. Only lasers break shield HP.
func receive_dash_blade_hit(amount: int, shield_contact: bool = false, boss_zone: int = 0) -> void:
	if not alive or amount <= 0:
		return
	if is_instance_valid(dreadnaught):
		dreadnaught._damage_zone(boss_zone, amount, global_position, false, true)
		return
	if is_tank_shield_active() and (not has_enhanced_shield_geometry() or shield_contact):
		return
	_take_damage(amount, false, true)

## Consume a unique shield hit; only lasers can damage the ordinary shield HP.
## The enhanced arc is indestructible while enhanced; stun and expiry still suppress it.
## Registered strikes emit scaled impacts; wave strips retain their separate absorption routine.
func _absorb_shield_hit(bullet: PlayerProjectileScript, impact: Vector2) -> void:
	if not is_tank_shield_active() or not bullet.register_hit(self):
		return
	var previous_shield: int = tank_shield_hp
	if bullet.weapon_mode == Modecontrol.PRIMARY3:
		if not (enhancement_active and has_enhanced_shield_geometry()):
			tank_shield_hp = maxi(0, tank_shield_hp - bullet.damage)
	elif bullet.weapon_mode == Modecontrol.PRIMARY1:
		# The registered hit may already have queued the regular shot for deletion.
		bullet.queue_free()
	var point: Vector2 = bullet.global_position if impact == Vector2.INF else impact
	var outward: Vector2 = global_position.direction_to(point)
	if outward.is_zero_approx():
		outward = -bullet.linear_velocity.normalized()
	Savecontrol.add_stat("damage_dealt", previous_shield - tank_shield_hp)
	damage_readout = DamageNumber.record(self, damage_readout, previous_shield - tank_shield_hp, true)
	var breaking: bool = previous_shield > 0 and tank_shield_hp == 0
	if bullet.weapon_mode == Modecontrol.PRIMARY3:
		_record_laser_hit(bullet, impact, true)
		if not breaking:
			Signalbus.combat_sound.emit(&"shield_impact", point, null)
			return
	bullet.spawn_shield_impact(point, outward, breaking)
	if shield_flash != null and shield_flash.is_valid():
		shield_flash.kill()
	if tank_shield_hp == 0:
		_sync_tank_shield()
		$%ShieldRegen.start()
	shield_flash = create_tween()
	if has_enhanced_shield_geometry():
		enhanced_shield_visual.self_modulate = Color(2.0, 2.0, 2.0)
		shield_flash.tween_property(enhanced_shield_visual, "self_modulate", Color.WHITE, 0.1)
	else:
		$%Shield.self_modulate = Color(4.0, 4.0, 4.0, 0.3)
		shield_flash.tween_property($%Shield, "self_modulate", Color(1.0, 1.0, 1.0, 0.3), 0.1)

## Apply one mine explosion's direct hull damage, even to shielded allies.
## Preserve wave progression and rewards, but do not credit friendly-fire damage to the player.
func receive_mine_damage(amount: int) -> void:
	_take_damage(amount, false, false, false)


## Reduce live enemy health immediately, refresh the visual bar and handle death.
## Laser contacts use continuous feedback; environmental hits can opt out of damage credit.
func _take_damage(amount: int, laser_hit: bool = false, dash_hit: bool = false,
		player_damage: bool = true) -> void:
	if !alive:
		return
	var previous_health: int = health
	health = maxi(0, health - maxi(0, amount))
	if player_damage:
		Savecontrol.add_stat("damage_dealt", previous_health - health)
	damage_readout = DamageNumber.record(self, damage_readout, previous_health - health, false)
	_show_health_bar()
	if hit_flash != null and hit_flash.is_valid():
		hit_flash.kill()
	skin.self_modulate = Color.WHITE if laser_hit else Color(4.0, 4.0, 4.0)
	if health == 0:
		alive = false
		_spawn_destruction(laser_hit)
		if is_instance_valid(harvester):
			harvester.interrupt()
		if is_instance_valid(dreadnaught):
			dreadnaught.interrupt_tractor()
		if type == Wavecontrol.ENEMY3:
			_retract_support_field()
		Savecontrol.add_stat("enemies_defeated", 1)
		var points: int = score_amount
		if campaign_generation == Wavecontrol.spawn_generation and campaign_spawn_id >= 0:
			points = Savecontrol.score_kill(score_amount, dash_hit, stun_remaining > 0.0,
				_inside_gravity_well(), enhancement_active)
			if points > score_amount:
				_show_score_bonus(points - score_amount)
		Signalbus.score.emit(points)
		Signalbus.money.emit(reward_amount)
		Signalbus.kc_point.emit(campaign_generation, campaign_spawn_id)
		queue_free()
		return
	if is_instance_valid(harvester):
		harvester.cancel_laser_if_critical()
	if not laser_hit:
		hit_flash = create_tween()
		hit_flash.tween_property(skin, "self_modulate", Color.WHITE, 0.1)

## Capture the enemy hull and emit its positional explosion before gameplay removal.
## Procedural Harvester artwork is rasterized from the same native hull draw commands.
## A lethal laser hit boosts only the cosmetic blast, leaving rewards and death timing unchanged.
func _spawn_destruction(laser_hit: bool = false) -> void:
	Signalbus.combat_sound.emit(&"explosion", global_position, null)
	var drift: Vector2 = motion_velocity + gravity_velocity + repulsion_velocity
	if is_instance_valid(dreadnaught):
		var visual: Node2D = dreadnaught.visual
		var pose: Transform2D = visual.global_transform * Transform2D(0.0,
			Vector2.ONE * visual.PIXEL, 0.0, Vector2.ZERO)
		Destruction.from_texture(get_parent(), visual.capture_hull(), pose,
			Vector2(visual.ORIGIN), drift, Impact.RAILGUN_VIOLET, false, laser_hit)
	elif is_instance_valid(harvester):
		var visual: HarvesterVisual = harvester.visual
		var frame: Texture2D = visual.capture_hull()
		var pose: Transform2D = visual.global_transform * Transform2D(PI * 0.5,
			Vector2.ONE * visual.PIXEL, 0.0,
			Vector2(0.0, -visual.PIXEL * 0.5) + visual.impact_offset)
		Destruction.from_texture(get_parent(), frame, pose,
			Vector2(visual.SNAPSHOT_ORIGIN), drift, Impact.RAILGUN_VIOLET, false, laser_hit)
	else:
		var glow_tint: Color = ship_glow.self_modulate
		var color: Color = Color.from_hsv(glow_tint.h, 0.85, 1.0)
		Destruction.from_sprite(get_parent(), skin, drift, color, false, laser_hit)


## Start a guarded mine attack with the original slowdown, windup and recovery timing.
## A single cancellable tween prevents a pending deployment from firing after a stun.
func _on_mine_timer_timeout() -> void:
	if mine_attack_active or enhancement_active or not alive or is_stunned():
		return
	mine_attack_active = true
	mine_attack_base_speed = speed
	skin.play()
	mine_attack_tween = create_tween()
	mine_attack_tween.tween_property(self, "speed", mine_attack_base_speed * MINE_SLOW_FACTOR, 0.05)
	mine_attack_tween.tween_interval(2.0)
	mine_attack_tween.tween_callback(_release_mine)
	mine_attack_tween.tween_property(self, "speed", mine_attack_base_speed, 0.05)
	mine_attack_tween.tween_callback(_finish_mine_attack)

## Leave a mine behind the ORB along its patrol route, independent of player position.
func _release_mine() -> void:
	if not mine_attack_active or not alive or is_stunned() or not is_instance_valid(player):
		return
	var mine: RigidBody2D = mine_scene.instantiate() as RigidBody2D
	var direction: float = global_rotation + PI * 0.5 + randf_range(-0.25, 0.25)
	mine.set("attacker", death_identity())
	mine.position = mine_spawn.global_position
	mine.rotation = direction
	mine.linear_velocity = Vector2(0, 25).rotated(direction)
	Signalbus.mine_dispense.emit(mine)
	Signalbus.combat_sound.emit(&"enemy6_deploy", mine_spawn.global_position, self)
	skin.play_backwards()

## Clear completed mine-attack state after its original recovery interval.
func _finish_mine_attack() -> void:
	mine_attack_active = false
	mine_attack_tween = null

## Cancel a pending mine windup/recovery without spawning a mine or retaining a slowdown.
func _cancel_mine_attack() -> void:
	if not mine_attack_active:
		return
	if mine_attack_tween != null and mine_attack_tween.is_valid():
		mine_attack_tween.kill()
	speed = mine_attack_base_speed
	skin.stop()
	skin.frame = 0
	_finish_mine_attack()

## Calculate the railgun's desired hull heading in radians; requires a valid player and muzzle.
## Preserve the original travel-time prediction and its 0.8-second lead cap. Aim from the
## hull pivot so the forward-offset muzzle points along the predicted direction as it turns.
func _railgun_aim_heading() -> float:
	var travel_seconds: float = railgun_muzzle.global_position.distance_to(
		player.global_position) / (absf(RGbullet_speed) * (ENHANCED_RAILGUN_SPEED if enhancement_active else 1.0))
	var lead: Vector2 = player.global_position + player.velocity * minf(travel_seconds, 0.8)
	var offset: Vector2 = lead - global_position
	return global_rotation if offset.is_zero_approx() else offset.angle()


## Fire along the actual barrel only when alive, unstunned and inside the arena.
## Predictive tracking happens during movement; do not snap the hull at the firing instant.
## A spawned shot starts a fresh world-space backward kick independently of normal movement.
## Temporarily suppress self-propelled steering, then restore it smoothly; spawn a cosmetic flash.
func _on_shoot_timer_timeout() -> void:
	if not alive or is_stunned() or not railgun_entered or not is_instance_valid(player):
		return
	var bullet: RigidBody2D = bullet_scene.instantiate() as RigidBody2D
	# The barrel points along local +X; the projectile travels along its local -Y.
	var direction: float = railgun_muzzle.global_rotation + PI * 0.5
	bullet.set("attacker", death_identity())
	bullet.position = railgun_muzzle.global_position
	bullet.rotation = direction
	var speed_multiplier: float = ENHANCED_RAILGUN_SPEED if enhancement_active else 1.0
	var shot_velocity: Vector2 = Vector2(0, RGbullet_speed * speed_multiplier).rotated(direction)
	bullet.linear_velocity = shot_velocity
	Signalbus.shot_RG.emit(bullet)
	if bullet.is_inside_tree():
		# A new shot overrides the residual kick so enhanced bursts never inherit
		# a sideways recoil component from the previous firing angle.
		railgun_recoil_velocity = -shot_velocity.normalized() * RAILGUN_RECOIL_SPEED
		railgun_recoil_lock_remaining = RAILGUN_RECOIL_KICK_SECONDS + RAILGUN_RECOIL_STEERING_RECOVERY
		var flash: RailgunMuzzleFlash = RailgunMuzzleFlash.new()
		get_parent().add_child(flash)
		flash.start_at(railgun_muzzle.global_position, direction)

## Allocate one reusable Ion Blaster effect per cockpit antenna for Tanks only.
## Requires the ready scene markers; the Tank owns and frees both effects.
func _prepare_tank_muzzle_flashes() -> void:
	for muzzle: Marker2D in tank_muzzles:
		var flash: Primary1Flash = Primary1Flash.new()
		flash.outer_tint = Primary1Flash.PURPLE
		flash.middle_tint = Primary1Flash.LAVENDER
		flash.inner_tint = Primary1Flash.PALE_PURPLE
		muzzle.add_child(flash)
		tank_muzzle_flashes.append(flash)


## Advance the Tank's eight-second attack clock in active, unstunned physics time.
## Fire a simultaneous volley only after the hull enters the arena.
func _update_tank_attack(delta: float) -> void:
	if not alive or is_stunned() or not _hull_arena().grow(1.0).has_point(global_position):
		return
	tank_attack_remaining -= delta
	if tank_attack_remaining <= 0.0:
		_fire_tank_volley()
		tank_attack_remaining = TANK_SHOT_INTERVAL


## Emit one stock purple Ion Blaster shot from each cockpit antenna in the same tick.
## Both barrels share the hull heading, not a convergence point; their flash and
## recoil occur only on successful launch. Recoil adds to existing glide per shot.
func _fire_tank_volley() -> void:
	var shot_speed: float = float(Modecontrol.modes[Modecontrol.PRIMARY1]["bullet_speed"])
	for index: int in tank_muzzles.size():
		var muzzle: Marker2D = tank_muzzles[index]
		var bullet: RigidBody2D = bullet_scene.instantiate() as RigidBody2D
		bullet.configure_tank_shot()
		bullet.set("attacker", death_identity())
		bullet.position = muzzle.global_position
		bullet.rotation = muzzle.global_rotation
		var shot_velocity: Vector2 = Vector2(0.0, shot_speed).rotated(bullet.rotation)
		bullet.linear_velocity = shot_velocity
		Signalbus.shot_RG.emit(bullet)
		if bullet.is_inside_tree():
			tank_muzzle_flashes[index].start()
			motion_velocity -= shot_velocity.normalized() * PlayerShipScript.PRIMARY1_RECOIL_SPEED


## Absorb a projectile whose actual shield sensor was contacted (including wave strips).
## The impact is a world point; geometric overlap is established by the caller.
func intercept_shield_projectile(projectile: PlayerProjectileScript, impact: Vector2) -> void:
	if is_tank_shield_active() and is_instance_valid(projectile):
		_absorb_shield_hit(projectile, impact)


## Absorb ordinary projectile overlaps with the real tank shield sensor.
func _on_tank_shield_body_entered(body: Node2D) -> void:
	if body is PlayerProjectileScript:
		intercept_shield_projectile(body as PlayerProjectileScript, body.global_position)

## Restore tank shield HP after the extended break cooldown, respecting stun suppression.
func _on_shield_regen_timeout() -> void:
	tank_shield_hp = max_tank_shield_hp
	_sync_tank_shield()

## Return a rotation-independent radius covering all current animation frames.
func _sprite_radius(sprite: AnimatedSprite2D) -> float:
	var radius: float = 0.0
	for frame: int in sprite.sprite_frames.get_frame_count(sprite.animation):
		var texture: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, frame)
		if texture != null:
			radius = maxf(radius, (texture.get_size() * sprite.scale).length() * 0.5)
	return radius

## Compute a conservative railgun screen margin from the ship and warning artwork.
func _railgun_visual_margin() -> float:
	var margin: float = RAILGUN_SCREEN_MARGIN
	for sprite: AnimatedSprite2D in [skin, warning_sign]:
		margin = maxf(margin, sprite.position.length() + _sprite_radius(sprite) + 8.0)
	return margin

## Return the viewport converted to world coordinates, inset by the requested visual margin.
## Cap the margin in small windows so the arena remains nonempty.
func _inset_arena(radius: float) -> Rect2:
	var inverse: Transform2D = get_canvas_transform().affine_inverse()
	var view: Rect2 = get_viewport_rect()
	var first: Vector2 = inverse * view.position
	var last: Vector2 = inverse * view.end
	var world: Rect2 = Rect2(first, last - first).abs()
	var margin: float = minf(radius, minf(world.size.x, world.size.y) * 0.45)
	return world.grow(-margin)

## Return the side limits allowing partial hull visibility for the registered enemy type.
## The corner bevel is applied separately to prevent two-edge clipping below 50 percent.
func _hull_arena() -> Rect2:
	return _inset_arena(float(HullBounds.LIMITS[type].x))


## Return a movement target clamped to the shared side and corner hull limits.
func _clamp_hull_goal(point: Vector2, arena: Rect2) -> Vector2:
	return HullBounds.clamp_goal(point, arena, HullBounds.bevel(type, arena))

## Return the warning-aware steering box expanded by up to 20 pixels per side.
## Small viewports reserve at least half of the available margin for recoil.
func _railgun_arena() -> Rect2:
	var original: Rect2 = _inset_arena(railgun_margin)
	var outer: Rect2 = _hull_arena()
	var spare: float = minf(outer.size.x - original.size.x, outer.size.y - original.size.y) * 0.25
	return original.grow(minf(RAILGUN_MOVEMENT_EXPANSION, maxf(0.0, spare)))


## Return whether the SPEAR center lies in the inclusive steering box, allowing float noise.
func _railgun_inside_movement_box(arena: Rect2) -> bool:
	return arena.grow(0.01).has_point(global_position)


## Keep normal motion in the steering box after entry, then apply separate firing recoil.
## A ship already outside the box can glide inward without a positional snap.
## previous_position precedes ordinary motion; recoil_displacement is the world-space kick.
func _update_railgun_bounds(previous_position: Vector2, recoil_displacement: Vector2) -> void:
	var arena: Rect2 = _railgun_arena()
	if not railgun_entered:
		var bounded: Vector2 = TacticsScript.clamp_to_arena(global_position, arena)
		if global_position.distance_to(bounded) <= 1.0:
			global_position = bounded
			railgun_entered = true
			$RGShootTimer.start()
		return
	# Only recoil may increase the distance outside the normal movement box.
	_constrain_motion(previous_position, arena, false)
	_apply_railgun_recoil(recoil_displacement)


## Apply a recoil displacement along its original heading, limited only by the hull-safe box.
## At the physical limit, stop the kick instead of redirecting it along the edge.
## A viewport resize may put a ship outside the new bounds; never push it farther out.
func _apply_railgun_recoil(displacement: Vector2) -> void:
	if displacement.is_zero_approx():
		return
	var arena: Rect2 = _hull_arena()
	var start: Vector2 = global_position
	var fraction: float = HullBounds.recoil_fraction(
		start, displacement, arena, HullBounds.bevel(type, arena))
	global_position = start + displacement * fraction
	if fraction < 1.0:
		railgun_recoil_velocity = Vector2.ZERO


## Configure a narrow central hull and separate swept-wing colliders. Use the
## authored Relay pixel footprint rather than a large rectangle enclosing empty space.
func _configure_harvester_collision() -> void:
	var center: ConvexPolygonShape2D = ConvexPolygonShape2D.new()
	var outline: PackedVector2Array = Geometry2D.convex_hull(PackedVector2Array([
		Vector2(54, -5), Vector2(38, -10), Vector2(20, -19), Vector2(-9, -28),
		Vector2(-35, -12), Vector2(-53, -4), Vector2(-53, 4), Vector2(-35, 12),
		Vector2(-9, 28), Vector2(20, 19), Vector2(38, 10), Vector2(54, 5)
	]))
	outline.remove_at(outline.size() - 1)
	center.points = outline
	$CollisionShape2D.rotation = 0.0
	$CollisionShape2D.scale = Vector2.ONE
	$CollisionShape2D.shape = center
	for side: int in [-1, 1]:
		var wing: ConvexPolygonShape2D = ConvexPolygonShape2D.new()
		wing.points = PackedVector2Array([
			Vector2(-6, side * 24), Vector2(-9, side * 33),
			Vector2(-33, side * 54), Vector2(-27, side * 42)
		])
		var collider: CollisionShape2D = CollisionShape2D.new()
		collider.shape = wing
		add_child(collider)


## Return whether the expanded annular shield is currently the active form.
## Remains true during visual retraction while the shield is still functional.
func has_enhanced_shield_geometry() -> bool:
	return tank_shield_transition_managed and enhanced_shield_progress > 0.0


## Return whether an active shield occupies this world impact point. For the enhanced
## arc, query only the currently revealed local polygon, leaving the interior/rear exposed.
func shield_blocks_at(world_point: Vector2) -> bool:
	if not is_tank_shield_active():
		return false
	if not has_enhanced_shield_geometry():
		return true
	var polygon: PackedVector2Array = EnhancedTankShield.points_for_rows(
		enhanced_shield_visual.revealed_half_rows
	)
	return Geometry2D.is_point_in_polygon(to_local(world_point), polygon)


## Return whether a swept segment crossed the active expanded shield, even if the hull
## callback arrived before the shield callback during a fast projectile physics step.
func _segment_crosses_enhanced_shield(start: Vector2, finish: Vector2) -> bool:
	if not is_tank_shield_active() or not has_enhanced_shield_geometry():
		return false
	if shield_blocks_at(start) or shield_blocks_at(finish):
		return true
	var local_start: Vector2 = to_local(start)
	var local_finish: Vector2 = to_local(finish)
	var polygon: PackedVector2Array = EnhancedTankShield.points_for_rows(
		enhanced_shield_visual.revealed_half_rows
	)
	for index: int in polygon.size():
		if Geometry2D.segment_intersects_segment(local_start, local_finish,
			polygon[index], polygon[(index + 1) % polygon.size()]) != null:
			return true
	return false


## Apply one nonstacking Harvester enhancement to a live ally.
## Restore full hull HP at the increased maximum; timed roles expire after fifteen seconds,
## while railgun and mineship enhancements end only after their respective special bursts.
func apply_harvester_enhancement() -> bool:
	if not alive or is_queued_for_deletion() or enhancement_active or type in [Wavecontrol.ENEMY7, Wavecontrol.ENEMY8]:
		return false
	enhancement_active = true
	enhancement_remaining = ENHANCEMENT_SECONDS
	enhancement_base_health = int(hpbar.max_value)
	_set_enhanced_max_health(roundi(enhancement_base_health * ENHANCED_HEALTH), true)
	match type:
		Wavecontrol.ENEMY4:
			max_tank_shield_hp = roundi(max_tank_shield_hp * ENHANCED_SHIELD_HEALTH)
			tank_shield_hp = max_tank_shield_hp
			_begin_tank_shield_transition()
		Wavecontrol.ENEMY3:
			support_heal_progress.clear()
		Wavecontrol.ENEMY5:
			enhanced_shots_remaining = 3
			enhanced_attack_delay = 0.6
			$RGShootTimer.paused = true
		Wavecontrol.ENEMY6:
			_cancel_mine_attack()
			enhanced_shots_remaining = 5
			enhanced_attack_delay = 0.7
			$MineTimer.paused = true
	_start_enhancement_particles()
	return true


## Set a living enemy's positive maximum HP immediately and ease its displayed fill.
## Restore full HP on enhancement when requested; otherwise preserve its current fraction
## with a minimum of one HP. The caller must not invoke this for a dead enemy.
func _set_enhanced_max_health(maximum: int, restore_full: bool = false) -> void:
	var fraction: float = float(health) / hpbar.max_value
	var displayed_fraction: float = hpbar.ratio
	hpbar.max_value = maximum
	health = maximum if restore_full else clampi(roundi(fraction * maximum), 1, maximum)
	# Retain the visible fraction across changes of capacity; only the true HP is instant.
	hpbar.ratio = displayed_fraction
	_show_health_bar()


## Advance buff lifetime or special attack sequence; stunned burst ships wait without
## losing their remaining shots. Railgun bursts begin only when fully in the arena.
func _update_enhancement(delta: float) -> void:
	if type not in [Wavecontrol.ENEMY5, Wavecontrol.ENEMY6]:
		enhancement_remaining -= delta
		if enhancement_remaining <= 0.0:
			_end_enhancement()
		return
	if type == Wavecontrol.ENEMY5:
		$RGShootTimer.paused = true
	else:
		$MineTimer.paused = true
	if is_stunned() or (type == Wavecontrol.ENEMY5 and not railgun_entered):
		return
	enhanced_attack_delay -= delta
	if enhanced_attack_delay > 0.0:
		return
	if type == Wavecontrol.ENEMY5:
		_on_shoot_timer_timeout()
		enhanced_attack_delay = 0.65
	else:
		mine_attack_active = true
		skin.play()
		_release_mine()
		mine_attack_active = false
		enhanced_attack_delay = 0.5
	enhanced_shots_remaining -= 1
	if enhanced_shots_remaining <= 0:
		_end_enhancement()


## Restore base maximum HP, movement, support/shield stats and normal attack clocks.
## Preserve existing damage proportion and respect any current stun.
func _end_enhancement() -> void:
	enhancement_active = false
	_set_enhanced_max_health(enhancement_base_health)
	if type == Wavecontrol.ENEMY4:
		max_tank_shield_hp = 25
		tank_shield_hp = mini(tank_shield_hp, max_tank_shield_hp)
		_sync_tank_shield()
	elif type == Wavecontrol.ENEMY3:
		support_heal_progress.clear()
	elif type == Wavecontrol.ENEMY5:
		$RGShootTimer.start()
		$RGShootTimer.paused = is_stunned()
	elif type == Wavecontrol.ENEMY6:
		$MineTimer.start()
		$MineTimer.paused = is_stunned()
	if is_instance_valid(enhancement_particles):
		enhancement_particles.emitting = false


## Create the enhanced arc collider and visual, then begin a sequential shield swap.
## Its polygon updates only when the number of revealed pixel rows changes.
## Preserve current progress if re-enhanced while the prior shield is retracting.
func _begin_tank_shield_transition() -> void:
	if not is_instance_valid(enhanced_shield_collision):
		enhanced_shield_collision = CollisionPolygon2D.new()
		enhanced_shield_collision.polygon = EnhancedTankShield.shield_points()
		enhanced_shield_collision.disabled = true
		$TankShield.add_child(enhanced_shield_collision)
		enhanced_shield_visual = EnhancedTankShield.new()
		enhanced_shield_visual.hide()
		$TankShield.add_child(enhanced_shield_visual)
	if not tank_shield_transition_managed:
		normal_shield_progress = 1.0 if tank_shield_deployed else 0.0
		enhanced_shield_progress = 0.0
		tank_shield_transition_managed = true
	_sync_transition_shield_geometry()


## Advance shield transitions in active physics time. Retract the old form completely
## before deploying the other; interrupted animations reverse from their present progress.
## Stun, recovery or shield break retracts the art but suppresses collision immediately.
func _advance_tank_shield_transition(delta: float) -> void:
	if not tank_shield_transition_managed or delta <= 0.0:
		return
	var step: float = delta / ENHANCEMENT_TRANSITION
	if not _tank_shield_available():
		normal_shield_progress = move_toward(normal_shield_progress, 0.0, step)
		enhanced_shield_progress = move_toward(enhanced_shield_progress, 0.0, step)
	elif enhancement_active:
		var retract: float = minf(step, normal_shield_progress)
		normal_shield_progress = maxf(0.0, normal_shield_progress - retract)
		enhanced_shield_progress = move_toward(enhanced_shield_progress, 1.0, step - retract)
	else:
		var retract: float = minf(step, enhanced_shield_progress)
		enhanced_shield_progress = maxf(0.0, enhanced_shield_progress - retract)
		normal_shield_progress = move_toward(normal_shield_progress, 1.0, step - retract)
	_sync_transition_shield_geometry()
	# Once the normal shield has finished its transition, return to the original tank code.
	if not enhancement_active and enhanced_shield_progress <= 0.0:
		if normal_shield_progress >= 1.0 or not _tank_shield_available():
			if normal_shield_progress >= 1.0 or normal_shield_progress <= 0.0:
				tank_shield_transition_managed = false


## Paint the ordinary shield's authored frames and the outward-sweeping hollow enhanced arc.
## Use the same revealed rows for the polygon and art; no invisible collision
## during suppression or the gap between shields. The original collider is deployed
## only after the ordinary sprite has finished its authored deployment.
func _sync_transition_shield_geometry() -> void:
	var ordinary: AnimatedSprite2D = $%Shield
	ordinary.stop()
	var last_frame: int = ordinary.sprite_frames.get_frame_count("default") - 1
	ordinary.rotation_degrees = 90.0
	ordinary.self_modulate = Color(1.0, 1.0, 1.0, 0.3)
	ordinary.frame = clampi(roundi((1.0 - normal_shield_progress) * last_frame), 0, last_frame)
	ordinary.visible = normal_shield_progress > 0.0
	tank_shield_deployed = is_tank_shield_active()
	var normal_active: bool = tank_shield_deployed and not has_enhanced_shield_geometry()
	$%ShieldCollision.set_deferred("disabled", not normal_active)
	if enhanced_shield_visual.set_reveal_progress(enhanced_shield_progress):
		if enhanced_shield_visual.revealed_half_rows > 0:
			var polygon: PackedVector2Array = EnhancedTankShield.points_for_rows(
				enhanced_shield_visual.revealed_half_rows
			)
			enhanced_shield_collision.set_deferred("polygon", polygon)
	enhanced_shield_collision.set_deferred("disabled",
		not (tank_shield_deployed and has_enhanced_shield_geometry()))


## Start or reuse a purple pixel emitter for this enhancement, with no overlay ring.
func _start_enhancement_particles() -> void:
	if not is_instance_valid(enhancement_particles):
		enhancement_particles = BuffParticles.new()
		add_child(enhancement_particles)
		var radius: float = $CollisionShape2D.shape.get_rect().size.length() * 0.38
		enhancement_particles.configure(radius)
	enhancement_particles.emitting = true


## Notify the Harvester controller immediately after one of its pickup shields is broken.
func notify_harvest_broken(pickup: Node2D) -> void:
	if is_instance_valid(harvester):
		harvester.on_capture_broken(pickup)

	
## Capture original enemy artwork and enhancement state, independent of the enemy's lifetime.
func death_identity() -> Dictionary:
	var texture: Texture2D
	if is_instance_valid(dreadnaught):
		texture = dreadnaught.visual.capture_hull()
	elif is_instance_valid(harvester):
		texture = harvester.visual.capture_hull()
	else:
		texture = skin.sprite_frames.get_frame_texture(skin.animation, skin.frame)
	return {"enemy_id": Wavecontrol.enemies[type].id, "texture": texture,
		"enhanced": enhancement_active}

	
## Return whether a deployed, active gravity well contains this enemy's current center.
func _inside_gravity_well() -> bool:
	for well: Node in get_tree().get_nodes_in_group("gravity_wells"):
		if well.has_method("contains_active_point") and well.contains_active_point(global_position):
			return true
	return false

## Display a short pixel-aligned earned score bonus independently of the dying enemy node.
func _show_score_bonus(points: int) -> void:
	var parent: Node = get_parent()
	if parent == null:
		return
	var label: Label = Label.new()
	label.text = "+%d SCORE" % points
	label.add_theme_font_override("font", preload("res://assets/fonts/space_grotesk.ttf"))
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("#e2bc67"))
	label.add_theme_color_override("font_outline_color", Color("#101318"))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 20
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	label.global_position = global_position + Vector2(-40, -40)
	var tween: Tween = label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 42.0, 0.7)
	tween.tween_property(label, "modulate:a", 0.0, 0.7)
	tween.chain().tween_callback(label.queue_free)
