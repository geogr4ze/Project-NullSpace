extends Node2D

const EnergyPickup = preload("res://scripts/energy.gd")
const PlayerControls = preload("res://scripts/combat/player_controls.gd")
const Visual = preload("res://scripts/visuals/enemy7_visual.gd")
const Pixels = preload("res://scripts/visuals/enemy7_pixels.gd")
const CAPACITY: int = 3
const PICKUP_RANGE: float = 1000.0
const PICKUP_ALIGNMENT_RADIANS: float = PI / 60.0
const PULL_SPEED: float = 75.0
const CHARGE_SECONDS: float = 3.5
const HARVEST_COOLDOWN: float = 3.0
const TURN_RESPONSE: float = 8.0
const LASER_SECONDS: float = 5.0
const LASER_LENGTH: float = 2200.0
const LASER_WIDTH: float = 24.0
const LASER_TICK: float = 0.25
const RECOIL: float = 120.0
const FIRING_SHAKE_PIXELS: float = 1.5
const FIRING_SHAKE_HZ: float = 13.0
# The forward hull tip ends at 54 px. One shared centered muzzle drives art and collision.
const LASER_MUZZLE: Vector2 = Vector2(57.0, 0.0)
const DEFENSE_MIN_RANGE: float = 350.0
const DEFENSE_MAX_RANGE: float = 500.0
const DEFENSE_PLAYFIELD_MARGIN: float = 64.0

enum State { SEEK, PULL, ABSORB, CHARGE, FIRE, ENHANCE, ALIGN }
var state: State = State.SEEK
var stored: int = 0
var elapsed: float = 0.0
var damage_elapsed: float = 0.0
var beam_touching: bool = false
var scan_elapsed: float = 0.0
var harvest_cooldown: float = 0.0
var pickup: EnergyPickup
var pickup_origin: Vector2
var enhanced_ally: Node2D
var ship: Area2D
var visual: Node2D
var beam_shape: RectangleShape2D = RectangleShape2D.new()

## Attach the specialized AI and pixel artwork to an initialized enemy hull.
func _ready() -> void:
	ship = get_parent() as Area2D
	visual = Visual.new()
	add_child(visual)
	beam_shape.size = Vector2(LASER_LENGTH, LASER_WIDTH)
	z_index = 1

## Return true only below a quarter of maximum hull HP.
func enhancing() -> bool:
	return float(ship.health) < ship.hpbar.max_value * 0.25

## Advance the state machine with nonnegative physics time. Owns the Harvester's movement,
## aim, collection and special attacks, but uses the shared external-motion handling.
func tick(delta: float) -> void:
	advance_harvest_cooldown(delta)
	elapsed += delta
	if _steer_into_playfield(delta):
		ship._apply_external_motion(delta)
		_refresh_art()
		return
	var firing_delta: float = -1.0
	match state:
		State.SEEK:
			_seek(delta)
		State.ALIGN:
			_align_pickup(delta)
		State.PULL:
			_pull(delta)
		State.ABSORB:
			_stop(delta)
			if elapsed >= 0.2:
				_enter(State.SEEK)
		State.CHARGE:
			_stop(delta)
			if enhancing():
				_enter(State.SEEK)
			else:
				_face(ship.player.global_position, delta, charge_turn_response(elapsed))
				if elapsed >= CHARGE_SECONDS:
					stored = 0
					ship.repulsion_velocity -= Vector2.RIGHT.rotated(ship.rotation) * RECOIL
					_enter(State.FIRE)
					Sfxcontrol.play_cue("enemy7")
					damage_elapsed = LASER_TICK
					firing_delta = 0.0
		State.FIRE:
			_stop(delta)
			if not cancel_laser_if_critical():
				firing_delta = maxf(0.0, minf(delta, LASER_SECONDS - elapsed + delta))
		State.ENHANCE:
			_stop(delta)
			if elapsed >= 0.6:
				enhanced_ally = null
				_enter(State.SEEK)
	ship._apply_external_motion(delta)
	if firing_delta >= 0.0 and state == State.FIRE:
		# Axial-only vibration leaves the locked direction and beam width unchanged.
		visual.position.x = FIRING_SHAKE_PIXELS * sin(elapsed * TAU * FIRING_SHAKE_HZ)
		var contact_delta: float = firing_delta
		if elapsed >= LASER_SECONDS:
			# The beam is active on [0, LASER_SECONDS), not on the expiry boundary.
			contact_delta = maxf(0.0, contact_delta - 0.00001)
		_update_beam_contact(contact_delta)
		if elapsed >= LASER_SECONDS:
			_enter(State.SEEK)
	_refresh_art()


