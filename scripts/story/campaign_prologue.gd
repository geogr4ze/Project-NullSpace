extends Node2D

const TutorialProgress = preload("res://scripts/tutorial/tutorial_progress.gd")
const Background = preload("res://scripts/visuals/space_background.gd")
const Pixels = preload("res://scripts/visuals/enemy7_pixels.gd")
const Lens = preload("res://scripts/visuals/void_lens.gdshader")
const SHIP: Texture2D = preload("res://assets/player/primary1/primary1_skin.png")
const ENEMY: Texture2D = preload("res://assets/enemies/enemy1_skin.png")
const FAST_ENEMY: Texture2D = preload("res://assets/enemies/enemy2_skin.png")
const MINE: Texture2D = preload("res://assets/enemies/enemy6/enemy6_mine_01.png")
const SPEAR: Texture2D = preload("res://assets/enemies/enemy5/enemy5_skin_01.png")
const SPEAR_CHARGE: Texture2D = preload("res://assets/enemies/enemy5/enemy5_skin_02.png")
const SPEAR_FLASH: Texture2D = preload("res://assets/enemies/enemy5/enemy5_skin_03.png")
const HOSTILE_ROUND: Texture2D = preload("res://assets/enemies/enemy5/enemy5_projectile.png")
const ION_ROUND: Texture2D = preload("res://assets/projectiles/primary1_projectile.png")
const DESIGN_SIZE := Vector2(1920.0, 1080.0)
const AMBUSH: float = 5.8
const MINE_ARM: float = 10.6
const DETONATION: float = 14.2
const FIELD_CHANGE: float = 19.4
const WAKE: float = 27.0
const DISCOVERY: float = 32.4
const DURATION: float = 40.0
const BASE_DEPLOY_START: float = 34.25
const ION_MUZZLE: float = 31.0
const ION_SHOT_SPEED: float = 1000.0
const ION_SCALE: float = 0.12
const SHIP_SCALE: float = 0.098
const FRONTLINE_COUNT: int = 32
const SPEAR_COUNT: int = 4
const SPEAR_MUZZLE: float = 88.0
const SPEAR_SHOT_SPEED: float = 1000.0
const SPEAR_RECOIL_SPEED: float = 150.0
const HEADING_STEP: float = 1.0 / 60.0
const MAX_TURN_SPEED: float = 2.5
const STATION_SCALE: float = 0.84
const CONTACT_EVENTS: Array[Vector3] = [
	Vector3(5, 1, 10.7), Vector3(12, 3, 12.1), Vector3(21, 0, 13.3)]
const BLUE := Color("#499bff")
const PURPLE := Color("#b775ff")
const DARK_HULL := Color("#383742")
const MINE_POSITION := Vector2(1390, 540)
const STATION_POSITION := Vector2(2160, 540)
const MAIN_SCENE: String = "res://scenes/main.tscn"
const TUTORIAL_SCENE: String = "res://scenes/tutorial.tscn"
# Load both possible destinations during the initial loading screen, not at the final cut.
const MAIN_ENTRY: PackedScene = preload("res://scenes/main.tscn")
const TUTORIAL_ENTRY: PackedScene = preload("res://scenes/tutorial.tscn")

const FORMATION: Array[Vector2] = [
	Vector2.ZERO, Vector2(-155, -124), Vector2(-155, 124), Vector2(-315, 0)]
# Authored continuous cruising paths. The supermine adds a physical-style impulse rather
# than dragging the player toward an unrelated position after the explosion.
const PLAYER_PATH: Array[Vector3] = [
	Vector3(0, 410, 540), Vector3(3.4, 605, 540), Vector3(5.8, 825, 540),
	Vector3(8.0, 970, 520), Vector3(10.4, 1105, 430), Vector3(12.6, 1185, 450),
	Vector3(14.2, 1230, 505)]
const WING_PATHS: Array = [
	[Vector3(5.8, 670, 416), Vector3(8.0, 905, 300), Vector3(10.7, 1160, 225),
		Vector3(13.0, 1430, 332), Vector3(16.0, 1530, 220), Vector3(19.4, 1830, 160)],
	[Vector3(5.8, 670, 664), Vector3(8.7, 955, 755), Vector3(11.4, 1200, 850),
		Vector3(14.2, 1460, 740), Vector3(17.0, 1810, 900), Vector3(19.4, 2090, 1050)],
	[Vector3(5.8, 510, 540), Vector3(8.3, 680, 590), Vector3(11.3, 880, 750),
		Vector3(14.2, 1040, 720), Vector3(17.0, 1220, 900), Vector3(19.4, 1440, 1000)]]
const DRIFT_PATH: Array[Vector3] = [
	Vector3(19.4, 700, 580), Vector3(23.0, 770, 550), Vector3(27.0, 835, 530),
	Vector3(30.0, 882, 533), Vector3(34.0, 945, 546), Vector3(40.0, 1035, 546)]
const BATTLE_CAMERA: Array[Vector3] = [
	Vector3(0, 965, 540), Vector3(5.8, 1080, 540), Vector3(10, 1130, 540),
	Vector3(14.2, 1190, 540)]
const DRIFT_CAMERA: Array[Vector3] = [
	Vector3(19.4, 735, 560), Vector3(23.0, 770, 550), Vector3(27, 800, 540),
	Vector3(32.4, 820, 540)]

class Shot:
	var shooter: int
	var launch: float
	var arrival: float
	var origin: Vector2
	var target: Vector2
	var target_pilot: int
	var heading: float
	var impact: bool
	var lethal: bool

class IonShot:
	var shooter: int
	var target_enemy: int
	var launch: float
	var arrival: float
	var origin: Vector2
	var target: Vector2
	var heading: float
	var lethal: bool

var ion_shots: Array[IonShot] = []
var elapsed: float = 0.0
var finished: bool = false
var shots: Array[Shot] = []
var enemy_losses: Dictionary = {}
var wing_losses: Dictionary = {}
var enemy_paths: Array[Array] = []
var friendly_heads: Array[PackedFloat32Array] = []
var enemy_heads: Array[PackedFloat32Array] = []
var camera_transform: Transform2D = Transform2D.IDENTITY
var halo: GradientTexture2D
var lens_overlay: ColorRect
var lens_material: ShaderMaterial
@onready var background: Background = $SpaceBackground/Artwork

## Prepare the isolated cinematic and its cosmetic screen lens without spawning combat actors.
func _ready() -> void:
	Settingscontrol.gameplay_entry = false
	Settingscontrol.prologue_entry = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_make_halo()
	_make_lens()
	_build_enemy_paths()
	_author_shots()
	_prepare_headings()
	_author_ion_shots()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_update_frame()

## Use the same uniform design-space scale on every display; fill any wider margins with stars.
func _layout() -> void:
	var view: Vector2 = get_viewport_rect().size
	var fit: float = minf(view.x / DESIGN_SIZE.x, view.y / DESIGN_SIZE.y)
	scale = Vector2.ONE * maxf(fit, 0.001)
	position = (view - DESIGN_SIZE * fit) * 0.5
	_update_frame()

