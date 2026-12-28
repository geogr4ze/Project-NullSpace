extends Node2D

const Pixels = preload("res://scripts/visuals/enemy7_pixels.gd")
const Visual = preload("res://scripts/visuals/enemy8_visual.gd")
const Mine = preload("res://scripts/combat/enemy8_chaos_mine.gd")
const Controls = preload("res://scripts/combat/player_controls.gd")
const Tactics = preload("res://scripts/ai/enemy_tactics.gd")
const SYSTEM_HP: int = 30
const REPAIR_SECONDS: float = 8.0
const TRACTOR_INTERVAL: float = 15.0
const TRACTOR_DURATION: float = 5.0
const TRACTOR_RANGE: float = 600.0
const TRACTOR_PULL: float = 155.0
const MINE_INTERVAL: float = 12.0
const PREFERRED_RANGE: float = 600.0
const ARMOR_ZONE: int = 0
const CORE_ZONE: int = 1
const TRACTOR_ZONE: int = 2
const LAUNCHER_ZONE: int = 3
var ship: Area2D
var visual: Visual
var tractor_hp: int = SYSTEM_HP
var launcher_hp: int = SYSTEM_HP
var tractor_repair: float = 0.0
var launcher_repair: float = 0.0
var tractor_clock: float = TRACTOR_INTERVAL
var mine_clock: float = 5.0
var tractor_remaining: float = 0.0
var elapsed: float = 0.0
var tractor_targets: Array[Vector2] = []

## Attach the authored hull and its exact rectangular damage zones to the ready enemy.
func _ready() -> void:
	ship = get_parent()
	visual = Visual.new()
	add_child(visual)
	ship.get_node("CollisionShape2D").disabled = true
	for rect: Rect2i in Visual.ARMOR:
		_add_collider(rect)
	for rect: Rect2i in [Visual.CORE, Visual.TRACTOR, Visual.LAUNCHER]:
		_add_collider(rect)

## Add a physical hull rectangle at its original pixel location; no invisible enclosing hitbox.
func _add_collider(rect: Rect2i) -> void:
	var region: Rect2 = Visual.world_rect(rect)
	var collider: CollisionShape2D = CollisionShape2D.new()
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = region.size
	collider.shape = shape
	collider.position = region.get_center()
	collider.set_meta("boss_zone", zone_for_rect(rect))
	ship.add_child.call_deferred(collider)

## Map one authored collider rectangle to its damage zone without position approximation.
func zone_for_rect(rect: Rect2i) -> int:
	if rect == Visual.CORE:
		return CORE_ZONE
	if rect == Visual.TRACTOR:
		return TRACTOR_ZONE
	if rect == Visual.LAUNCHER:
		return LAUNCHER_ZONE
	return ARMOR_ZONE


## Advance slow rangekeeping, independent repairs, periodic tractor and deployed mine timer.
## Attacks wait for the hull center to enter the shared playfield, never fire while stunned.
func tick(delta: float) -> void:
	elapsed += delta
	var arena: Rect2 = ship._hull_arena()
	var player: Node2D = ship.player
	var current: Vector2 = ship.global_position
	var entry: Vector2 = ship._clamp_hull_goal(current, arena)
	var inside: bool = current.distance_to(entry) < 0.02
	var goal: Vector2 = entry
	if inside:
		var distance: float = current.distance_to(player.global_position)
		if distance > PREFERRED_RANGE + 100.0:
			goal = player.global_position
		elif distance < PREFERRED_RANGE - 100.0:
			goal = Tactics.railgun_target(current, player.global_position, arena,
				PREFERRED_RANGE, 1.0)
		else:
			goal = current
		goal = ship._clamp_hull_goal(goal, arena)
	var desired: Vector2 = current.direction_to(goal) * minf(ship.speed, current.distance_to(goal))
	ship.motion_velocity = Controls.glide_velocity(ship.motion_velocity, desired,
		player.acceleration, delta)
	ship.rotation = Tactics.smooth_heading(ship.rotation, current.angle_to_point(player.global_position),
		1.25, delta)
	ship._apply_external_motion(delta)
	ship.get_node("Node2D").global_rotation = 0.0
	_advance_repairs(delta)
	if inside:
		_advance_attacks(delta)
	else:
		interrupt_tractor()
	_refresh_visual()

