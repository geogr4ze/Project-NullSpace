class_name CombatImpact
extends "res://scripts/visuals/wave_pixel_trail.gd"

const MAX_ACTIVE: int = 80
const SHAKE_SECONDS: float = 0.18
const RAILGUN_VIOLET := Color8(151, 71, 255)
const SHIELD_BLUE := Color8(72, 155, 255)
const HULL_DEBRIS := Color8(191, 200, 213)

var impact_age: float = 0.0
var strength: float = 0.0
var direction: Vector2 = Vector2.UP
var shield_hit: bool = false
var breaking: bool = false
var shake_amplitude: float = 0.0

## Emit a bounded cosmetic impact in world space. Shield hits spread sideways and outward;
## hull penetrations scatter in the travel direction. The caller supplies impact severity
## in damage units and opts into local-player shake. No collisions or damage are created.
static func spawn(parent: Node, point: Vector2, heading: Vector2, tint: Color,
		damage: float, on_shield: bool, breaks: bool = false,
		shake: bool = false) -> CombatImpact:
	if not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var active: Array[Node] = parent.get_tree().get_nodes_in_group("combat_impact")
	if active.size() >= MAX_ACTIVE:
		for old: Node in active:
			if not old.is_queued_for_deletion():
				old.queue_free()
				break
	var impact: CombatImpact = CombatImpact.new()
	impact.name = "ShieldImpact" if on_shield else "HullImpact"
	impact.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	impact.z_index = 6
	impact.pixel_tint = tint
	impact.free_after_burst = true
	impact.shield_hit = on_shield
	impact.breaking = breaks
	impact.strength = clampf(sqrt(maxf(1.0, damage) / 25.0), 0.2, 1.4)
	if breaks:
		impact.strength = maxf(1.15, impact.strength * 1.25)
	impact.direction = heading.normalized() if not heading.is_zero_approx() else Vector2.UP
	impact.lifetime = lerpf(0.26, 0.54, minf(1.0, impact.strength))
	if shake:
		impact.shake_amplitude = minf(10.0, 7.0 * impact.strength)
	parent.add_child(impact)
	impact.global_position = point
	impact.add_to_group("combat_impact")
	impact._emit_particles(point)
	return impact


## Create square debris in a fan. High damage produces more and faster particles;
## smaller pieces travel further. Shield break adds extra energetic fragments.
func _emit_particles(point: Vector2) -> void:
	var count: int = Settingscontrol.particle_count(clampi(roundi(5.0 + 43.0 * strength), 8, 65))
	var tangent: Vector2 = direction.orthogonal()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	for index: int in count:
		var pixel: Pixel = Pixel.new()
		var size_factor: float = rng.randf()
		pixel.size = lerpf(2.0, 5.5, size_factor) * lerpf(0.7, 1.2, minf(strength, 1.0))
		pixel.world_position = point + tangent * rng.randf_range(-6.0, 6.0) * strength
		var speed: float = lerpf(210.0, 65.0, size_factor) * lerpf(0.45, 1.3, strength)
		var angle: float = rng.randf_range(-1.4, 1.4) if shield_hit else rng.randf_range(-0.55, 0.55)
		pixel.velocity = direction.rotated(angle) * speed
		pixels.append(pixel)
	set_process(true)
	queue_redraw()


## Advance the flash/ripple and inherited world-space fading particles together.
func _process(delta: float) -> void:
	impact_age += delta
	advance(delta)
	queue_redraw()
	if impact_age >= lifetime:
		queue_free()


## Return a sharp, nonstacking camera-shake contribution that decays to zero.
func current_shake() -> float:
	var remaining: float = 1.0 - clampf(impact_age / SHAKE_SECONDS, 0.0, 1.0)
	return shake_amplitude * remaining * remaining


## Draw a brief white-hot pixel flash, colored shield ripple and fading fragments.
## Alternate metallic and colored hull fragments while retaining the weapon's palette.
func _draw() -> void:
	var progress: float = clampf(impact_age / lifetime, 0.0, 1.0)
	if shield_hit and progress < 0.65:
		var ripple_alpha: float = (1.0 - progress / 0.65) * 0.85
		var radius: float = lerpf(3.0, 12.0 + 40.0 * strength, progress / 0.65)
		var color := Color(pixel_tint, ripple_alpha)
		draw_arc(Vector2.ZERO, radius, direction.angle() - 1.65,
			direction.angle() + 1.65, 16, color, maxf(2.0, 3.5 * strength), false)
		if breaking:
			draw_arc(Vector2.ZERO, radius * 0.65, 0.0, TAU, 20,
				Color(pixel_tint, ripple_alpha * 0.6), 2.0, false)
	var flash: float = 1.0 - clampf(impact_age / 0.085, 0.0, 1.0)
	if flash > 0.0:
		var size: float = maxf(3.0, 13.0 * strength) * flash
		draw_rect(Rect2(-Vector2.ONE * size * 0.5, Vector2.ONE * size),
			Color(pixel_tint.lightened(0.75), flash))
	for index: int in pixels.size():
		var pixel: Pixel = pixels[index]
		var center: Vector2 = to_local(pixel.world_position)
		var tint: Color = pixel_color(pixel.age)
		if not shield_hit and index % 3 == 0:
			tint = Color(HULL_DEBRIS, tint.a)
		elif index % 5 == 0:
			tint = tint.lightened(0.35)
		var size: Vector2 = Vector2.ONE * pixel.size
		draw_rect(Rect2(center - size * 0.5, size), tint)
