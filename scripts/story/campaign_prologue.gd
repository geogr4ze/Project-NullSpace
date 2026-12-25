extends Node2D

const TutorialProgress = preload("res://scripts/tutorial/tutorial_progress.gd")
const Background = preload("res://scripts/visuals/space_background.gd")
const Pixels = preload("res://scripts/visuals/enemy7_pixels.gd")
const Lens = preload("res://scripts/visuals/void_lens.gdshader")
const SHIP: Texture2D = preload("res://assets/player/primary1/primary1_skin.png")
const ENEMY: Texture2D = preload("res://assets/enemies/enemy1_skin.png")
const FAST_ENEMY: Texture2D = preload("res://assets/enemies/enemy2_skin.png")
const MINE: Texture2D = preload("res://assets/enemies/enemy6/enemy6_mine_01.png")
const ION_ROUND: Texture2D = preload("res://assets/projectiles/primary1_projectile.png")
const HOSTILE_ROUND: Texture2D = preload("res://assets/enemies/enemy5/enemy5_projectile.png")
const DESIGN_SIZE := Vector2(1920.0, 1080.0)
const AMBUSH: float = 5.8
const MINE_ARM: float = 10.6
const DETONATION: float = 14.2
const FIELD_CHANGE: float = 19.4
const WAKE: float = 27.0
const DISCOVERY: float = 32.4
const DURATION: float = 40.0
const BLUE := Color("#499bff")
const PURPLE := Color("#b775ff")
const DARK_HULL := Color("#383742")
const MINE_POSITION := Vector2(1390, 540)
const STATION_POSITION := Vector2(2160, 540)
const MAIN_SCENE: String = "res://scenes/main.tscn"
const TUTORIAL_SCENE: String = "res://scenes/tutorial.tscn"

const FORMATION: Array[Vector2] = [
	Vector2.ZERO, Vector2(-155, -124), Vector2(-155, 124), Vector2(-315, 0)]
# Explicit timed paths give ships and the camera continuous velocity through the battle.
const PLAYER_PATH: Array[Vector3] = [
	Vector3(0, 410, 540), Vector3(5.8, 825, 540), Vector3(8.5, 1000, 574),
	Vector3(11.0, 1180, 480), Vector3(13.5, 1190, 532), Vector3(14.2, 1182, 542),
	Vector3(14.6, 945, 609), Vector3(15.6, 485, 768), Vector3(17.5, -155, 925),
	Vector3(19.4, -410, 1000)]
const WING_PATHS: Array = [
	[Vector3(5.8, 670, 416), Vector3(8.0, 975, 285), Vector3(10.5, 1280, 270),
		Vector3(13.0, 1430, 332), Vector3(16.0, 1530, 220), Vector3(19.4, 1830, 160)],
	[Vector3(5.8, 670, 664), Vector3(8.7, 980, 780), Vector3(11.4, 1250, 815),
		Vector3(14.2, 1460, 740), Vector3(17.0, 1810, 900), Vector3(19.4, 2090, 1050)],
	[Vector3(5.8, 510, 540), Vector3(8.3, 670, 570), Vector3(11.3, 880, 744),
		Vector3(14.2, 1020, 720), Vector3(17.0, 1220, 900), Vector3(19.4, 1440, 1000)]]
const DRIFT_PATH: Array[Vector3] = [
	Vector3(19.4, 700, 580), Vector3(23.0, 770, 550), Vector3(27.0, 835, 530),
	Vector3(30.0, 882, 533), Vector3(34.0, 945, 546), Vector3(40.0, 1035, 546)]
const BATTLE_CAMERA: Array[Vector3] = [
	Vector3(0, 950, 540), Vector3(5.8, 1080, 540), Vector3(10, 1130, 540),
	Vector3(14.2, 1190, 540), Vector3(15.1, 725, 669),
	Vector3(17, -10, 890), Vector3(19.4, -410, 1000)]
const DRIFT_CAMERA: Array[Vector3] = [
	Vector3(19.4, 735, 560), Vector3(23.0, 806, 550), Vector3(27, 895, 540),
	Vector3(32.4, 1050, 540), Vector3(36, 1510, 540), Vector3(40, 1510, 540)]

class Shot:
	var shooter: int
	var launch: float
	var arrival: float
	var origin: Vector2
	var target: Vector2
	var friendly: bool
	var impact: bool