## Advance independent eight-second repair lockouts, restoring a system only when complete.
func _advance_repairs(delta: float) -> void:
	if tractor_repair > 0.0:
		tractor_repair = maxf(0.0, tractor_repair - delta)
		if tractor_repair == 0.0:
			tractor_hp = SYSTEM_HP
			tractor_clock = TRACTOR_INTERVAL
			Signalbus.combat_sound.emit(&"enemy8_repair", ship.global_position, ship)
	if launcher_repair > 0.0:
		launcher_repair = maxf(0.0, launcher_repair - delta)
		if launcher_repair == 0.0:
			launcher_hp = SYSTEM_HP
			mine_clock = MINE_INTERVAL
			Signalbus.combat_sound.emit(&"enemy8_repair", ship.global_position, ship)

## Periodically activate usable systems; a disabled emitter cannot pull or launch.
func _advance_attacks(delta: float) -> void:
	if tractor_hp > 0:
		tractor_clock -= delta
		if tractor_clock <= 0.0:
			tractor_remaining = TRACTOR_DURATION
			tractor_clock = TRACTOR_INTERVAL
			Signalbus.combat_sound.emit(&"enemy8_tractor", ship.global_position, ship)
		if tractor_remaining > 0.0:
			_pull_targets(delta)
			if tractor_remaining <= delta:
				interrupt_tractor()
			else:
				tractor_remaining -= delta
	if launcher_hp > 0:
		mine_clock -= delta
		if mine_clock <= 0.0:
			_launch_mine()
			mine_clock = MINE_INTERVAL

## Add a distance-scaled tractor force without changing the player's input velocity.
## Available pickups are moved without claiming or consuming their contents.
func _pull_targets(delta: float) -> void:
	var origin: Vector2 = ship.to_global(Visual.world_rect(Visual.TRACTOR).get_center())
	var player: Node2D = ship.player
	var distance: float = origin.distance_to(player.global_position)
	var pull: Vector2 = Vector2.ZERO
	tractor_targets.clear()
	if distance < TRACTOR_RANGE:
		tractor_targets.append(player.global_position)
		var strength: float = lerpf(0.35, 1.0, 1.0 - distance / TRACTOR_RANGE)
		pull = player.global_position.direction_to(origin) * TRACTOR_PULL * strength
	player.set_tractor_pull(self, pull)
	for pickup: Node in get_tree().get_nodes_in_group("energy_pickups"):
		if not pickup.available():
			continue
		var gap: float = pickup.global_position.distance_to(origin)
		if gap < TRACTOR_RANGE:
			pickup.global_position = pickup.global_position.move_toward(origin,
				minf(100.0 * delta, gap))
			tractor_targets.append(pickup.global_position)

## Release the player immediately and clear the active field; safe during death or stun.
func interrupt_tractor() -> void:
	if tractor_remaining > 0.0 and is_instance_valid(ship):
		Signalbus.combat_sound.emit(&"enemy8_tractor_stop", ship.global_position, ship)
	tractor_remaining = 0.0
	tractor_targets.clear()
	if is_instance_valid(visual):
		visual.tractor_active = false
		visual.queue_redraw()
	queue_redraw()
	if is_instance_valid(ship) and is_instance_valid(ship.player):
		ship.player.set_tractor_pull(self, Vector2.ZERO)

## Launch a single autonomous Chaos Mine along the current player-facing direction.
func _launch_mine() -> void:
	var mine: Mine = Mine.new()
	var origin: Vector2 = ship.to_global(Visual.world_rect(Visual.LAUNCHER).get_center())
	var heading: Vector2 = origin.direction_to(ship.player.global_position)
	mine.configure(origin, heading, ship.player, ship.death_identity())
	ship.get_parent().add_child(mine)
	Signalbus.combat_sound.emit(&"enemy8_deploy", origin, mine)

