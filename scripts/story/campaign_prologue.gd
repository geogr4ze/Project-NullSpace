extends Node2D

const TutorialProgress = preload("res://scripts/tutorial/tutorial_progress.gd")
const SHIP = preload("res://assets/player/primary1/primary1_skin.png")
const ENEMY = preload("res://assets/enemies/enemy1_skin.png")
const MINE = preload("res://assets/enemies/enemy6/enemy6_mine_01.png")
const DESIGN_SIZE: Vector2 = Vector2(1700, 900)
const DURATION: float = 28.0
const BLUE := Color("#499bff")
const PURPLE := Color("#cb8eff")
const DARK := Color("#060912")
const MAIN_SCENE: String = "res://scenes/main.tscn"
const TUTORIAL_SCENE: String = "res://scenes/tutorial.tscn"

var elapsed: float = 0.0
var finished: bool = false
var mine_played: bool = false
var discovery_played: bool = false

## Initialize the isolated cinematic; the selected campaign is not created until gameplay begins.
## Use the original space artwork and a uniform design-space transform for all viewport sizes.
func _ready() -> void:
	Settingscontrol.gameplay_entry = false
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	get_viewport().size_changed.connect(_layout)
	_layout()

## Uniformly fit the scene without stretching pixel artwork or clipping the squad formation.
func _layout() -> void:
	var size: Vector2 = get_viewport_rect().size
	var fit: float = minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	scale = Vector2.ONE * fit
	position = (size - DESIGN_SIZE * fit) * 0.5
	queue_redraw()

## Advance a deterministic 28-second visual story, playing each cinematic effect at most once.
func _process(delta: float) -> void:
	if finished:
		return
	elapsed = minf(DURATION, elapsed + delta)
	if elapsed >= 9.0 and not mine_played:
		mine_played = true
		Sfxcontrol.play_cue("enemy6_explode")
	if elapsed >= 24.0 and not discovery_played:
		discovery_played = true
		Sfxcontrol.play_cue("enemy7")
	queue_redraw()
	if elapsed >= DURATION:
		_finish()

## Allow the cinematic to be skipped without adding any HUD, text or buttons to the scene.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()

## Decide the next screen from the global tutorial completion, independent of the current slot.
static func next_scene(training_complete: bool) -> String:
	return MAIN_SCENE if training_complete else TUTORIAL_SCENE

## Enter training for first-time pilots, otherwise enter the selected campaign exactly once.
func _finish() -> void:
	if finished:
		return
	finished = true
	Settingscontrol.gameplay_entry = true
	get_tree().change_scene_to_file.call_deferred(next_scene(TutorialProgress.completed()))

## Render the current story beat without instantiating combat actors or mutating saves.
func _draw() -> void:
	if elapsed < 10.0:
		_draw_interception(elapsed)
	elif elapsed < 15.0:
		_draw_knockout(elapsed - 10.0)
	elif elapsed < 21.0:
		_draw_drift(elapsed - 15.0)
	else:
		_draw_reactivation(elapsed - 21.0)

