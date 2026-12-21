class_name ShipDestruction
extends Node2D

signal finished

const DURATION: float = 1.2
const FRACTURE_TIME: float = 0.12
const MAX_ACTIVE: int = 48

class Fragment:
	var region: Rect2
	var center: Vector2
	var velocity: Vector2
	var spin: float

class Spark:
	var velocity: Vector2
	var size: float

# The same authored frame is reused across many enemies. Cache only compact geometry.
static var frame_geometry: Dictionary = {}

var texture: Texture2D
var fragments: Array[Fragment] = []
var sparks: Array[Spark] = []
var tint: Color
var momentum: Vector2
var core: Vector2
var scale_pixels: Vector2
var age: float = 0.0
var blast_size: float

## Capture the currently displayed animated frame, preserving its authored transform.
## All fragments live in the arena independently of the gameplay ship and its collisions.
static func from_sprite(parent: Node, skin: AnimatedSprite2D, drift: Vector2,
		color: Color, player_death: bool = false) -> ShipDestruction:
	var frame: Texture2D = skin.sprite_frames.get_frame_texture(skin.animation, skin.frame)
	if frame == null:
		return null
	var origin: Vector2 = skin.offset - frame.get_size() * 0.5 if skin.centered else skin.offset
	return from_texture(parent, frame, skin.global_transform, origin, drift, color, player_death)


## Detach a visual snapshot from any authored or procedurally rasterized ship.
## Limit simultaneous enemy wrecks while always retaining the player's destruction.
static func from_texture(parent: Node, frame: Texture2D, pose: Transform2D,
		origin: Vector2, drift: Vector2, color: Color,
		player_death: bool = false) -> ShipDestruction:
	if not is_instance_valid(parent) or not parent.is_inside_tree() or frame == null:
		return null
	var active: Array[Node] = parent.get_tree().get_nodes_in_group("ship_destruction")
	if active.size() >= MAX_ACTIVE:
		for old: Node in active:
			if old.process_mode != Node.PROCESS_MODE_ALWAYS and not old.is_queued_for_deletion():
				old.queue_free()
				break
	var effect: ShipDestruction = ShipDestruction.new()
	effect.name = "ShipDestruction"
	effect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	effect.z_index = 4
	if player_death:
		effect.process_mode = Node.PROCESS_MODE_ALWAYS
		effect.name = "PlayerDestruction"
	parent.add_child(effect)
	effect.global_position = pose.origin
	effect.global_rotation = pose.get_rotation()
	effect.texture = frame
	effect.scale_pixels = pose.get_scale().abs()
	effect.momentum = drift
	effect.tint = color
	effect._fracture(origin, player_death)
	effect.add_to_group("ship_destruction")
	return effect


## Cache visible bounds and a bright, saturated pixel near the authored hull's center.
## The art has large transparent margins; sample its native 32-pixel grid when applicable.
## This avoids scanning and retaining full-resolution images on every death.
static func _geometry(frame: Texture2D) -> Dictionary:
	var key: int = frame.get_instance_id()
	if frame_geometry.has(key):
		return frame_geometry[key]
	var size: Vector2 = frame.get_size()
	var image: Image = frame.get_image()
	var bounds := Rect2(Vector2.ZERO, size)
	var center: Vector2 = size * 0.5
	var grid: int = 1
	if image != null and not image.is_empty():
		if not image.is_compressed() or image.decompress() == OK:
			if (image.get_width() % 32 == 0 and image.get_height() % 32 == 0
					and image.get_width() >= 256):
				grid = 32
				image.resize(image.get_width() / grid, image.get_height() / grid,
					Image.INTERPOLATE_NEAREST)
			var used: Rect2i = image.get_used_rect()
			if used.has_area():
				bounds = Rect2(Vector2(used.position) * grid, Vector2(used.size) * grid)
				var midpoint: Vector2 = Rect2(used).get_center()
				var best: float = -1.0
				center = midpoint * grid
				for y: int in range(used.position.y, used.end.y):
					for x: int in range(used.position.x, used.end.x):
						var pixel: Color = image.get_pixel(x, y)
						if pixel.a < 0.5 or pixel.s < 0.25:
							continue
						var point: Vector2 = Vector2(x + 0.5, y + 0.5)
						var distance: float = point.distance_to(midpoint) / maxf(1.0, used.size.length())
						var score: float = pixel.v * (0.5 + pixel.s * 0.5) - distance * 1.6
						if score > best:
							best = score
							center = point * grid
	var data: Dictionary = {"bounds": bounds, "core": center, "grid": grid}
	# Procedural frame textures are transient; only cache resource-backed artwork.
	if not frame.resource_path.is_empty():
		frame_geometry[key] = data
	return data