## Advance the deterministic timeline; all visual effects derive from the same elapsed time.
func _process(delta: float) -> void:
	if finished:
		return
	elapsed = minf(DURATION, elapsed + delta)
	_update_frame()
	if elapsed >= DURATION:
		_finish()

## Skip the scene with Escape or Enter without any visible HUD or buttons.
func _unhandled_input(event: InputEvent) -> void:
	if not event.is_echo() and (event.is_action_pressed("ui_cancel")
			or event.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		_finish()

## Return the already loaded destination for the global first-flight tutorial completion state.
static func next_scene(training_complete: bool) -> PackedScene:
	return MAIN_ENTRY if training_complete else TUTORIAL_ENTRY

## Cut exactly once to the preloaded real arena, with a ship-only hold before HUD activation.
## Both routes preserve normal spawn positions and never alter cinematic campaign resources.
func _finish() -> void:
	if finished:
		return
	finished = true
	Settingscontrol.gameplay_entry = true
	Settingscontrol.prologue_entry = true
	var destination: PackedScene = next_scene(TutorialProgress.completed())
	get_tree().change_scene_to_packed.call_deferred(destination)

## Construct the subtle radial glow used behind moving hulls; never draw a rectangular halo.
func _make_halo() -> void:
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
	gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.35),
		Color(1, 1, 1, 0)])
	halo = GradientTexture2D.new()
	halo.gradient = gradient
	halo.width = 128
	halo.height = 128
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(0.5, 0.0)

## Reuse the gameplay screen-space void distortion for the charged supermine.
func _make_lens() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	lens_overlay = ColorRect.new()
	lens_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lens_overlay)
	lens_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lens_material = ShaderMaterial.new()
	lens_material.shader = Lens
	lens_overlay.material = lens_material
	lens_overlay.hide()

## Sample a time-authored cubic Hermite path with continuous tangents at intermediate knots.
## Each Vector3 stores seconds, then world X and Y; endpoints clamp outside the path.
static func sample_path(keys: Array, time: float) -> Vector2:
	var first: Vector3 = keys[0]
	if time <= first.x:
		return Vector2(first.y, first.z)
	for index: int in range(keys.size() - 1):
		var left: Vector3 = keys[index]
		var right: Vector3 = keys[index + 1]
		if time > right.x:
			continue
		var before: Vector3 = keys[maxi(0, index - 1)]
		var after: Vector3 = keys[mini(keys.size() - 1, index + 2)]
		var span: float = right.x - left.x
		var t: float = (time - left.x) / span
		var p0 := Vector2(left.y, left.z)
		var p1 := Vector2(right.y, right.z)
		var m0 := Vector2(right.y - before.y, right.z - before.z) / (right.x - before.x)
		var m1 := Vector2(after.y - left.y, after.z - left.z) / (after.x - left.x)
		var t2: float = t * t
		var t3: float = t2 * t
		return p0 * (2.0 * t3 - 3.0 * t2 + 1.0) + m0 * span * (t3 - 2.0 * t2 + t) \
			+ p1 * (-2.0 * t3 + 3.0 * t2) + m1 * span * (t3 - t2)
	var last: Vector3 = keys[-1]
	return Vector2(last.y, last.z)

## Sample the actual velocity along any cinematic position track using a centered interval.
## A short interval retains trajectory momentum rather than treating the ship as a cursor.
func _track_velocity(track: Callable, time: float) -> Vector2:
	var half: float = 0.025
	var before: Vector2 = track.call(time - half)
	var after: Vector2 = track.call(time + half)
	return (after - before) / (half * 2.0)

## Integrate a smooth impulse with a short acceleration ramp and a long exponential glide.
## At t=0 both displacement and added velocity are zero. The sign belongs to the caller.
static func impulse_distance(age: float, speed: float, rise: float, decay: float) -> float:
	if age <= 0.0:
		return 0.0
	return speed * (decay * (1.0 - exp(-age / decay))
		- rise * (1.0 - exp(-age / rise)))

## Displace a hull away from the mine only after the shock front reaches its original position.
## The force ramps rapidly then dissipates instead of teleporting or stopping the hull.
func _shock_displacement(point: Vector2, time: float, strength: float) -> Vector2:
	if time <= DETONATION:
		return Vector2.ZERO
	var distance: float = point.distance_to(MINE_POSITION)
	if distance >= 950.0:
		return Vector2.ZERO
	var reach_time: float = -log(maxf(0.01, 1.0 - maxf(0.0, distance - 30.0) / 930.0)) / 4.3
	var age: float = time - DETONATION - reach_time
	return MINE_POSITION.direction_to(point) * impulse_distance(age,
		strength * (1.0 - distance / 1100.0), 0.12, 2.8)

## Return the player's continuous cruise, coasting with its existing velocity after the blast.
## The wingmen break the formation over a smooth overlap rather than switching velocities.
func friendly_position(index: int, time: float) -> Vector2:
	if index == 0:
		if time <= DETONATION:
			return sample_path(PLAYER_PATH, time)
		var impact_point: Vector2 = sample_path(PLAYER_PATH, DETONATION)
		var incoming: Vector2 = (impact_point - sample_path(PLAYER_PATH, DETONATION - 0.03)) / 0.03
		var age: float = time - DETONATION
		var cruise: Vector2 = incoming * 1.8 * (1.0 - exp(-age / 1.8))
		return impact_point + cruise + _shock_displacement(impact_point, time, 780.0)
	var formation_point: Vector2 = sample_path(PLAYER_PATH, time) + FORMATION[index]
	if time <= AMBUSH:
		return formation_point
	var route: Array = WING_PATHS[index - 1]
	var point: Vector2 = formation_point.lerp(sample_path(route, time),
		smoothstep(AMBUSH, AMBUSH + 1.5, time))
	return point + _shock_displacement(sample_path(route, DETONATION), time, 280.0)

## Return the staggered time at which a contact fighter enters from beyond the visible field.
func enemy_entry(index: int) -> float:
	return AMBUSH + float(index % 8) * 0.17 + float(index % 3) * 0.1