var elapsed: float = 0.0
var finished: bool = false
var shots: Array[Shot] = []
var enemy_losses: Dictionary = {1: 9.85, 7: 11.35, 4: 12.95}
var wing_losses: Dictionary = {2: 12.55, 3: 15.55}
var camera_transform: Transform2D = Transform2D.IDENTITY
var halo: GradientTexture2D
var lens_overlay: ColorRect
var lens_material: ShaderMaterial
@onready var background: Background = $SpaceBackground/Artwork

## Prepare the isolated cinematic and its cosmetic screen lens without spawning combat actors.
func _ready() -> void:
	Settingscontrol.gameplay_entry = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_make_halo()
	_make_lens()
	_author_shots()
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

## Route the selected slot to training only if the global first-flight tutorial is incomplete.
static func next_scene(training_complete: bool) -> String:
	return MAIN_SCENE if training_complete else TUTORIAL_SCENE

## Transition exactly once; the cinematic itself cannot modify campaign resources or statistics.
func _finish() -> void:
	if finished:
		return
	finished = true
	Settingscontrol.gameplay_entry = true
	get_tree().change_scene_to_file.call_deferred(next_scene(TutorialProgress.completed()))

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

## Return the player's continuous battle track, or the corresponding formation member's track.
func friendly_position(index: int, time: float) -> Vector2:
	if index == 0 or time < AMBUSH:
		return sample_path(PLAYER_PATH, time) + FORMATION[index]
	return sample_path(WING_PATHS[index - 1], time)

## Compute a hostile approach from the right, above or below, then pass through the dogfight.
## Stagger arrivals and lanes so the ambush never appears as a rectangular wall of sprites.
func enemy_position(index: int, time: float) -> Vector2:
	var arrival: float = AMBUSH + float(index % 4) * 0.38
	var phase: float = clampf((time - arrival) / 10.0, 0.0, 1.4)
	var lane: float = 180.0 + (index % 6) * 140.0
	var start := Vector2(2150 + floori(float(index) / 6.0) * 250, lane)
	if index % 4 == 1:
		start = Vector2(1370 + (index % 3) * 180.0, -180)
	elif index % 4 == 3:
		start = Vector2(1570 + (index % 3) * 190.0, 1260)
	var destination := Vector2(875.0 + (index % 3) * 160.0, lane)
	var path: Vector2 = start.lerp(destination, 1.0 - pow(maxf(0.0, 1.0 - phase), 1.35))
	path.y += sin(phase * PI) * (85.0 if index % 2 == 0 else -85.0)
	return path

## Return the friendly muzzle heading, with an eased turn from formation into firing position.
func _friendly_heading(index: int, time: float) -> float:
	var point: Vector2 = friendly_position(index, time)
	var target: Vector2 = enemy_position([4, 1, 7, 9][index], time + 0.55)
	var aim: float = point.angle_to_point(target)
	var engagement: float = smoothstep(AMBUSH, AMBUSH + 1.5, time)
	return lerp_angle(0.0, aim, engagement)

## Schedule a single cosmetic projectile from a real muzzle position to a predicted target.
## A shot is an immutable visual event, never a damage or resource mutation.
func _add_shot(shooter: int, launch: float, arrival: float, origin: Vector2, target: Vector2,
		friendly: bool, impact: bool) -> void:
	var shot: Shot = Shot.new()
	shot.shooter = shooter
	shot.launch = launch
	shot.arrival = arrival
	shot.origin = origin + origin.direction_to(target) * (36.0 if friendly else 30.0)
	shot.target = target
	shot.friendly = friendly
	shot.impact = impact
	shots.append(shot)

## Author bursts and their matching hits, including the three visible hostile losses.
func _author_shots() -> void:
	for index: int in 4:
		var target_id: int = [4, 1, 7, 9][index]
		for volley: int in 5:
			var launch: float = 7.2 + index * 0.22 + volley * 1.08
			if wing_losses.has(index) and launch >= float(wing_losses[index]):
				continue
			var arrival: float = launch + 0.54
			if enemy_losses.has(target_id) and arrival >= float(enemy_losses[target_id]):
				continue
			var miss: Vector2 = Vector2(0, 24 if volley % 2 == 0 else -38)
			_add_shot(index, launch, arrival, friendly_position(index, launch),
				enemy_position(target_id, arrival) + miss, true, volley % 2 == 0)
	for id: int in enemy_losses:
		var arrival: float = enemy_losses[id]
		var pilot: int = [4, 1, 7, 9].find(id)
		_add_shot(pilot, arrival - 0.58, arrival, friendly_position(pilot, arrival - 0.58),
			enemy_position(id, arrival), true, true)
	for index: int in 12:
		for volley: int in 3:
			var launch: float = 7.9 + index * 0.17 + volley * 2.1
			if enemy_losses.has(index) and launch >= float(enemy_losses[index]):
				continue
			var pilot: int = (index + volley) % 4
			var arrival: float = launch + 0.7
			if wing_losses.has(pilot) and arrival >= float(wing_losses[pilot]):
				continue
			var offset := Vector2(0.0, -55.0 if volley % 2 == 0 else 28.0)
			_add_shot(index, launch, arrival, enemy_position(index, launch),
				friendly_position(pilot, arrival) + offset, false, volley % 2 == 1)
	for pilot: int in wing_losses:
		var arrival: float = wing_losses[pilot]
		_add_shot(8 + pilot, arrival - 0.65, arrival, enemy_position(8 + pilot, arrival - 0.65),
			friendly_position(pilot, arrival), false, true)