## Update hull-relative artwork and keep the HP indicator upright after movement.
func _refresh_art() -> void:
	ship.get_node("Node2D").global_rotation = 0.0
	visual.update_art(stored, state, elapsed, ship.skin.self_modulate)
	queue_redraw()


## Steer a seeking, aligning or charging ship into the visible, inset playfield.
## Return true when repositioning takes priority over starting an attack or capture.
## An unclaimed alignment or charge is abandoned without spending cells; an already
## committed pull or firing beam is allowed to finish if displaced after entry.
func _steer_into_playfield(delta: float) -> bool:
	if state not in [State.SEEK, State.ALIGN, State.CHARGE]:
		return false
	var arena: Rect2 = defensive_arena()
	var current: Vector2 = ship.global_position
	var inward: Vector2 = current.clamp(arena.position, arena.end)
	if current.is_equal_approx(inward):
		return false
	if state != State.SEEK:
		pickup = null
		scan_elapsed = 0.0
		_enter(State.SEEK)
	# Walk in at the normal speed and glide response; never snap to the screen edge.
	var desired: Vector2 = current.direction_to(inward) * ship.speed
	ship.motion_velocity = PlayerControls.glide_velocity(
		ship.motion_velocity, desired, ship.player.acceleration, delta
	)
	_face(inward, delta)
	return true


## Advance the collection lockout in active physics time, including time spent stunned.
func advance_harvest_cooldown(delta: float) -> void:
	harvest_cooldown = maxf(0.0, harvest_cooldown - delta)

## Cancel the current pull immediately when its bubble breaks, without consuming a cell.
## The former owner cannot reserve any pickup until the three-second recovery expires.
func on_capture_broken(released_pickup: Node2D) -> void:
	if state != State.PULL or pickup != released_pickup:
		return
	pickup = null
	harvest_cooldown = HARVEST_COOLDOWN
	scan_elapsed = 0.0
	_enter(State.SEEK)
	visual.update_art(stored, state, 0.0, ship.skin.self_modulate)
	queue_redraw()

## Interrupt a committed beam below 25% hull immediately, discarding its remaining damage time.
## The three cells already spent are not refunded. Returns true only when firing was cancelled.
func cancel_laser_if_critical() -> bool:
	if state != State.FIRE or not enhancing():
		return false
	damage_elapsed = 0.0
	_enter(State.SEEK)
	visual.update_art(stored, state, 0.0, ship.skin.self_modulate)
	queue_redraw()
	return true

## Change state and reset its local clock; leaving FIRE clears contact and firing shake.
## No resource changes are implicit.
func _enter(next: State) -> void:
	if state == State.FIRE and next != State.FIRE:
		_release_beam_contact()
		damage_elapsed = 0.0
		visual.position = Vector2.ZERO
	state = next
	elapsed = 0.0

## Search for energy while in range, or reposition the defensive Harvester into its
## preferred distance band. Existing align/pull states still coast to rest.
## Three stored cells take priority and enhance the best eligible ally immediately.
func _seek(delta: float) -> void:
	var defensive: bool = enhancing()
	var defensive_velocity: Vector2 = _defensive_velocity() if defensive else Vector2.ZERO
	if stored == CAPACITY:
		if not defensive:
			_enter(State.CHARGE)
			_stop(delta)
			return
		var ally: Node2D = _strongest_ally()
		if is_instance_valid(ally):
			ship.rotation = ship.global_position.angle_to_point(ally.global_position)
			if ally.apply_harvester_enhancement():
				enhanced_ally = ally
				stored = 0
				_enter(State.ENHANCE)
				_stop(delta)
				return
	elif harvest_cooldown <= 0.0 and defensive_velocity.is_zero_approx():
		scan_elapsed -= delta
		if scan_elapsed <= 0.0:
			scan_elapsed = 0.15
			var nearest: EnergyPickup = _nearest_pickup()
			if is_instance_valid(nearest):
				pickup = nearest
				_enter(State.ALIGN)
				_align_pickup(delta)
				return
	var offset: Vector2 = ship.player.global_position - ship.global_position
	var desired: Vector2 = offset.normalized() * ship.speed
	if defensive:
		desired = defensive_velocity
	ship.motion_velocity = PlayerControls.glide_velocity(
		ship.motion_velocity, desired, ship.player.acceleration, delta
	)
	_face(ship.player.global_position, delta)