## Author wide encircling routes for 32 non-firing ships arriving from three directions.
## Three attackers ram the squad at explicit contact points; other ships sweep past in lanes.
func _build_enemy_paths() -> void:
	enemy_paths.clear()
	enemy_losses.clear()
	for index: int in FRONTLINE_COUNT:
		var arrival: float = enemy_entry(index)
		var lane: float = float(index / 3.0)
		var start: Vector2
		match index % 3:
			0:
				start = Vector2(2350.0 + float(index % 4) * 85.0, 110.0 + lane * 73.0)
			1:
				start = Vector2(780.0 + lane * 135.0, -250.0 - float(index % 4) * 65.0)
			_:
				start = Vector2(850.0 + lane * 130.0, 1330.0 + float(index % 4) * 65.0)
		var intercept_time: float = 10.8 + float(index % 7) * 0.42
		var pilot: int = (index + 1) % 4
		var ring: Vector2 = Vector2.from_angle(index * 2.399963) * (155.0 + index % 4 * 42.0)
		for contact: Vector3 in CONTACT_EVENTS:
			if int(contact.x) == index:
				pilot = int(contact.y)
				intercept_time = contact.z
				ring = Vector2(25.0, -20.0 if index % 2 == 0 else 20.0)
				enemy_losses[index] = intercept_time
		var intercept: Vector2 = friendly_position(pilot, intercept_time) + ring
		var approach: Vector2 = start.direction_to(intercept)
		var side: Vector2 = approach.orthogonal() * (85.0 + float(index % 5) * 28.0)
		if index % 2 == 0:
			side = -side
		var midway: Vector2 = start.lerp(intercept, 0.52) + side
		var pass_point: Vector2 = intercept + approach * 470.0 + side
		var exit: Vector2 = pass_point + approach * 360.0 - side * 0.5
		enemy_paths.append([
			Vector3(arrival, start.x, start.y),
			Vector3(lerpf(arrival, intercept_time, 0.48), midway.x, midway.y),
			Vector3(intercept_time, intercept.x, intercept.y),
			Vector3(intercept_time + 3.0, pass_point.x, pass_point.y),
			Vector3(intercept_time + 6.4, exit.x, exit.y)])
	# Nearby attackers caught in the mine's shock front yield additional genuine wrecks.
	for index: int in FRONTLINE_COUNT:
		if enemy_losses.has(index):
			continue
		var point: Vector2 = sample_path(enemy_paths[index], DETONATION)
		var distance: float = point.distance_to(MINE_POSITION)
		if distance < 470.0 and index % 3 == 0:
			var reach: float = -log(maxf(0.01, 1.0 - maxf(0.0, distance - 30.0) / 930.0)) / 4.3
			enemy_losses[index] = DETONATION + reach

## Return a fighter's continuous route and the added local shockwave drift after detonation.
func enemy_position(index: int, time: float) -> Vector2:
	var route: Array = enemy_paths[index]
	var point: Vector2 = sample_path(route, time)
	if time <= DETONATION:
		return point
	return point + _shock_displacement(sample_path(route, DETONATION), time, 245.0)

## Sample the four large SPEARs drifting into a distant staggered firing line.
## The unmodified base track never makes them join the close-range collision swarm.
func _spear_base_position(index: int, time: float) -> Vector2:
	var y: float = 155.0 + index * 250.0
	var x: float = 1980.0 + float(index % 2) * 88.0
	var start: float = AMBUSH - 0.9 + index * 0.12
	var track: Array[Vector3] = [
		Vector3(start, 2350.0 + index * 32.0, y),
		Vector3(7.8 + index * 0.12, x + 20.0, y + 12.0),
		Vector3(11.3, x, y), Vector3(14.2, x - 25.0, y - 15.0),
		Vector3(19.4, x + 20.0, y - 25.0)]
	return sample_path(track, time)

## Return a SPEAR's drifting position plus independent backward kicks after its real shots.
## Recoil begins at zero displacement, leaves the barrel aligned, and recovers smoothly.
func spear_position(index: int, time: float) -> Vector2:
	var point: Vector2 = _spear_base_position(index, time)
	for shot: Shot in shots:
		if shot.shooter != index or time <= shot.launch:
			continue
		var age: float = time - shot.launch
		var distance: float = SPEAR_RECOIL_SPEED * age * exp(-age / 0.29)
		point -= Vector2.from_angle(shot.heading) * distance
	return point + _shock_displacement(_spear_base_position(index, DETONATION),
		time, 170.0)

## Author a railgun event by iteratively predicting the moving victim's position at arrival.
## The muzzle offset, artwork orientation and projectile speed match the gameplay SPEAR.
func _add_spear_shot(index: int, pilot: int, launch: float, miss: Vector2,
		impact: bool, lethal: bool) -> void:
	var shot: Shot = Shot.new()
	shot.shooter = index
	shot.target_pilot = pilot
	shot.launch = launch
	var center: Vector2 = spear_position(index, launch)
	var arrival: float = launch + 0.8
	for attempt: int in 8:
		shot.target = friendly_position(pilot, arrival) + miss
		shot.heading = center.angle_to_point(shot.target)
		shot.origin = center + Vector2.from_angle(shot.heading) * SPEAR_MUZZLE
		arrival = launch + shot.origin.distance_to(shot.target) / SPEAR_SHOT_SPEED
	shot.arrival = arrival
	shot.impact = impact
	shot.lethal = lethal
	shots.append(shot)
	if lethal:
		wing_losses[pilot] = arrival

## Schedule two staggered hostile volleys, exclusively from the four SPEARs.
## Misses skim the squad, while selected hits destroy two wingmen before the supermine.
func _author_shots() -> void:
	shots.clear()
	wing_losses.clear()
	var pilots: Array[int] = [1, 3, 2, 0]
	for volley: int in 2:
		for index: int in SPEAR_COUNT:
			var launch: float = (8.6 if volley == 0 else 11.6) + index * 0.23
			var lethal: bool = volley == 1 and (index == 0 or index == 2)
			var impact: bool = lethal or (volley == 0 and index == 1)
			var miss: Vector2 = Vector2.ZERO if impact else Vector2(
				-36.0 if index % 2 == 0 else 32.0, 75.0 if index % 2 == 0 else -82.0)
			_add_spear_shot(index, pilots[index], launch, miss, impact, lethal)

## Turn smoothly toward each planned firing heading; hold it through the shot and recoil.
## The orientation is continuous before and after discharge and never snaps to a moving target.
func spear_heading(index: int, time: float) -> float:
	var heading: float = PI
	var previous: float = AMBUSH - 1.0
	for shot: Shot in shots:
		if shot.shooter != index:
			continue
		var start: float = maxf(previous + 0.35, shot.launch - 1.3)
		if time < shot.launch:
			return lerp_angle(heading, shot.heading, smoothstep(start, shot.launch, time))
		heading = shot.heading
		previous = shot.launch
	return heading

## Build deterministic rotation samples that lag the velocity and cap the yaw rate.
## The path remains inertial while the hull catches up, producing readable drifting turns.
func _heading_track(track: Callable, start: float, fallback: float) -> PackedFloat32Array:
	var values: PackedFloat32Array = PackedFloat32Array()
	var heading: float = fallback
	var initial_velocity: Vector2 = _track_velocity(track, start + 0.05)
	if initial_velocity.length() > 1.0:
		heading = initial_velocity.angle()
	for sample: int in range(roundi(FIELD_CHANGE / HEADING_STEP) + 2):
		var time: float = float(sample) * HEADING_STEP
		if time >= start:
			var velocity: Vector2 = _track_velocity(track, time - 0.10)
			if velocity.length() > 3.0:
				var error: float = angle_difference(heading, velocity.angle())
				var step: float = error * (1.0 - exp(-5.0 * HEADING_STEP))
				heading += clampf(step, -MAX_TURN_SPEED * HEADING_STEP,
					MAX_TURN_SPEED * HEADING_STEP)
		values.append(heading)
	return values