## Ease a hull toward its next authored shot, so its muzzle faces the actual projectile path.
## Keep the normal formation/attack heading whenever no discharge is imminent.
func _aim_for_shot(index: int, friendly: bool, time: float, fallback: float) -> float:
	var closest: Shot
	var distance: float = 0.38
	for shot: Shot in shots:
		if shot.shooter != index or shot.friendly != friendly:
			continue
		var difference: float = absf(time - shot.launch)
		if difference < distance:
			closest = shot
			distance = difference
	if closest == null:
		return fallback
	var weight: float = 1.0 - smoothstep(0.0, 0.38, distance)
	return lerp_angle(fallback, closest.origin.angle_to_point(closest.target), weight)

## Determine whether the remote field has been reached; the switch occurs under full blackout.
static func uses_alternate_field(time: float) -> bool:
	return time < FIELD_CHANGE

## Return the opacity of the blackout and subsequent final dissolve at any timeline position.
static func blackout(time: float) -> float:
	if time < FIELD_CHANGE:
		return smoothstep(16.8, 18.8, time)
	return maxf(1.0 - smoothstep(19.6, 21.3, time), smoothstep(38.65, DURATION, time))

## Return the camera's smooth world-space transform, including the decaying supermine kick.
func _camera_at(time: float) -> Transform2D:
	var center: Vector2
	var zoom: float
	var shake: Vector2 = Vector2.ZERO
	if time < FIELD_CHANGE:
		center = sample_path(BATTLE_CAMERA, time)
		zoom = lerpf(1.05, 1.15, smoothstep(0.0, AMBUSH, time))
		zoom -= 0.17 * smoothstep(AMBUSH, 8.5, time)
		zoom += 0.37 * smoothstep(DETONATION, 16.5, time)
		var age: float = time - DETONATION
		if age >= 0.0 and age < 1.35:
			var strength: float = 34.0 * pow(1.0 - age / 1.35, 2.0)
			shake = Vector2(sin(age * 71.0), cos(age * 53.0)) * strength
			shake *= Settingscontrol.factor("shake_intensity")
	else:
		center = sample_path(DRIFT_CAMERA, time)
		zoom = lerpf(1.42, 1.65, smoothstep(21.0, WAKE, time))
		zoom = lerpf(zoom, 0.83, smoothstep(DISCOVERY, 36.2, time))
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
	else:
		_draw_lost_ship(elapsed)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var dark: float = blackout(elapsed)
	if dark > 0.0:
		draw_rect(Rect2(-position / scale, get_viewport_rect().size / scale),
			Color(0.0, 0.0, 0.0, dark))

## Draw the four ships, large hostile approach, real projectile sprites and the supermine.
func _draw_battle(time: float) -> void:
	if time < MINE_ARM:
		_draw_radio(MINE_POSITION, time, PURPLE, 1.0 - smoothstep(AMBUSH, MINE_ARM, time), 170)
	for index: int in 12:
		if time < AMBUSH + float(index % 4) * 0.38:
			continue
		if enemy_losses.has(index) and time >= float(enemy_losses[index]):
			var loss: float = enemy_losses[index]
			_draw_wreck(enemy_position(index, loss), time - loss, PURPLE, 0.11)
			continue
		var point: Vector2 = enemy_position(index, time)
		var fallback: float = point.angle_to_point(friendly_position(index % 4,
			minf(time + 0.35, DETONATION)))
		var forward: Vector2 = Vector2.from_angle(_aim_for_shot(index, false, time, fallback))
		_draw_exhaust(point, forward, time + index * 0.19, PURPLE, 0.5, 35.0)
		_draw_ship(FAST_ENEMY if index % 3 == 1 else ENEMY, point, forward.angle(),
			0.115 if index % 3 == 1 else 0.125, PURPLE, 1.0)
	for index: int in 4:
		if wing_losses.has(index) and time >= float(wing_losses[index]):
			var loss: float = wing_losses[index]
			_draw_wreck(friendly_position(index, loss), time - loss, BLUE, 0.13)
			continue
		var point: Vector2 = friendly_position(index, time)
		var heading: float = _aim_for_shot(index, true, time, _friendly_heading(index, time))
		var power: float = 1.0
		if index == 0 and time > DETONATION:
			var age: float = time - DETONATION
			heading = _friendly_heading(0, DETONATION) - 6.1 * (1.0 - exp(-age * 0.9))
			power = 1.0 - smoothstep(0.12, 1.4, age)
			_draw_damage_sparks(point, heading, age, 1.0 - smoothstep(0.2, 2.1, age))
		var direction: Vector2 = Vector2.from_angle(heading)
		_draw_exhaust(point, direction, time + index * 0.27, BLUE, power, 40.0)
		_draw_ship(SHIP, point, heading + PI * 0.5, 0.15, BLUE, power)
	_draw_shots(time)
	if time >= MINE_ARM:
		_draw_supermine(time)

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