## Partition the visible texture into four quadrants (five pieces for large hulls).
## Each piece uses its exact original unmodified source region and an independent spin.
func _fracture(origin: Vector2, player_death: bool) -> void:
	var data: Dictionary = _geometry(texture)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var bounds: Rect2 = data["bounds"]
	var grid: float = float(data["grid"])
	var center: Vector2 = bounds.get_center().snapped(Vector2.ONE * grid)
	core = (origin + Vector2(data["core"])) * scale_pixels
	blast_size = clampf((bounds.size * scale_pixels).length() * 0.23, 8.0, 39.0)
	if player_death:
		blast_size = maxf(22.0, blast_size)
	var regions: Array[Rect2] = []
	if blast_size >= 23.0 and bounds.size.x >= grid * 5.0:
		var half_width: float = maxf(grid, floorf(bounds.size.x * 0.11 / grid) * grid)
		var left: float = center.x - half_width
		var right: float = center.x + half_width
		regions.append(Rect2(Vector2(left, bounds.position.y),
			Vector2(right - left, bounds.size.y)))
		_append_quadrants(regions, bounds, center.y, left, right)
	else:
		_append_quadrants(regions, bounds, center.y, center.x, center.x)
	for region: Rect2 in regions:
		if not region.has_area():
			continue
		var fragment: Fragment = Fragment.new()
		fragment.region = region
		fragment.center = (origin + region.get_center()) * scale_pixels
		var direction: Vector2 = (fragment.center - core).normalized()
		if direction.is_zero_approx():
			direction = Vector2.from_angle(rng.randf() * TAU)
		fragment.velocity = (direction.rotated(rng.randf_range(-0.22, 0.22))
			* rng.randf_range(38.0, 82.0) * lerpf(0.8, 1.35, blast_size / 39.0))
		fragment.spin = rng.randf_range(-2.8, 2.8)
		fragments.append(fragment)
	for index: int in clampi(roundi(blast_size * 0.9), 12, 42):
		var spark: Spark = Spark.new()
		spark.velocity = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(48.0, 155.0)
		spark.size = rng.randf_range(2.0, 4.5)
		sparks.append(spark)


## Add four exterior texture rectangles around an optional central strip.
func _append_quadrants(regions: Array[Rect2], bounds: Rect2, y: float,
		left: float, right: float) -> void:
	regions.append(Rect2(bounds.position, Vector2(left - bounds.position.x, y - bounds.position.y)))
	regions.append(Rect2(Vector2(bounds.position.x, y),
		Vector2(left - bounds.position.x, bounds.end.y - y)))
	regions.append(Rect2(Vector2(right, bounds.position.y),
		Vector2(bounds.end.x - right, y - bounds.position.y)))
	regions.append(Rect2(Vector2(right, y), bounds.end - Vector2(right, y)))


## Move the independent wreck with the ship's last momentum; finish after a fixed duration.
func _process(delta: float) -> void:
	age += maxf(0.0, delta)
	global_position += momentum * delta
	queue_redraw()
	if age >= DURATION:
		finished.emit()
		queue_free()


## Reassemble the original hull during the core flash, then draw independently drifting
## fragments, a compact core explosion, and fading energy sparks. No physics body is created.
func _draw() -> void:
	if texture == null:
		return
	var elapsed: float = maxf(0.0, age - FRACTURE_TIME)
	var opacity: float = 1.0 - smoothstep(0.45, DURATION, age)
	var drift_time: float = elapsed * (1.0 - 0.28 * elapsed)
	for fragment: Fragment in fragments:
		var center: Vector2 = fragment.center + fragment.velocity * drift_time
		var size: Vector2 = fragment.region.size * scale_pixels
		draw_set_transform(center, fragment.spin * elapsed)
		draw_texture_rect_region(texture, Rect2(-size * 0.5, size), fragment.region,
			Color(1.0, 1.0, 1.0, opacity))
	draw_set_transform(Vector2.ZERO)
	if age < FRACTURE_TIME:
		var flare: float = blast_size * smoothstep(0.0, FRACTURE_TIME, age)
		draw_rect(Rect2(core - Vector2.ONE * flare * 0.5, Vector2.ONE * flare),
			tint.lightened(0.8))
	else:
		var flash: float = 1.0 - clampf(elapsed / 0.22, 0.0, 1.0)
		if flash > 0.0:
			var radius: float = blast_size * (1.0 + elapsed * 5.0)
			draw_arc(core, radius, 0.0, TAU, 20, Color(tint, flash), 3.0, false)
			var size: float = blast_size * 1.4 * flash
			draw_rect(Rect2(core - Vector2.ONE * size * 0.5, Vector2.ONE * size),
				Color(tint.lightened(0.75), flash))
		for spark: Spark in sparks:
			var alpha: float = 1.0 - clampf(elapsed / 0.65, 0.0, 1.0)
			if alpha <= 0.0:
				break
			var point: Vector2 = core + spark.velocity * elapsed
			var size: Vector2 = Vector2.ONE * spark.size
			draw_rect(Rect2(point - size * 0.5, size), Color(tint, alpha))