## Show the four-ship formation approaching a signal, then being ambushed from the far side.
## A supermine grows into a violent violet shockwave that separates the player.
func _draw_interception(time: float) -> void:
	var approach: float = clampf(time / 5.0, 0.0, 1.0)
	var leader: Vector2 = Vector2(160, 450).lerp(Vector2(755, 450), approach)
	var offsets: Array[Vector2] = [
		Vector2.ZERO, Vector2(-170, -100), Vector2(-170, 100), Vector2(-340, 0)
	]
	var ambush: float = clampf((time - 5.0) / 4.0, 0.0, 1.0)
	var impact: float = clampf((time - 9.0) / 1.0, 0.0, 1.0)
	var signal_position: Vector2 = Vector2(1370, 450)
	_draw_signal(signal_position, time, PURPLE, 1.0 - ambush)
	for index: int in offsets.size():
		var separation: Vector2 = Vector2(-40, 0)
		if index > 0:
			separation = Vector2(-120 - index * 45.0, (index - 2) * 240.0)
		var position_: Vector2 = leader + offsets[index] + separation * ambush * ambush
		var visibility: float = 1.0 if index == 0 else 1.0 - impact
		_draw_ship(SHIP, position_, PI * 0.5 + ambush * (index - 1) * 0.10,
			86.0, BLUE, visibility)
		if time < 9.0:
			_draw_exhaust(position_, time, Vector2.LEFT, BLUE, visibility)
	if time >= 5.0:
		for index: int in 12:
			var row: float = float(index % 6) * 110.0 + 175.0
			var enemy_position: Vector2 = Vector2(1770 + float(index / 6) * 160.0, row)
			enemy_position.x -= ambush * (620.0 + 35.0 * (index % 3))
			_draw_ship(ENEMY, enemy_position, PI, 72.0, PURPLE, 1.0)
			var bolt: Vector2 = enemy_position - Vector2(60.0 + fposmod(time * 310 + index * 61, 270), 0)
			draw_line(bolt, bolt + Vector2(-35, 0), PURPLE, 4.0)
		var mine_position: Vector2 = Vector2(925, 450)
		if time < 9.0:
			_draw_ship(MINE, mine_position, time * 0.12, 90.0 + ambush * 100.0,
				PURPLE, ambush)
		else:
			_draw_blast(mine_position, impact)
			draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), Color(0.6, 0.4, 1.0,
				sin(impact * PI) * 0.32))

## After the blast, show the player tumbling far away as all propulsion and lighting fail.
func _draw_knockout(time: float) -> void:
	var progress: float = clampf(time / 5.0, 0.0, 1.0)
	var ship_position: Vector2 = Vector2(750, 450).lerp(Vector2(220, 720),
		smoothstep(0.0, 1.0, progress))
	_draw_ship(SHIP, ship_position, PI * 0.5 - progress * TAU, 86.0,
		BLUE.lerp(DARK, progress), 1.0)
	_draw_blast(Vector2(925, 450), minf(1.0, 0.75 + time * 0.06))
	draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), Color(0.01, 0.02, 0.045, progress * 0.93))

## Compress years of silent drifting into changing star positions and a fully dark, unpowered hull.
## No cockpit HUD, status text or gameplay state is displayed or changed.
func _draw_drift(time: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), Color(0.01, 0.02, 0.045, 0.86))
	for index: int in 58:
		var x: float = fposmod(index * 173.0 - time * (22.0 + index % 5 * 38.0), DESIGN_SIZE.x)
		var y: float = fposmod(index * 97.0 + 20.0, DESIGN_SIZE.y)
		var light: float = 0.15 + 0.20 * sin(time * 1.5 + index)
		draw_rect(Rect2(x, y, 3, 3), Color(0.6, 0.7, 0.9, clampf(light, 0.08, 0.45)))
	var ship_position: Vector2 = Vector2(250, 670).lerp(Vector2(650, 480), time / 6.0)
	_draw_ship(SHIP, ship_position, -PI * 0.25 + time * 0.15, 76.0, DARK, 1.0)

## Reactivate the player's glow, broadcast unanswered signals and reveal the nearby hostile base.
## A growing enemy formation approaches before the scene fades into the campaign/training.
func _draw_reactivation(time: float) -> void:
	var glow: float = smoothstep(0.0, 2.0, time)
	var ship_position: Vector2 = Vector2(650, 480).lerp(Vector2(470, 450), glow)
	draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), Color(0.01, 0.02, 0.045,
		0.86 * (1.0 - glow)))
	_draw_ship(SHIP, ship_position, PI * 0.5, 84.0, DARK.lerp(BLUE, glow), 1.0)
	_draw_exhaust(ship_position, time, Vector2.LEFT, BLUE, glow)
	_draw_signal(ship_position, time, BLUE, glow * (1.0 - smoothstep(2.0, 4.0, time)))
	var reveal: float = smoothstep(2.0, 4.5, time)
	var base_position: Vector2 = Vector2(1590, 420)
	_draw_base(base_position, reveal)
	for index: int in 20:
		var delay: float = 3.0 + index * 0.09
		var progress: float = clampf((time - delay) / 3.0, 0.0, 1.0)
		if progress <= 0.0:
			continue
		var row: float = 140.0 + (index % 10) * 67.0
		var location: Vector2 = base_position.lerp(
			Vector2(780.0 + (index / 10) * 170.0, row), progress)
		_draw_ship(ENEMY, location, PI, 64.0, PURPLE, minf(1.0, progress * 3.0))
	draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), Color(0.0, 0.0, 0.0,
		smoothstep(6.0, 7.0, time)))