## Resolve a contact to the closest authored zone, including small physics sweep tolerances.
func zone_at(point: Vector2) -> int:
	var local: Vector2 = ship.to_local(point)
	var best: int = ARMOR_ZONE
	var distance: float = INF
	var zones: Array[Rect2i] = [Visual.CORE, Visual.TRACTOR, Visual.LAUNCHER]
	for index: int in zones.size():
		var region: Rect2 = Visual.world_rect(zones[index])
		var gap: float = local.distance_to(local.clamp(region.position, region.end))
		if gap < distance:
			distance = gap
			best = index + 1
	for rect: Rect2i in Visual.ARMOR:
		var region: Rect2 = Visual.world_rect(rect)
		if local.distance_to(local.clamp(region.position, region.end)) < distance:
			return ARMOR_ZONE
	return best

## Consume one registered projectile hit and damage only the contacted core or subsystem.
## Armor remains indestructible; system failure suspends the corresponding ability.
func intercept(projectile: Node2D, point: Vector2) -> void:
	if not projectile.register_hit(ship):
		return
	var zone: int = zone_at(point)
	if zone == ARMOR_ZONE:
		projectile.spawn_shield_impact(point, ship.global_position.direction_to(point), false)
	else:
		_damage_zone(zone, projectile.damage, point, projectile.weapon_mode == Modecontrol.PRIMARY3)


## Route one exact zone hit from a projectile or blade without affecting other systems.
func _damage_zone(zone: int, amount: int, point: Vector2, laser_hit: bool = false,
		dash_hit: bool = false) -> void:
	match zone:
		CORE_ZONE:
			Signalbus.combat_sound.emit(&"enemy8_crystal", point, null)
			ship._take_damage(amount, laser_hit, dash_hit)
		TRACTOR_ZONE:
			if tractor_hp > 0:
				tractor_hp = maxi(0, tractor_hp - amount)
				if tractor_hp == 0:
					tractor_repair = REPAIR_SECONDS
					interrupt_tractor()
					Signalbus.combat_sound.emit(&"enemy8_system_break", point, null)
		LAUNCHER_ZONE:
			if launcher_hp > 0:
				launcher_hp = maxi(0, launcher_hp - amount)
				if launcher_hp == 0:
					launcher_repair = REPAIR_SECONDS
					Signalbus.combat_sound.emit(&"enemy8_system_break", point, null)
	_refresh_visual()

## Update compact subsystem condition bars, purple crystal cracks and the visible beam.
func _refresh_visual() -> void:
	visual.core_fraction = float(ship.health) / ship.hpbar.max_value
	visual.system_fraction = Vector2(float(tractor_hp) / SYSTEM_HP, float(launcher_hp) / SYSTEM_HP)
	visual.tractor_active = tractor_remaining > 0.0
	visual.elapsed = elapsed
	visual.queue_redraw()
	queue_redraw()

## Draw the active tractor range and inward-moving violet pixel dashes.
func _draw() -> void:
	if tractor_remaining <= 0.0 or not is_instance_valid(ship):
		return
	var origin: Vector2 = Visual.world_rect(Visual.TRACTOR).get_center()
	draw_arc(origin, TRACTOR_RANGE, 0.0, TAU, 96, Color(0.65, 0.3, 1.0, 0.12), 2.0)
	for target: Vector2 in tractor_targets:
		var finish: Vector2 = to_local(target)
		draw_line(origin, finish, Color(0.55, 0.18, 0.95, 0.13), 18.0)
		Pixels.draw_tether(self, origin, finish, elapsed, 0.85)
	for index: int in 24:
		var direction: Vector2 = Vector2.from_angle(float(index) * TAU / 24.0)
		var radius: float = fposmod(TRACTOR_RANGE - elapsed * 160.0 + index * 19.0, TRACTOR_RANGE)
		draw_rect(Rect2(origin + direction * radius, Vector2(4, 4)), Color(0.68, 0.35, 1.0, 0.4))

## Guarantee a deleted boss cannot leave a tractor force on the player.
func _exit_tree() -> void:
	interrupt_tractor()