## Cache heading samples independent of frame rate, including the squad and all non-firing ships.
func _prepare_headings() -> void:
	friendly_heads.clear()
	enemy_heads.clear()
	for index: int in FORMATION.size():
		var track: Callable = func(time: float) -> Vector2: return friendly_position(index, time)
		friendly_heads.append(_heading_track(track, 0.0, 0.0))
	for index: int in FRONTLINE_COUNT:
		var track: Callable = func(time: float) -> Vector2: return enemy_position(index, time)
		enemy_heads.append(_heading_track(track, enemy_entry(index), PI))

## Predict a moving contact fighter's intercept for a blue pilot; leave flight paths unchanged.
## Both positions are in world space, and the shot leaves the Ion Blaster's gameplay muzzle.
func _predict_ion_shot(pilot: int, target: int, launch: float, lethal: bool) -> IonShot:
	var shot: IonShot = IonShot.new()
	shot.shooter = pilot
	shot.target_enemy = target
	shot.launch = launch
	shot.lethal = lethal
	var center: Vector2 = friendly_position(pilot, launch)
	var arrival: float = launch + 0.4
	for attempt: int in 10:
		shot.target = enemy_position(target, arrival)
		shot.heading = center.angle_to_point(shot.target)
		shot.origin = center + Vector2.from_angle(shot.heading) * ION_MUZZLE
		arrival = launch + shot.origin.distance_to(shot.target) / ION_SHOT_SPEED
	shot.arrival = arrival
	return shot

## Select a visible, living attacker ahead of the pilot; reserved rams and mine victims survive.
## Prefer short turns and nearby targets so the squad can aim while keeping its existing inertia.
func _select_ion_shot(pilot: int, launch: float, lethal: bool) -> IonShot:
	var best: IonShot = null
	var best_cost: float = INF
	var center: Vector2 = friendly_position(pilot, launch)
	var heading: float = _sample_heading(friendly_heads[pilot], launch)
	var view: Rect2 = Rect2(Vector2.ZERO, DESIGN_SIZE).grow(-60.0)
	for index: int in FRONTLINE_COUNT:
		if enemy_losses.has(index) or launch < enemy_entry(index):
			continue
		var shot: IonShot = _predict_ion_shot(pilot, index, launch, lethal)
		var distance: float = center.distance_to(shot.target)
		var turn: float = absf(angle_difference(heading, shot.heading))
		if distance < 145.0 or distance > 850.0 or turn > 0.85:
			continue
		if shot.arrival >= DETONATION or not view.has_point(_camera_at(shot.arrival)
				* shot.target):
			continue
		var cost: float = distance / 850.0 + turn * 2.0
		if cost < best_cost:
			best = shot
			best_cost = cost
	return best

## Author two staggered blue volleys before the mine; confirmed hits cause cinematic wrecks only.
## Reserve each lethal target at its exact impact time, preserving contact and SPEAR events.
func _author_ion_shots() -> void:
	ion_shots.clear()
	for volley: int in 2:
		for pilot: int in FORMATION.size():
			var launch: float = (8.0 if volley == 0 else 10.2) + pilot * 0.18
			var lethal: bool = volley == 1 or pilot < 2
			var shot: IonShot = _select_ion_shot(pilot, launch, lethal)
			if shot == null:
				continue
			ion_shots.append(shot)
			if lethal:
				enemy_losses[shot.target_enemy] = shot.arrival

## Sample the cached unwrapped heading at an arbitrary time with no discontinuous angle wrap.
func _sample_heading(values: PackedFloat32Array, time: float) -> float:
	var sample: float = clampf(time / HEADING_STEP, 0.0, values.size() - 1.0)
	var previous: int = floori(sample)
	return lerpf(values[previous], values[mini(previous + 1, values.size() - 1)],
		sample - previous)

## Blend the normal inertial heading toward a scheduled shot, then ease back to the flight path.
## The muzzle points exactly at the predicted target at launch, without changing ship velocity.
func friendly_heading(index: int, time: float) -> float:
	if index == 0 and time > DETONATION:
		var base: float = _sample_heading(friendly_heads[index], DETONATION)
		return base - impulse_distance(time - DETONATION, 2.8, 0.10, 2.8)
	var heading: float = _sample_heading(friendly_heads[index], time)
	for shot: IonShot in ion_shots:
		if shot.shooter != index:
			continue
		var age: float = time - shot.launch
		if age < -0.95 or age > 0.95:
			continue
		var weight: float = 1.0 - smoothstep(0.0, 0.95, absf(age))
		heading = lerp_angle(heading, shot.heading, weight)
	return heading

## Return the contact fighter's smoothly turning heading, based on its actual velocity.
func enemy_heading(index: int, time: float) -> float:
	return _sample_heading(enemy_heads[index], time)

## Convert a world flight heading to native artwork orientation.
## Player, regular enemy, SPEAR and projectile art all point up before the scene's rotation.
static func art_rotation(heading: float) -> float:
	return heading + PI * 0.5

## Determine whether the remote field has been reached; the switch occurs under full blackout.
static func uses_alternate_field(time: float) -> bool:
	return time < FIELD_CHANGE

## Identify the independent station shot; no player actor is rendered in this scene.
static func is_base_scene(time: float) -> bool:
	return time >= DISCOVERY

## Return the opacity of the blackout after the supermine; the final cut has no dissolve.
static func blackout(time: float) -> float:
	if time < FIELD_CHANGE:
		return smoothstep(16.8, 18.8, time)
	return 1.0 - smoothstep(19.6, 21.3, time)

## Return camera framing for each shot; cut to an independent station view at discovery.
func _camera_at(time: float) -> Transform2D:
	var center: Vector2
	var zoom: float
	var shake: Vector2 = Vector2.ZERO
	if time < FIELD_CHANGE:
		center = sample_path(BATTLE_CAMERA, time)
		zoom = lerpf(0.92, 0.80, smoothstep(AMBUSH - 0.7, 8.5, time))
		var age: float = time - DETONATION
		if age > 0.0:
			center = center.lerp(friendly_position(0, time) + Vector2(150, 0),
				smoothstep(0.0, 1.5, age))
		if age >= 0.0 and age < 1.35:
			var strength: float = 17.0 * pow(1.0 - age / 1.35, 2.0)
			shake = Vector2(sin(age * 71.0), cos(age * 53.0)) * strength
			shake *= Settingscontrol.factor("shake_intensity")
	elif is_base_scene(time):
		center = STATION_POSITION + Vector2(-325, 0)
		zoom = 0.86
	else:
		center = sample_path(DRIFT_CAMERA, time)
		zoom = 0.94
	return Transform2D(0.0, Vector2.ONE * zoom, 0.0,
		DESIGN_SIZE * 0.5 - center * zoom + shake)

## Update the camera, background and existing void lens from one time sample.
func _update_frame() -> void:
	if not is_instance_valid(background) or not is_instance_valid(lens_overlay):
		return
	camera_transform = _camera_at(elapsed)
	var alternate: bool = uses_alternate_field(elapsed)
	var scroll: Vector2
	if alternate:
		scroll = Vector2(-elapsed * 31.0, sin(elapsed * 0.16) * 55.0)
	elif is_base_scene(elapsed):
		scroll = Vector2(-355, 110)
	else:
		var progress: float = smoothstep(FIELD_CHANGE, DISCOVERY, elapsed)
		scroll = Vector2(-640.0, 165.0) * (1.0 - progress)
	background.set_view(alternate, scroll, Vector2(-elapsed * 21.0, 13.0) if alternate
		else Vector2.ZERO)
	_update_lens()
	queue_redraw()