## Draw thrust particles behind the actual heading with a fading, tapered trail.
func _draw_exhaust(point: Vector2, forward: Vector2, time: float, color: Color,
		power: float, nozzle: float) -> void:
	if power <= 0.0:
		return
	var side: Vector2 = forward.orthogonal()
	for index: int in Settingscontrol.particle_count(15):
		var progress: float = fposmod(time * 2.0 + index * 0.137, 1.0)
		var distance: float = nozzle + progress * 75.0
		var spread: float = sin(index * 7.91) * lerpf(6.0, 13.0, progress)
		var location: Vector2 = point - forward * distance + side * spread
		var size: float = lerpf(6.0, 2.0, progress)
		var tint: Color = color.lightened(0.55) if progress < 0.18 else color
		_pose(location, forward.angle())
		draw_rect(Rect2(-Vector2(size, 3.0) * 0.5, Vector2(size, 3.0)),
			Color(tint, power * (1.0 - progress) * 0.85))
	draw_set_transform_matrix(camera_transform)

## Play each immutable projectile along its planned trajectory, with a real sprite and impact.
func _draw_shots(time: float) -> void:
	for shot: Shot in shots:
		if time < shot.launch or time > shot.arrival + 0.55:
			continue
		var direction: Vector2 = shot.origin.direction_to(shot.target)
		var tint: Color = BLUE if shot.friendly else PURPLE
		if time < shot.arrival:
			var progress: float = inverse_lerp(shot.launch, shot.arrival, time)
			var point: Vector2 = shot.origin.lerp(shot.target, progress)
			var texture: Texture2D = ION_ROUND if shot.friendly else HOSTILE_ROUND
			var dimensions: Vector2 = texture.get_size() * (0.12 if shot.friendly else 0.105)
			var trail: float = minf(40.0, shot.origin.distance_to(point))
			draw_line(point - direction * trail, point, Color(tint, 0.46), 3.0)
			_pose(point, direction.angle() + PI * 0.5)
			draw_texture_rect(texture, Rect2(-dimensions * 0.5, dimensions), false)
			draw_set_transform_matrix(camera_transform)
			if time - shot.launch < 0.085:
				_draw_burst(shot.origin, time - shot.launch, tint, 0.18, 25.0)
		elif shot.impact:
			_draw_burst(shot.target, time - shot.arrival, tint, 0.55, 54.0)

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

