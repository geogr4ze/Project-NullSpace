extends Node2D

const LensShader = preload("res://scripts/visuals/void_lens.gdshader")
const MAX_LENSES: int = 8
const MAX_SHAKE: float = 10.0
const SHAKE_RANGE: float = 600.0
const SHAKE_SECONDS: float = 0.24
const RENDER_Z: int = 100

var player: Node2D
var overlay: ColorRect
var lens_material: ShaderMaterial
var lens_count: int = 0
var shake_pixels: Vector2 = Vector2.ZERO
var lens_data: PackedVector4Array = PackedVector4Array()


## Set up one input-transparent world postprocess, below mine danger art and the HUD.
## The effect samples the battlefield once; it does not change the viewport or camera.
func _ready() -> void:
	z_as_relative = false
	z_index = RENDER_Z
	overlay = ColorRect.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lens_material = ShaderMaterial.new()
	lens_material.shader = LensShader
	overlay.material = lens_material
	add_child(overlay)
	overlay.hide()
	lens_data.resize(MAX_LENSES)


## Return the distance-attenuated, quadratic-decay shake amplitude in logical pixels.
## Multiple blasts use the strongest amplitude instead of adding unbounded shaking.
static func impact_strength(distance: float, age: float) -> float:
	var proximity: float = 1.0 - smoothstep(0.0, SHAKE_RANGE, maxf(distance, 0.0))
	var remaining: float = 1.0 - clampf(age / SHAKE_SECONDS, 0.0, 1.0)
	return MAX_SHAKE * proximity * remaining * remaining


## Collect the visible blast sources registered under this gameplay scene only.
## Retain the eight highest-impact lenses to cap fragment work in dense minefields.
## Refresh the shared material and shift the overlaid hazard outlines by the same
## visual-only shake; native aiming and physics remain untransformed.
func _process(_delta: float) -> void:
	var viewport: Rect2 = get_viewport_rect()
	var canvas: Transform2D = get_canvas_transform()
	var inverse: Transform2D = canvas.affine_inverse()
	# Draw the ColorRect in viewport coordinates without moving any other world node.
	global_transform = inverse
	var candidates: Array[Dictionary] = []
	var effects: Array[Node] = []
	var strongest: float = 0.0
	var phase: float = 0.0
	var player_position: Vector2 = player.global_position if is_instance_valid(player) else Vector2.INF
	for effect: Node in get_tree().get_nodes_in_group("void_explosion_visual"):
		if not get_parent().is_ancestor_of(effect) or effect.is_queued_for_deletion():
			continue
		effects.append(effect)
		if effect.fading or effect.blast_radius <= 0.0:
			continue
		var world_center: Vector2 = effect.get_parent().global_position
		var center: Vector2 = canvas * world_center
		var radius: float = effect.blast_radius * absf(canvas.get_scale().x)
		var bounds: Rect2 = Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		var distance: float = player_position.distance_to(world_center)
		var strength: float = impact_strength(distance, effect.elapsed)
		if strength > strongest:
			strongest = strength
			phase = effect.elapsed
		if radius < 5.0 or not viewport.intersects(bounds):
			continue
		# Large nearby blasts take priority if a late-wave burst exceeds the GPU cap.
		var priority: float = radius / maxf(distance, 120.0) if is_finite(distance) else radius
		candidates.append({"data": Vector4(center.x - viewport.position.x,
			center.y - viewport.position.y, radius, effect.elapsed),
			"bounds": bounds, "priority": priority})
	# Weapon hits contribute shake only, with no extra lens or gameplay transform.
	for impact: Node in get_tree().get_nodes_in_group("combat_impact"):
		if not get_parent().is_ancestor_of(impact) or impact.is_queued_for_deletion():
			continue
		var strength: float = impact.current_shake()
		if strength > strongest:
			strongest = strength
			phase = impact.impact_age
	candidates.sort_custom(_higher_priority)
	lens_count = mini(candidates.size(), MAX_LENSES)
	shake_pixels = (Vector2(sin(phase * TAU * 23.0), cos(phase * TAU * 19.0))
		* strongest * Settingscontrol.factor("shake_intensity")).limit_length(MAX_SHAKE).round().limit_length(MAX_SHAKE)
	var world_offset: Vector2 = inverse.basis_xform(shake_pixels)
	for effect: Node in effects:
		effect.set_render_shake(world_offset)

	if lens_count == 0 and shake_pixels.is_zero_approx():
		overlay.hide()
		return

	# With no shake only the union of active lens bounds needs shading.
	# Lensing falls to zero at the exact radius, requiring no extra collision range.
	var region: Rect2 = viewport if not shake_pixels.is_zero_approx() else Rect2()
	for index: int in lens_count:
		var candidate: Dictionary = candidates[index]
		lens_data[index] = candidate["data"]
		if shake_pixels.is_zero_approx():
			var bounds: Rect2 = candidate["bounds"].intersection(viewport)
			region = bounds if index == 0 else region.merge(bounds)
	for index: int in range(lens_count, MAX_LENSES):
		lens_data[index] = Vector4.ZERO
	overlay.position = region.position
	overlay.size = region.size
	lens_material.set_shader_parameter("viewport_size", viewport.size)
	lens_material.set_shader_parameter("lens_count", lens_count)
	lens_material.set_shader_parameter("lenses", lens_data)
	lens_material.set_shader_parameter("shake_pixels", shake_pixels)
	overlay.show()


## Sort by visual importance, highest first. Equal scores need no particular ordering.
func _higher_priority(left: Dictionary, right: Dictionary) -> bool:
	return float(left["priority"]) > float(right["priority"])