## Apply distortion to the battlefield only while the supermine winds up and releases.
func _update_lens() -> void:
	var charging: bool = elapsed >= MINE_ARM and elapsed < DETONATION
	var released: bool = elapsed >= DETONATION and elapsed < DETONATION + 1.65
	lens_overlay.visible = charging or released
	if not lens_overlay.visible:
		return
	var charge: float = smoothstep(MINE_ARM, DETONATION, elapsed)
	var radius: float = lerpf(45.0, 190.0, charge) if charging else lerpf(
		190.0, 760.0, smoothstep(DETONATION, DETONATION + 0.5, elapsed))
	if released:
		radius *= 1.0 - smoothstep(DETONATION + 0.75, DETONATION + 1.65, elapsed)
	var center: Vector2 = to_global(camera_transform * MINE_POSITION)
	var screen_radius: float = radius * camera_transform.get_scale().x * scale.x
	var data: PackedVector4Array = PackedVector4Array()
	data.resize(8)
	data[0] = Vector4(center.x, center.y, maxf(1.0, screen_radius),
		1.0 if charging else elapsed - DETONATION)
	lens_material.set_shader_parameter("viewport_size", get_viewport_rect().size)
	lens_material.set_shader_parameter("lens_count", 1)
	lens_material.set_shader_parameter("lenses", data)

## Draw the entire timeline from continuous transforms, then cover the viewport during blackout.
func _draw() -> void:
	draw_set_transform_matrix(camera_transform)
	if uses_alternate_field(elapsed):
		_draw_battle(elapsed)
	elif is_base_scene(elapsed):
		_draw_base_discovery(elapsed)
	else:
		_draw_lost_ship(elapsed)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var dark: float = blackout(elapsed)
	if dark > 0.0:
		draw_rect(Rect2(-position / scale, get_viewport_rect().size / scale),
			Color(0.0, 0.0, 0.0, dark))

## Draw the four pilots and the 32 non-firing attackers; the SPEARs stay in the backline.
## All hulls use the same native scale and the same up-facing texture convention as gameplay.
func _draw_battle(time: float) -> void:
	if time < MINE_ARM:
		_draw_radio(MINE_POSITION, time, PURPLE, 1.0 - smoothstep(AMBUSH, MINE_ARM, time), 170)
	_draw_spears(time)
	for index: int in FRONTLINE_COUNT:
		if time < enemy_entry(index):
			continue
		var texture: Texture2D = FAST_ENEMY if index % 3 == 1 else ENEMY
		var track: Callable = func(t: float) -> Vector2: return enemy_position(index, t)
		var heading_track: Callable = func(t: float) -> float: return enemy_heading(index, t)
		if enemy_losses.has(index) and time >= float(enemy_losses[index]):
			var loss: float = enemy_losses[index]
			_draw_wreck(texture, track.call(loss), heading_track.call(loss),
				_track_velocity(track, loss), time - loss, PURPLE)
			continue
		var power: float = clampf(_track_velocity(track, time).length() / 170.0, 0.0, 0.9)
		_draw_engine_trail(track, heading_track, time, PURPLE, power, 28.0)
		_draw_ship(texture, track.call(time), art_rotation(heading_track.call(time)),
			SHIP_SCALE, PURPLE, 1.0)
	for index: int in FORMATION.size():
		var track: Callable = func(t: float) -> Vector2: return friendly_position(index, t)
		var heading_track: Callable = func(t: float) -> float: return friendly_heading(index, t)
		if wing_losses.has(index) and time >= float(wing_losses[index]):
			var loss: float = wing_losses[index]
			_draw_wreck(SHIP, track.call(loss), heading_track.call(loss),
				_track_velocity(track, loss), time - loss, BLUE)
			continue
		var point: Vector2 = track.call(time)
		var heading: float = heading_track.call(time)
		var power: float = 1.0
		if index == 0 and time > DETONATION:
			var age: float = time - DETONATION
			power = 1.0 - smoothstep(0.08, 1.1, age)
			_draw_damage_sparks(point, heading, age, 1.0 - smoothstep(0.2, 2.1, age))
		_draw_engine_trail(track, heading_track, time, BLUE, power, 21.0)
		_draw_ship(SHIP, point, art_rotation(heading), SHIP_SCALE, BLUE, power)
	for contact: Vector3 in CONTACT_EVENTS:
		var age: float = time - contact.z
		if age >= 0.0 and age < 0.65:
			_draw_burst(friendly_position(int(contact.y), contact.z), age, BLUE, 0.65, 44.0)
	_draw_shots(time)
	_draw_ion_shots(time)
	if time >= MINE_ARM:
		_draw_supermine(time)

## Return the nearest pending SPEAR charge, normalized over the final second before firing.
func _spear_charge(index: int, time: float) -> float:
	for shot: Shot in shots:
		if shot.shooter == index and time < shot.launch and time >= shot.launch - 1.0:
			return smoothstep(shot.launch - 1.0, shot.launch, time)
	return 0.0

## Render all four actual railgun hulls, their glowing barrels, and the rear-line thrust.
## The frame texture changes only around the shot; no other ship has a weapon effect.
func _draw_spears(time: float) -> void:
	if time < AMBUSH - 0.9:
		return
	for index: int in SPEAR_COUNT:
		var track: Callable = func(t: float) -> Vector2: return spear_position(index, t)
		var heading_track: Callable = func(t: float) -> float: return spear_heading(index, t)
		var point: Vector2 = track.call(time)
		var heading: float = heading_track.call(time)
		var power: float = clampf(_track_velocity(track, time).length() / 105.0, 0.0, 0.85)
		var charge: float = _spear_charge(index, time)
		var texture: Texture2D = SPEAR_CHARGE if charge > 0.3 else SPEAR
		for shot: Shot in shots:
			if shot.shooter == index and time >= shot.launch and time < shot.launch + 0.13:
				texture = SPEAR_FLASH
		_draw_engine_trail(track, heading_track, time, PURPLE, power, 82.0)
		_draw_ship(texture, point, art_rotation(heading), SHIP_SCALE, PURPLE, 1.0)
		if charge > 0.0:
			var muzzle: Vector2 = point + Vector2.from_angle(heading) * SPEAR_MUZZLE
			var radius: float = lerpf(5.0, 13.0, charge)
			_pose(muzzle)
			draw_texture_rect(halo, Rect2(-Vector2.ONE * radius, Vector2.ONE * radius * 2.0),
				false, Color(PURPLE.lightened(0.4), charge * 0.8))
			draw_set_transform_matrix(camera_transform)