## Return the visible playfield in world coordinates, inset enough to fit the ship.
## Used for both entry and Stage 2 bounds.
## On small viewports reduce the margin so the safe rectangle remains nonempty.
func defensive_arena() -> Rect2:
	var inverse: Transform2D = ship.get_canvas_transform().affine_inverse()
	var view: Rect2 = get_viewport_rect()
	var world: Rect2 = Rect2(inverse * view.position, Vector2.ZERO)
	for corner: Vector2 in [Vector2(view.end.x, view.position.y),
		Vector2(view.position.x, view.end.y), view.end]:
		world = world.expand(inverse * corner)
	var margin: float = minf(DEFENSE_PLAYFIELD_MARGIN, minf(world.size.x, world.size.y) * 0.45)
	return world.grow(-margin)


## Return the Stage 2 desired velocity, seeking only when outside the preferred band.
## Outside the safe playfield, first steer back inside rather than retreating farther.
## Retains the authored speed; actual movement still uses the player's glide response.
func _defensive_velocity() -> Vector2:
	var arena: Rect2 = defensive_arena()
	var current: Vector2 = ship.global_position
	var safe_position: Vector2 = current.clamp(arena.position, arena.end)
	if not current.is_equal_approx(safe_position):
		return current.direction_to(safe_position) * ship.speed
	var player_position: Vector2 = ship.player.global_position
	var distance: float = current.distance_to(player_position)
	if distance > DEFENSE_MAX_RANGE:
		return current.direction_to(player_position) * ship.speed
	if distance < DEFENSE_MIN_RANGE:
		var goal: Vector2 = _retreat_goal(arena, current, player_position)
		return current.direction_to(goal) * ship.speed
	return Vector2.ZERO


## Select a reachable retreat point near the midpoint of the preferred range.
## If retreating straight away would run into an edge, choose the closest viable
## lateral route; on a small arena with no viable point, maximize reachable distance.
func _retreat_goal(arena: Rect2, current: Vector2, player_position: Vector2) -> Vector2:
	var away: Vector2 = player_position.direction_to(current)
	if away.is_zero_approx():
		away = Vector2.RIGHT.rotated(ship.global_rotation)
	var preferred: float = (DEFENSE_MIN_RANGE + DEFENSE_MAX_RANGE) * 0.5
	var radial: Vector2 = (player_position + away * preferred).clamp(arena.position, arena.end)
	if radial.distance_to(player_position) >= DEFENSE_MIN_RANGE:
		return radial
	var best: Vector2 = current
	var best_distance: float = current.distance_to(player_position)
	var best_travel: float = INF
	for index: int in 16:
		var direction: Vector2 = away.rotated(TAU * float(index) / 16.0)
		var candidate: Vector2 = (player_position + direction * preferred).clamp(
			arena.position, arena.end
		)
		var distance: float = candidate.distance_to(player_position)
		var travel: float = current.distance_squared_to(candidate)
		if distance >= DEFENSE_MIN_RANGE:
			if best_distance < DEFENSE_MIN_RANGE or travel < best_travel:
				best = candidate
				best_distance = distance
				best_travel = travel
		elif best_distance < DEFENSE_MIN_RANGE and distance > best_distance:
			best = candidate
			best_distance = distance
	# On a view too small for the band, avoid pointlessly trying to force a retreat.
	return best


## Constrain Stage 2 motion (including stun and external impulses) to the safe arena.
## If damage triggered Stage 2 while already outside, permit inward travel without
## teleporting, but never allow a step farther out. Discard blocked outward momentum.
func constrain_defensive_motion(previous: Vector2) -> void:
	if not enhancing():
		return
	var arena: Rect2 = defensive_arena()
	var low: Vector2 = arena.position.min(previous)
	var high: Vector2 = arena.end.max(previous)
	var current: Vector2 = ship.global_position
	var bounded: Vector2 = current.clamp(low, high)
	if not is_equal_approx(bounded.x, current.x):
		ship.motion_velocity.x = 0.0
		ship.repulsion_velocity.x = 0.0
	if not is_equal_approx(bounded.y, current.y):
		ship.motion_velocity.y = 0.0
		ship.repulsion_velocity.y = 0.0
	ship.global_position = bounded