## Draw an existing texture at its native aspect ratio, with optional hull lighting/tint.
## Ship rotations are authored in radians; width is the logical display size.
func _draw_ship(texture: Texture2D, location: Vector2, angle: float, width: float,
		tint: Color, opacity: float) -> void:
	var size: Vector2 = texture.get_size() / texture.get_width() * width
	draw_set_transform(location, angle)
	var halo: Color = tint
	halo.a = opacity * 0.16
	draw_rect(Rect2(-size * 0.32, size * 0.64), halo)
	draw_texture_rect(texture, Rect2(-size * 0.5, size), false,
		Color(tint.r, tint.g, tint.b, clampf(opacity, 0.0, 1.0)).lerp(
			Color(1, 1, 1, clampf(opacity, 0.0, 1.0)), 0.45 if tint != DARK else 0.0))
	draw_set_transform(Vector2.ZERO)

## Draw short square-pixel thrust traces behind a powered ship.
func _draw_exhaust(location: Vector2, time: float, direction: Vector2, color: Color,
		intensity: float) -> void:
	for index: int in 7:
		var distance: float = 43.0 + fposmod(time * 120.0 + index * 14.0, 110.0)
		var point: Vector2 = location + direction * distance + Vector2(0, (index % 3 - 1) * 10)
		var tint: Color = color
		tint.a = intensity * (1.0 - (distance - 43.0) / 110.0)
		draw_rect(Rect2(point, Vector2(8, 4)), tint)

## Emit an expanding diegetic radio pulse; no text or interface is used to explain the signal.
func _draw_signal(location: Vector2, time: float, color: Color, intensity: float) -> void:
	for index: int in 3:
		var progress: float = fposmod(time * 0.48 + index / 3.0, 1.0)
		var tint: Color = color
		tint.a = intensity * (1.0 - progress) * 0.68
		draw_arc(location, 20.0 + progress * 175.0, 0.0, TAU, 32, tint, 3.0)

## Draw a growing, angular void shockwave and dispersed square plasma debris.
func _draw_blast(location: Vector2, progress: float) -> void:
	var radius: float = 40.0 + progress * 710.0
	for index: int in 3:
		var tint: Color = PURPLE
		tint.a = (1.0 - progress) * (0.75 - index * 0.15)
		draw_arc(location, maxf(8.0, radius - index * 36.0), 0.0, TAU, 36, tint, 7.0)
	for index: int in 44:
		var direction: Vector2 = Vector2.from_angle(index * TAU / 44.0)
		var point: Vector2 = location + direction * radius * (0.65 + (index % 5) * 0.07)
		draw_rect(Rect2(point, Vector2.ONE * 8.0), Color(0.8, 0.4, 1.0,
			(1.0 - progress) * 0.65))

## Reveal a visually distinct geometric hostile station using the existing enemy palette.
func _draw_base(location: Vector2, opacity: float) -> void:
	var hull: Color = Color("#332447")
	hull.a = opacity
	var edge: Color = PURPLE
	edge.a = opacity * 0.85
	draw_circle(location, 154.0, hull)
	draw_arc(location, 154.0, 0.0, TAU, 32, edge, 5.0)
	draw_arc(location, 112.0, 0.0, TAU, 28, edge, 4.0)
	for index: int in 8:
		var angle: float = index * TAU / 8.0
		draw_set_transform(location + Vector2.from_angle(angle) * 155.0, angle)
		draw_rect(Rect2(-25, -19, 78, 38), hull)
		draw_rect(Rect2(29, -7, 20, 14), edge)
	draw_set_transform(Vector2.ZERO)
	draw_circle(location, 36.0, edge)