## Draw an authored hull at its native aspect and a physically shaped, soft radial halo.
## Power controls hull illumination and the halo independently of silhouette visibility.
func _draw_ship(texture: Texture2D, point: Vector2, angle: float, art_scale: float,
		color: Color, power: float) -> void:
	var dimensions: Vector2 = texture.get_size() * art_scale
	_pose(point, angle)
	var halo_size: Vector2 = dimensions * 0.65
	draw_texture_rect(halo, Rect2(-halo_size * 0.5, halo_size), false,
		Color(color, power * 0.24 * Settingscontrol.factor("glow_intensity")))
	var light: Color = DARK_HULL.lerp(Color.WHITE, power)
	draw_texture_rect(texture, Rect2(-dimensions * 0.5, dimensions), false, light)
	draw_set_transform_matrix(camera_transform)

## Compose a local object pose with the single camera transform, preserving camera continuity.
func _pose(point: Vector2, angle: float = 0.0) -> void:
	draw_set_transform_matrix(camera_transform * Transform2D(angle, point))

## Emit exhaust at historical nozzle poses and let each pixel retain some ship momentum.
## Unlike a sprite-attached streak, these particles do not swing instantly with the current hull.
func _draw_engine_trail(track: Callable, heading_track: Callable, time: float,
		color: Color, power: float, nozzle: float) -> void:
	if power <= 0.01:
		return
	var lifetime: float = 0.42
	for index: int in Settingscontrol.particle_count(9):
		var age: float = fposmod(time + float(index) * 0.061, lifetime)
		var emission: float = time - age
		var progress: float = age / lifetime
		var point: Vector2 = track.call(emission)
		var heading: float = heading_track.call(emission)
		var forward: Vector2 = Vector2.from_angle(heading)
		var side: Vector2 = forward.orthogonal()
		var velocity: Vector2 = _track_velocity(track, emission)
		var spread: float = sin(index * 7.91) * lerpf(2.0, 6.0, progress)
		var location: Vector2 = point - forward * nozzle + side * spread \
			+ (velocity * 0.8 - forward * 115.0) * age
		var size: float = lerpf(3.0, 1.5, progress)
		var tint: Color = color.lightened(0.55) if progress < 0.18 else color
		_pose(location, heading)
		draw_rect(Rect2(-Vector2(size * 1.7, size) * 0.5, Vector2(size * 1.7, size)),
			Color(tint, power * (1.0 - progress) * 0.7))
	draw_set_transform_matrix(camera_transform)

## Draw the actual gameplay railgun shot at its real travel speed and native sprite rotation.
## Only the four SPEARs fire on the hostile side. Projectiles never turn in flight.
func _draw_shots(time: float) -> void:
	for shot: Shot in shots:
		if time < shot.launch or time > shot.arrival + 0.55:
			continue
		var direction: Vector2 = Vector2.from_angle(shot.heading)
		if time < shot.arrival:
			var distance: float = (time - shot.launch) * SPEAR_SHOT_SPEED
			var point: Vector2 = shot.origin + direction * distance
			var dimensions: Vector2 = HOSTILE_ROUND.get_size() * SHIP_SCALE
			var trail: float = minf(56.0, distance)
			draw_line(point - direction * trail, point, Color(PURPLE, 0.42), 3.0)
			_pose(point, art_rotation(shot.heading))
			draw_texture_rect(HOSTILE_ROUND, Rect2(-dimensions * 0.5, dimensions), false)
			draw_set_transform_matrix(camera_transform)
			_draw_spear_flash(shot, time - shot.launch)
		elif shot.impact:
			_draw_burst(shot.target, time - shot.arrival, PURPLE, 0.55, 54.0)

## Draw blue Ion Blaster rounds at their live speed and size, with brief pixel muzzle flashes.
## Their trajectories are fixed at discharge and impacts appear at the moving target.
func _draw_ion_shots(time: float) -> void:
	for shot: IonShot in ion_shots:
		if time < shot.launch or time > shot.arrival + 0.45:
			continue
		var age: float = time - shot.launch
		var direction: Vector2 = Vector2.from_angle(shot.heading)
		if time < shot.arrival:
			var distance: float = age * ION_SHOT_SPEED
			var point: Vector2 = shot.origin + direction * distance
			var dimensions: Vector2 = ION_ROUND.get_size() * ION_SCALE
			draw_line(point - direction * minf(28.0, distance), point, Color(BLUE, 0.35), 2.0)
			_pose(point, art_rotation(shot.heading))
			draw_texture_rect(ION_ROUND, Rect2(-dimensions * 0.5, dimensions), false)
			draw_set_transform_matrix(camera_transform)
			if age < 0.10:
				var fade: float = 1.0 - age / 0.10
				_pose(shot.origin, shot.heading)
				draw_rect(Rect2(0, -3, 15.0 * fade, 6), Color(BLUE.lightened(0.6), fade))
				draw_set_transform_matrix(camera_transform)
		else:
			_draw_burst(shot.target, time - shot.arrival, BLUE, 0.45, 34.0)

## Produce the brief stepped violet muzzle flash used by the live railgun's visual language.
## Local +X follows the projectile so the flare begins at the actual barrel.
func _draw_spear_flash(shot: Shot, age: float) -> void:
	if age < 0.0 or age >= 0.15:
		return
	var fade: float = 1.0 - age / 0.15
	var length: float = lerpf(9.0, 36.0, fade)
	_pose(shot.origin, shot.heading)
	draw_rect(Rect2(0.0, -5.0, length, 10.0), Color(PURPLE, fade * 0.85))
	draw_rect(Rect2(0.0, -2.0, length * 0.82, 4.0),
		Color(PURPLE.lightened(0.75), fade))
	draw_rect(Rect2(0.0, -3.0, 10.0, 6.0), Color(Color.WHITE, fade))
	draw_set_transform_matrix(camera_transform)

## Draw a short pixel flash and independent fragments, matching the live combat palette.
func _draw_burst(point: Vector2, age: float, tint: Color, duration: float,
		reach: float) -> void:
	if age < 0.0 or age >= duration:
		return
	var fraction: float = age / duration
	var alpha: float = 1.0 - fraction
	for index: int in Settingscontrol.particle_count(22):
		var direction: Vector2 = Vector2.from_angle(index * 2.399963)
		var distance: float = reach * fraction * (0.4 + float(index % 6) * 0.12)
		var pixel: Vector2 = point + direction * distance
		var size: float = maxf(2.0, (1.0 - fraction) * (3.0 + index % 4))
		draw_rect(Rect2(pixel.snapped(Vector2(3, 3)) - Vector2.ONE * size * 0.5,
			Vector2.ONE * size), Color(tint.lightened(0.6 if index % 3 == 0 else 0.0), alpha))
	if fraction < 0.2:
		var flash_size: float = reach * 0.35 * (1.0 - fraction / 0.2)
		_pose(point)
		draw_texture_rect(halo, Rect2(-Vector2.ONE * flash_size, Vector2.ONE * flash_size * 2.0),
			false, Color(tint.lightened(0.8), alpha))
		draw_set_transform_matrix(camera_transform)