## Return the nearest unclaimed, live energy pickup within 1000 world pixels, if any.
func _nearest_pickup() -> EnergyPickup:
	var best: EnergyPickup
	var distance: float = PICKUP_RANGE * PICKUP_RANGE
	for node: Node in get_tree().get_nodes_in_group("energy_pickups"):
		var candidate: EnergyPickup = node as EnergyPickup
		if candidate == null or not candidate.available():
			continue
		var squared: float = ship.global_position.distance_squared_to(candidate.global_position)
		if squared <= distance:
			distance = squared
			best = candidate
	return best

## Turn toward an unreserved candidate while coasting. Until alignment, it remains
## collectible by the player and other Harvesters and can expire naturally.
## Recheck range and availability every tick; claim only after facing within three degrees.
func _align_pickup(delta: float) -> void:
	_stop(delta)
	if (not is_instance_valid(pickup) or not pickup.available()
		or ship.global_position.distance_squared_to(pickup.global_position)
			> PICKUP_RANGE * PICKUP_RANGE):
		pickup = null
		scan_elapsed = 0.0
		_enter(State.SEEK)
		return
	var target: Vector2 = pickup.global_position
	_face(target, delta)
	var heading: float = ship.global_position.angle_to_point(target)
	if absf(angle_difference(ship.rotation, heading)) > PICKUP_ALIGNMENT_RADIANS:
		return
	# Snap the remaining tiny angle before the pickup shield or tether is created.
	ship.rotation = heading
	if pickup.claim_harvest(ship):
		pickup_origin = target
		_enter(State.PULL)
	else:
		pickup = null
		scan_elapsed = 0.0
		_enter(State.SEEK)


## Coast toward a stop and aim at the pickup's original position while pulling it.
## Shield destruction or another invalidation cancels the pull without granting a cell.
func _pull(delta: float) -> void:
	_stop(delta)
	_face(pickup_origin, delta)
	if not is_instance_valid(pickup) or pickup.harvester != ship or pickup.dead:
		pickup = null
		_enter(State.SEEK)
		return
	var mouth: Vector2 = ship.to_global(Vector2(45.0, 0.0))
	pickup.global_position = pickup.global_position.move_toward(mouth, PULL_SPEED * delta)
	if pickup.global_position.distance_to(mouth) <= 4.0:
		if pickup.absorb_harvest(ship):
			stored = mini(CAPACITY, stored + 1)
		pickup = null
		_enter(State.ABSORB)

## Return the living, unenhanced non-Harvester ally with greatest threat-weighted missing HP.
## Priority = threat times missing hull fraction. Ties (including all healthy) favor higher
## threat, then greater maximum HP. Dead and already enhanced allies are ineligible.
func _strongest_ally() -> Node2D:
	var best: Node2D
	var best_priority: float = -1.0
	var best_threat: float = -1.0
	var best_max_hp: float = -1.0
	for node: Node in get_tree().get_nodes_in_group("enemy_ai"):
		if node == ship or not node.alive or node.is_queued_for_deletion():
			continue
		if node.type == Wavecontrol.ENEMY7 or node.enhancement_active:
			continue
		var threat: float = float(Wavecontrol.enemies[node.type]["threat"])
		var max_hp: float = node.hpbar.max_value
		var missing_fraction: float = clampf(1.0 - float(node.health) / max_hp, 0.0, 1.0)
		var priority: float = threat * missing_fraction
		var stronger: bool = threat > best_threat or (
			is_equal_approx(threat, best_threat) and max_hp > best_max_hp
		)
		var tied: bool = is_equal_approx(priority, best_priority)
		if (priority > best_priority and not tied) or (tied and stronger):
			best = node
			best_priority = priority
			best_threat = threat
			best_max_hp = max_hp
	return best

## Coast toward zero thrust using the player's configured glide response.
## Retain external knockback and gravity; delta is nonnegative physics time.
func _stop(delta: float) -> void:
	ship.motion_velocity = PlayerControls.glide_velocity(
		ship.motion_velocity, Vector2.ZERO, ship.player.acceleration, delta
	)

## Return the charge turn response, smoothly decreasing from normal response to zero.
## Charge time is in elapsed seconds; values outside the charge interval are clamped.
static func charge_turn_response(charge_time: float) -> float:
	return TURN_RESPONSE * (1.0 - smoothstep(0.0, CHARGE_SECONDS, charge_time))

## Smoothly rotate the collector toward a world point using a nonnegative response.
## The default is ordinary tracking; never called during laser firing.
func _face(target: Vector2, delta: float, response: float = TURN_RESPONSE) -> void:
	if not target.is_equal_approx(ship.global_position):
		ship.rotation = lerp_angle(
			ship.rotation, ship.global_position.angle_to_point(target), 1.0 - exp(-response * delta)
		)