## Scatter hull-colored fragments outward after each authored loss, then leave the battlefield clear.
func _draw_wreck(point: Vector2, age: float, color: Color, art_scale: float) -> void:
	if age < 0.0 or age > 2.2:
		return
	_draw_burst(point, age, color, 0.9, 125.0)
	var texture: Texture2D = SHIP if color == BLUE else ENEMY
	var native: Vector2 = texture.get_size()
	var width: float = native.x * 0.18
	for index: int in 9:
		var column: int = index % 3
		var row: int = floori(float(index) / 3.0)
		var region: Rect2 = Rect2(native * 0.23 + Vector2(column, row) * width,
			Vector2.ONE * width)
		var direction: Vector2 = Vector2(column - 1, row - 1).normalized()
		var displacement: Vector2 = direction * (25.0 + age * (65.0 + index * 8.0))
		_pose(point + displacement, age * (index % 4 - 1.5))
		var size: Vector2 = region.size * art_scale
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
		_draw_ship(MINE, MINE_POSITION, time * 0.35, lerpf(0.23, 0.63, charge), PURPLE, 1.0)
		var radius: float = lerpf(140.0, 60.0, charge)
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
	var core: float = maxf(5.0, floorf(155.0 * opacity / 5.0) * 5.0)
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
	var drift_heading: float = -0.7 + sin((time - FIELD_CHANGE) * 0.26) * 0.42
	var heading: float = lerp_angle(drift_heading, 0.0, wake)
	var ignition: float = wake * smoothstep(WAKE + 0.9, WAKE + 2.5, time)
	if time > WAKE and time < WAKE + 1.7:
		ignition *= 0.45 + 0.55 * absf(sin((time - WAKE) * 14.0))
	_draw_station(STATION_POSITION, time)
	_draw_incoming(time)
	_draw_exhaust(point, Vector2.from_angle(heading), time, BLUE, ignition, 40.0)
	_draw_ship(SHIP, point, heading + PI * 0.5, 0.15, BLUE, wake)
	if time > WAKE and time < WAKE + 1.8:
		_draw_damage_sparks(point, heading, time - WAKE, (1.0 - wake) * 0.75)
	var signal_power: float = smoothstep(29.0, 29.6, time) * (1.0 - smoothstep(31.4, 32.3, time))
	_draw_radio(point, time - 29.0, BLUE, signal_power, 285.0)

## Build a large angular armored station from an original dark-violet pixel-art silhouette.
## The hangar mouths, layered plates, braces, lights and antennae make its scale readable.
func _draw_station(point: Vector2, time: float) -> void:
	_pose(point)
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
					Color(PURPLE, 0.22 + 0.38 * absf(sin(time * 1.1 + row + light))))
		draw_rect(Rect2(-184, side * 340 - 14, 328, 28), shadow)
		draw_rect(Rect2(-158, side * 340 - 6, 276, 12), rim)
		draw_rect(Rect2(100, side * 410 - 4, 120, 8), rim)
		draw_rect(Rect2(212, side * 410 - 10, 16, 20), PURPLE)
	# Three dark launching bays face the player; the ships emerge from their open mouths.
	for bay: int in 3:
		var y: float = -190.0 + bay * 190.0
		draw_rect(Rect2(-350, y - 50, 182, 100), rim)
		draw_rect(Rect2(-338, y - 40, 160, 80), Color("#100b1b"))
		draw_rect(Rect2(-328, y - 32, 12, 64), plate)
		draw_rect(Rect2(-308, y - 34, 108, 8), PURPLE.darkened(0.45))
		draw_rect(Rect2(-308, y + 26, 108, 8), PURPLE.darkened(0.45))
		for light: int in 5:
			var pulse: float = 0.35 + 0.55 * absf(sin(time * 3.2 - light * 0.9))
			draw_rect(Rect2(-322 + light * 21, y + 44, 8, 5), Color(PURPLE, pulse))
	# Central reactor slit and highly visible docking structures on the right flank.
	draw_rect(Rect2(-38, -268, 76, 536), shadow)
	for index: int in 9:
		var y: float = -245.0 + 60.0 * index
		draw_rect(Rect2(-30, y, 60, 34), Color("#633c88"))
		draw_rect(Rect2(-22, y + 6, 44, 12), PURPLE.darkened(0.12))
	draw_rect(Rect2(264, -92, 130, 184), shadow)
	draw_rect(Rect2(278, -80, 104, 160), plate)
	draw_rect(Rect2(294, -60, 74, 120), rim)
	for index: int in 5:
		draw_rect(Rect2(304, -52 + index * 24, 54, 10), Color("#1b1329"))
	draw_set_transform_matrix(camera_transform)

## Deploy increasing numbers of hostile craft from the three actual station hangar positions.
func _draw_incoming(time: float) -> void:
	for index: int in 24:
		var launch: float = 33.0 + index * 0.17
		if time < launch:
			continue
		var bay: float = -190.0 + float(index % 3) * 190.0
		var start: Vector2 = STATION_POSITION + Vector2(-340.0, bay)
		var destination := Vector2(1150.0 + (index % 4) * 34.0, 170.0 + (index % 9) * 90.0)
		var progress: float = smoothstep(launch, launch + 3.2, time)
		var point: Vector2 = start.lerp(destination, progress)
		var direction: Vector2 = start.direction_to(destination)
		_draw_exhaust(point, direction, time + index * 0.2, PURPLE, progress, 30.0)
		_draw_ship(FAST_ENEMY if index % 4 == 1 else ENEMY, point, direction.angle(),
			0.115, PURPLE, 1.0)