## Start every hull fragment at its exact last rotated position, then carry its prior momentum.
## Unlike unrelated popping debris, the original artwork breaks apart at gameplay size.
func _draw_wreck(texture: Texture2D, point: Vector2, heading: float, velocity: Vector2,
		age: float, color: Color) -> void:
	if age < 0.0 or age > 2.2:
		return
	_draw_burst(point, age, color, 0.85, 85.0)
	var native: Vector2 = texture.get_size()
	var section: Vector2 = native / 3.0
	var rotation: float = art_rotation(heading)
	for index: int in 9:
		var column: int = index % 3
		var row: int = floori(float(index) / 3.0)
		var region: Rect2 = Rect2(Vector2(column, row) * section, section)
		var offset: Vector2 = ((region.get_center() - native * 0.5) * SHIP_SCALE).rotated(
			rotation)
		var direction: Vector2 = offset.normalized()
		var movement: Vector2 = velocity * age + direction * impulse_distance(
			age, 75.0 + index * 8.0, 0.06, 1.8)
		_pose(point + offset + movement, rotation + age * (index % 4 - 1.5))
		var size: Vector2 = region.size * SHIP_SCALE
		draw_texture_rect_region(texture, Rect2(-size * 0.5, size), region,
			Color(1, 1, 1, 1.0 - smoothstep(0.7, 2.2, age)))
	draw_set_transform_matrix(camera_transform)

## Draw intermittent electrical sparks on the damaged player's hull without firing its weapons.
func _draw_damage_sparks(point: Vector2, heading: float, age: float, power: float) -> void:
	if power <= 0.0:
		return
	var step: float = fposmod(age, 0.38)
	if step < 0.18:
		var origin: Vector2 = point + Vector2.from_angle(heading + PI) * 27.0
		_draw_burst(origin, step, BLUE.lightened(0.35), 0.18, 28.0 * power)

## Emit a stepped, fully diegetic radio pulse with no labels or on-screen interface.
func _draw_radio(point: Vector2, time: float, color: Color, power: float, reach: float) -> void:
	if power <= 0.0:
		return
	for wave: int in 3:
		var progress: float = fposmod(time * 0.48 + float(wave) / 3.0, 1.0)
		var radius: float = maxf(5.0, progress * reach)
		_draw_pixel_ring(point, radius, time * 0.1, Color(color, power * (1.0 - progress)),
			3.0, 0.0)

## Render irregular pixel fragments along an expanding or rotating danger rim.
func _draw_pixel_ring(point: Vector2, radius: float, spin: float, tint: Color,
		pixel_size: float, fracture: float) -> void:
	var count: int = clampi(ceili(TAU * radius / (pixel_size * 1.35)), 16, 280)
	for index: int in count:
		var angle: float = float(index) / count * TAU + spin
		if fracture > 0.0 and sin(angle * 7.0 + spin * 3.0) < -0.7 + fracture:
			continue
		var offset: Vector2 = Vector2.from_angle(angle) * radius
		var pixel: Vector2 = (point + offset).snapped(Vector2.ONE * pixel_size)
		draw_rect(Rect2(pixel - Vector2.ONE * pixel_size * 0.5,
			Vector2.ONE * pixel_size), tint)

## Charge the actual mine artwork, then create a collapsing dark core and a massive pixel shockwave.
## The existing void lens warps the stars and nearby ships in a separate cosmetic pass.
func _draw_supermine(time: float) -> void:
	var charge: float = smoothstep(MINE_ARM, DETONATION, time)
	if time < DETONATION:
		_draw_ship(MINE, MINE_POSITION, time * 0.35, lerpf(0.20, 0.29, charge), PURPLE, 1.0)
		var radius: float = lerpf(115.0, 48.0, charge)
		_draw_pixel_ring(MINE_POSITION, radius, time * 0.6, Color(PURPLE, 0.7), 5.0, 0.4)
		for index: int in Settingscontrol.particle_count(50):
			var phase: float = fposmod(time * (0.9 + index % 4 * 0.15) + index * 0.19, 1.0)
			var offset: Vector2 = Vector2.from_angle(index * 2.399963 + phase) \
				* lerpf(185.0, 16.0, phase)
			Pixels.draw_pixel(self, MINE_POSITION + offset,
				Color(PURPLE.lightened(0.5), charge * (1.0 - phase)))
		return
	var age: float = time - DETONATION
	if age > 2.3:
		return
	var shock: float = 1.0 - exp(-age * 4.3)
	var radius: float = lerpf(30.0, 960.0, shock)
	var opacity: float = 1.0 - smoothstep(0.35, 2.3, age)
	var core: float = maxf(5.0, floorf(105.0 * opacity / 5.0) * 5.0)
	Pixels.draw_disk(self, MINE_POSITION, core, 5.0,
		Color("#120922", opacity), Color(PURPLE, opacity * 0.85))
	_draw_pixel_ring(MINE_POSITION, radius, age * 0.3,
		Color(PURPLE.lightened(0.62), opacity), 8.0, 0.4)
	_draw_pixel_ring(MINE_POSITION, radius * 0.84, -age * 0.5,
		Color(PURPLE, opacity * 0.65), 6.0, 0.65)
	_draw_burst(MINE_POSITION, age, PURPLE, 1.5, 450.0)
	if age < 0.2:
		var flash: float = (1.0 - age / 0.2) * 0.52
		draw_set_transform_matrix(Transform2D.IDENTITY)
		draw_rect(Rect2(-position / scale, get_viewport_rect().size / scale),
			Color(PURPLE.lightened(0.6), flash))
		draw_set_transform_matrix(camera_transform)

## Reveal the same unpowered hull drifting in the original starfield, then sequentially restore
## hull lighting, an intermittent engine, and unanswered transmissions before discovery.
func _draw_lost_ship(time: float) -> void:
	var point: Vector2 = sample_path(DRIFT_PATH, time)
	var wake: float = smoothstep(WAKE, WAKE + 2.2, time)
	var heading: float = _lost_heading(time)
	var ignition: float = wake * smoothstep(WAKE + 0.9, WAKE + 2.5, time)
	if time > WAKE and time < WAKE + 1.7:
		ignition *= 0.45 + 0.55 * absf(sin((time - WAKE) * 14.0))
	var track: Callable = func(t: float) -> Vector2: return sample_path(DRIFT_PATH, t)
	_draw_engine_trail(track, _lost_heading, time, BLUE, ignition, 21.0)
	_draw_ship(SHIP, point, art_rotation(heading), SHIP_SCALE, BLUE, wake)
	if time > WAKE and time < WAKE + 1.8:
		_draw_damage_sparks(point, heading, time - WAKE, (1.0 - wake) * 0.75)
	var signal_power: float = smoothstep(29.0, 29.6, time) * (1.0 - smoothstep(31.4, 32.3, time))
	_draw_radio(point, time - 29.0, BLUE, signal_power, 285.0)

## Continue a slow powerless rotation and ease back to the travel heading during ignition.
func _lost_heading(time: float) -> float:
	var drift: float = -0.7 + sin((time - FIELD_CHANGE) * 0.26) * 0.42
	return lerp_angle(drift, 0.0, smoothstep(WAKE, WAKE + 2.2, time))