## Return the centered local beam origin, following the sprite's axial-only firing vibration.
func laser_origin() -> Vector2:
	return LASER_MUZZLE + visual.position


## Return whether the current visible laser rectangle intersects the actual living player hull.
## Art and physics share the same local muzzle, direction, length and width.
func _beam_overlaps_player() -> bool:
	if not is_instance_valid(ship.player) or ship.player.death:
		return false
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = beam_shape
	query.transform = Transform2D(ship.global_rotation,
		to_global(laser_origin() + Vector2(LASER_LENGTH * 0.5, 0.0)))
	query.collision_mask = 1
	query.collide_with_bodies = true
	query.collide_with_areas = false
	for contact: Dictionary in get_world_2d().direct_space_state.intersect_shape(query, 8):
		if contact["collider"] == ship.player:
			return true
	return false


## Check contact every physics tick, not just every damage tick. Apply a nonstacking mobility
## penalty immediately and deal one ready hit on entry followed by 0.25-second damage pulses.
## Time out of contact charges at most one hit; rapid re-entry cannot bypass the damage cadence.
func _update_beam_contact(delta: float) -> void:
	if not is_instance_valid(ship.player):
		return
	var touching: bool = _beam_overlaps_player()
	var entered: bool = touching and not beam_touching
	beam_touching = touching
	ship.player.set_harvester_laser_contact(self, touching)
	damage_elapsed += delta
	if not touching:
		damage_elapsed = minf(damage_elapsed, LASER_TICK)
		return
	if entered and damage_elapsed + 0.000001 >= LASER_TICK:
		# The first overlap is known only at this sample, not throughout the previous interval.
		damage_elapsed = 0.0
		ship.player.damage_taken(ship.player.HARVESTER_LASER, ship.global_position,
			Vector2.RIGHT.rotated(ship.global_rotation), ship.death_identity())
		return
	while damage_elapsed + 0.000001 >= LASER_TICK and not ship.player.death:
		damage_elapsed = maxf(0.0, damage_elapsed - LASER_TICK)
		ship.player.damage_taken(ship.player.HARVESTER_LASER, ship.global_position,
			Vector2.RIGHT.rotated(ship.global_rotation), ship.death_identity())


## Release only this Harvester's contact when firing stops, it is interrupted or it is freed.
func _release_beam_contact() -> void:
	beam_touching = false
	if is_instance_valid(ship) and is_instance_valid(ship.player):
		ship.player.set_harvester_laser_contact(self, false)


## Cancel incomplete collection or attacks on stun, death or scene removal.
## Keep already collected cells; a committed laser has already spent them.
func interrupt() -> void:
	if is_instance_valid(pickup) and pickup.harvester == ship:
		pickup.release_harvest()
	pickup = null
	enhanced_ally = null
	_enter(State.SEEK)
	if is_instance_valid(visual):
		visual.update_art(stored, state, 0.0, Color.WHITE)
	queue_redraw()

## Free the claimed pickup and release beam contact even on direct sandbox removal.
func _exit_tree() -> void:
	_release_beam_contact()
	if is_instance_valid(pickup) and pickup.harvester == ship:
		pickup.release_harvest()

## Draw the active collection/transfer tether, warning or laser matching LASER_WIDTH.
func _draw() -> void:
	if state == State.PULL and is_instance_valid(pickup):
		Pixels.draw_tether(self, Vector2(45.0, 0.0),
			to_local(pickup.global_position), elapsed)
	elif state == State.ENHANCE and is_instance_valid(enhanced_ally):
		var end: Vector2 = to_local(enhanced_ally.global_position)
		var alpha: float = clampf(1.0 - elapsed / 0.6, 0.0, 1.0)
		Pixels.draw_tether(self, Vector2(45.0, 0.0), end, elapsed, alpha, false)
	elif state == State.CHARGE:
		var start: Vector2 = laser_origin()
		draw_dashed_line(start, start + Vector2(LASER_LENGTH, 0.0),
			Color(0.75, 0.48, 1.0, 0.55), 2.0, 18.0)
		Pixels.draw_charge(self, start, elapsed / CHARGE_SECONDS, elapsed)
	elif state == State.FIRE:
		Pixels.draw_beam(self, laser_origin(), LASER_LENGTH, LASER_WIDTH, elapsed)