## Stage a separate base-only view: an incoming signal activates the reactor and hangars.
## No player position or artwork is used here; reinforcements depart before the cut to gameplay.
func _draw_base_discovery(time: float) -> void:
	var signal_progress: float = smoothstep(DISCOVERY, DISCOVERY + 0.85, time)
	if time < DISCOVERY + 0.85:
		var source: Vector2 = STATION_POSITION + Vector2(-1250, 0)
		_draw_pixel_ring(source, lerpf(200.0, 990.0, signal_progress), 0.0,
			Color(BLUE, 0.6), 3.0, 0.0)
	var activation: float = smoothstep(DISCOVERY + 0.7, DISCOVERY + 1.7, time)
	_draw_station(STATION_POSITION, time, activation)
	_draw_incoming(time)

## Build a large angular armored station from an original dark-violet pixel-art silhouette.
## The hangar mouths, layered plates, braces, lights and antennae make its scale readable.
func _draw_station(point: Vector2, time: float, activation: float) -> void:
	draw_set_transform_matrix(camera_transform * Transform2D(
		0.0, Vector2.ONE * STATION_SCALE, 0.0, point))
	var hull := Color("#30233f")
	var rim := Color("#53426a")
	var shadow := Color("#171224")
	var plate := Color("#443253")
	var silhouette := PackedVector2Array([
		Vector2(-336, -248), Vector2(-248, -248), Vector2(-248, -336), Vector2(-112, -336),
		Vector2(-112, -416), Vector2(120, -416), Vector2(120, -336), Vector2(264, -336),
		Vector2(264, -240), Vector2(344, -160), Vector2(344, 160), Vector2(264, 240),
		Vector2(264, 336), Vector2(120, 336), Vector2(120, 416), Vector2(-112, 416),
		Vector2(-112, 336), Vector2(-248, 336), Vector2(-248, 248), Vector2(-336, 248)])
	draw_colored_polygon(silhouette, rim)
	draw_colored_polygon(Transform2D(0.0, Vector2(0.965, 0.97), 0.0,
		Vector2.ZERO) * silhouette, hull)
	draw_rect(Rect2(-92, -382, 180, 764), shadow)
	draw_rect(Rect2(-76, -366, 148, 732), plate)
	# Recessed service trenches and staggered metallic armor plates.
	for side: int in [-1, 1]:
		for row: int in 7:
			var y: float = -300 + row * 88
			var x: float = 110.0 if side > 0 else -244.0
			draw_rect(Rect2(x, y, 116, 72), shadow)
			draw_rect(Rect2(x + 8, y + 8, 100, 56), plate)
			draw_rect(Rect2(x + 8, y + 8, 100, 8), rim)
			draw_rect(Rect2(x + 84, y + 24, 16, 32), hull)
			for light: int in 3:
				draw_rect(Rect2(x + 16 + light * 14, y + 52, 6, 6),
					Color(PURPLE, activation * (0.22 + 0.38 * absf(sin(time * 1.1 + row + light)))))
		draw_rect(Rect2(-184, side * 340 - 14, 328, 28), shadow)
		draw_rect(Rect2(-158, side * 340 - 6, 276, 12), rim)
		draw_rect(Rect2(100, side * 410 - 4, 120, 8), rim)
		draw_rect(Rect2(212, side * 410 - 10, 16, 20), shadow.lerp(PURPLE, activation))
	# Three dark launching bays face left; the ships emerge from their open mouths.
	for bay: int in 3:
		var y: float = -190.0 + bay * 190.0
		draw_rect(Rect2(-350, y - 50, 182, 100), rim)
		draw_rect(Rect2(-338, y - 40, 160, 80), Color("#100b1b"))
		draw_rect(Rect2(-328, y - 32, 12, 64), plate)
		draw_rect(Rect2(-308, y - 34, 108, 8), shadow.lerp(PURPLE.darkened(0.45), activation))
		draw_rect(Rect2(-308, y + 26, 108, 8), shadow.lerp(PURPLE.darkened(0.45), activation))
		for light: int in 5:
			var pulse: float = 0.35 + 0.55 * absf(sin(time * 3.2 - light * 0.9))
			draw_rect(Rect2(-322 + light * 21, y + 44, 8, 5), Color(PURPLE, pulse * activation))
	# Central reactor slit and highly visible docking structures on the right flank.
	draw_rect(Rect2(-38, -268, 76, 536), shadow)
	for index: int in 9:
		var y: float = -245.0 + 60.0 * index
		draw_rect(Rect2(-30, y, 60, 34), shadow.lerp(Color("#633c88"), activation))
		draw_rect(Rect2(-22, y + 6, 44, 12), shadow.lerp(PURPLE.darkened(0.12), activation))
	draw_rect(Rect2(264, -92, 130, 184), shadow)
	draw_rect(Rect2(278, -80, 104, 160), plate)
	draw_rect(Rect2(294, -60, 74, 120), rim)
	for index: int in 5:
		draw_rect(Rect2(304, -52 + index * 24, 54, 10), Color("#1b1329"))
	draw_set_transform_matrix(camera_transform)

## Lead each station reinforcement along a straight hangar departure, then a banking turn.
## The final leg extends through the shot so the fighters do not stop in a static wall.
func _incoming_position(index: int, time: float) -> Vector2:
	var launch: float = BASE_DEPLOY_START + index * 0.17
	var bay: float = -190.0 + float(index % 3) * 190.0
	var start: Vector2 = STATION_POSITION + Vector2(-340.0, bay) * STATION_SCALE
	var exit: Vector2 = start + Vector2(-135, 0)
	var destination := Vector2(1250.0 + (index % 4) * 30.0, 170.0 + (index % 9) * 90.0)
	var follow: Vector2 = destination + Vector2(-320.0, 32.0 * (index % 3 - 1))
	var path: Array[Vector3] = [
		Vector3(launch, start.x, start.y), Vector3(launch + 0.75, exit.x, exit.y),
		Vector3(launch + 3.6, destination.x, destination.y),
		Vector3(launch + 5.7, follow.x, follow.y),
		Vector3(launch + 8.0, follow.x - 270.0, follow.y)]
	return sample_path(path, time)

## Face the actual reinforcement trajectory with a slight momentum lag through each bank.
func _incoming_heading(index: int, time: float) -> float:
	var track: Callable = func(t: float) -> Vector2: return _incoming_position(index, t)
	var velocity: Vector2 = _track_velocity(track, time - 0.10)
	return velocity.angle() if velocity.length() > 1.0 else PI

## Deploy increasing numbers of non-firing hostile craft from the station's scaled hangar mouths.
func _draw_incoming(time: float) -> void:
	for index: int in 24:
		var launch: float = BASE_DEPLOY_START + index * 0.17
		if time < launch:
			continue
		var track: Callable = func(t: float) -> Vector2: return _incoming_position(index, t)
		var heading_track: Callable = func(t: float) -> float: return _incoming_heading(index, t)
		var power: float = smoothstep(launch, launch + 0.8, time)
		_draw_engine_trail(track, heading_track, time, PURPLE, power, 26.0)
		_draw_ship(FAST_ENEMY if index % 4 == 1 else ENEMY, track.call(time),
			art_rotation(heading_track.call(time)), SHIP_SCALE, PURPLE, 1.0)
