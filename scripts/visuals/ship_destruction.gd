class_name ShipDestruction
extends Node2D

signal finished

const DURATION: float = 1.2
const FRACTURE_TIME: float = 0.12
const MAX_ACTIVE: int = 48
const PATTERNS_PER_FRAME: int = 10

class Fragment:
	var region: Rect2
	var atlas_region: Rect2
	var center: Vector2
	var draw_offset: Vector2
	var force_point: Vector2
	var mass: int
	var velocity: Vector2
	var spin: float

class Spark:
	var velocity: Vector2
	var size: float

# Reuse native-resolution masks for repeated authored frames. Transient procedural
# frames get a fresh pattern; capped variants prevent GPU churn in large waves.
static var frame_geometry: Dictionary = {}

var texture: Texture2D
var fragment_atlas: Texture2D
var pattern: Dictionary = {}
var laser_death: bool = false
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
		color: Color, player_death: bool = false, laser_hit: bool = false) -> ShipDestruction:
	var frame: Texture2D = skin.sprite_frames.get_frame_texture(skin.animation, skin.frame)
	if frame == null:
		return null
	var origin: Vector2 = skin.offset - frame.get_size() * 0.5 if skin.centered else skin.offset
	return from_texture(parent, frame, skin.global_transform, origin, drift, color,
		player_death, laser_hit)


## Detach a visual snapshot from any authored or procedurally rasterized ship.
## Limit simultaneous enemy wrecks while always retaining the player's destruction.
static func from_texture(parent: Node, frame: Texture2D, pose: Transform2D,
		origin: Vector2, drift: Vector2, color: Color,
		player_death: bool = false, laser_hit: bool = false) -> ShipDestruction:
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
	effect.laser_death = laser_hit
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
				# Dimensions are exact multiples of the grid; retain whole pixel counts.
				image.resize(floori(image.get_width() / float(grid)),
					floori(image.get_height() / float(grid)), Image.INTERPOLATE_NEAREST)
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
	if image == null or image.is_empty() or image.is_compressed():
		image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		bounds = Rect2(Vector2.ZERO, Vector2.ONE)
		center = Vector2.ONE * 0.5
		grid = 1
	var data: Dictionary = {"bounds": bounds, "core": center, "grid": grid,
		"image": image, "patterns": [], "last_pattern": -1}
	# Procedural frame textures are transient; only cache resource-backed artwork.
	if not frame.resource_path.is_empty():
		frame_geometry[key] = data
	return data


## Generate or select a native-pixel fracture pattern, then give every piece an
## independent impulse and torque around its opaque-pixel center of mass.
func _fracture(origin: Vector2, player_death: bool) -> void:
	var data: Dictionary = _geometry(texture)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.randomize()
	var bounds: Rect2 = data["bounds"]
	var grid: float = float(data["grid"])
	core = (origin + Vector2(data["core"])) * scale_pixels
	blast_size = clampf((bounds.size * scale_pixels).length() * 0.23, 8.0, 39.0)
	if player_death:
		blast_size = maxf(22.0, blast_size)
	if laser_death:
		blast_size *= 1.2
		tint = tint.lerp(Color("#75c9ff"), 0.45)
	var count: int = 5 if blast_size >= 23.0 else 4
	pattern = _choose_pattern(data, count, rng)
	fragment_atlas = pattern["atlas"]
	var pieces: Array = pattern["pieces"]
	var average_mass: float = float(pattern["mass"]) / maxf(1.0, pieces.size())
	for piece: Dictionary in pieces:
		var fragment: Fragment = Fragment.new()
		var native_region: Rect2i = piece["region"]
		fragment.region = Rect2(Vector2(native_region.position) * grid,
			Vector2(native_region.size) * grid)
		fragment.atlas_region = Rect2(piece["atlas_region"])
		fragment.center = (origin + Vector2(piece["center"]) * grid) * scale_pixels
		fragment.draw_offset = (origin + fragment.region.position) * scale_pixels - fragment.center
		fragment.force_point = (origin + Vector2(piece["contact"]) * grid) * scale_pixels
		fragment.mass = piece["mass"]
		var radial: Vector2 = fragment.center - core
		var outward: Vector2 = (fragment.force_point - core).normalized()
		if outward.is_zero_approx() or outward.dot(radial) <= 0.0:
			outward = radial.normalized()
		if outward.is_zero_approx():
			outward = Vector2.from_angle(float(piece["angle"]))
		var speed: float = clampf(69.0 * sqrt(average_mass / maxf(1.0, fragment.mass)),
			34.0, 130.0)
		speed *= lerpf(0.85, 1.35, minf(1.0, blast_size / 39.0))
		if laser_death:
			speed *= 1.18
		fragment.velocity = outward.rotated(rng.randf_range(-0.12, 0.12)) * speed
		# The force acts near the core-facing fracture edge. A force through the
		# center of mass yields zero torque; broad heavy pieces resist spinning.
		var arm: Vector2 = fragment.force_point - fragment.center
		var variance: Vector2 = piece["variance"]
		var pixel_size: Vector2 = scale_pixels * grid
		var inertia: float = maxf(1.0, variance.dot(pixel_size * pixel_size))
		fragment.spin = clampf(arm.cross(fragment.velocity) / inertia, -3.2, 3.2)
		fragments.append(fragment)
	for index: int in Settingscontrol.particle_count(clampi(roundi(blast_size * 0.9), 12, 50)):
		var spark: Spark = Spark.new()
		var boost: float = 1.25 if laser_death else 1.0
		spark.velocity = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(48.0, 155.0) * boost
		spark.size = rng.randf_range(2.0, 4.5)
		sparks.append(spark)


## Cache a limited set of randomized shape masks per authored frame, choosing a
## different pattern on consecutive deaths. Changing between four/five pieces is safe.
static func _choose_pattern(data: Dictionary, count: int, rng: RandomNumberGenerator) -> Dictionary:
	var variants: Array = data["patterns"]
	var candidates: Array[int] = []
	for index: int in variants.size():
		if variants[index]["count"] == count:
			candidates.append(index)
	if candidates.size() < PATTERNS_PER_FRAME:
		variants.append(_make_pattern(data, count, rng))
		data["last_pattern"] = variants.size() - 1
		return variants[-1]
	var selected: int = candidates[rng.randi_range(0, candidates.size() - 1)]
	if selected == int(data["last_pattern"]) and candidates.size() > 1:
		selected = candidates[(candidates.find(selected) + 1) % candidates.size()]
	data["last_pattern"] = selected
	return variants[selected]


## Assign every opaque native pixel to one of four/five angular fracture sectors.
## Coherent radial wobble creates jagged, staircase cuts; mass-weighted randomized
## sector widths prevent vanishing or arbitrarily tiny pieces.
static func _make_pattern(data: Dictionary, count: int, rng: RandomNumberGenerator) -> Dictionary:
	var source: Image = data["image"]
	var bounds: Rect2i = source.get_used_rect()
	if not bounds.has_area():
		bounds = Rect2i(Vector2i.ZERO, source.get_size())
	var center: Vector2 = Vector2(data["core"]) / float(data["grid"])
	var phase: float = rng.randf() * TAU
	var turn: float = rng.randf() * TAU
	var cells: Array[Dictionary] = []
	for y: int in range(bounds.position.y, bounds.end.y):
		for x: int in range(bounds.position.x, bounds.end.x):
			if source.get_pixel(x, y).a <= 0.0:
				continue
			var point := Vector2i(x, y)
			var offset: Vector2 = Vector2(point) + Vector2.ONE * 0.5 - center
			var wobble: float = 0.14 * sin(offset.length() * 0.85 + phase)
			wobble += 0.07 * sin(offset.length() * 1.7 + offset.angle() * 2.0 + turn)
			var angle: float = fposmod(offset.angle() - turn + wobble, TAU)
			cells.append({"point": point, "angle": angle})
	cells.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["angle"]) < float(b["angle"]))
	var atlas: Image = Image.create(maxi(1, bounds.size.x * count), maxi(1, bounds.size.y),
		false, Image.FORMAT_RGBA8)
	atlas.fill(Color.TRANSPARENT)
	var groups: Array = []
	var weights: Array[float] = []
	var total: float = 0.0
	for index: int in count:
		weights.append(rng.randf_range(0.65, 1.35))
		total += weights[-1]
	var start: int = 0
	var cumulative: float = 0.0
	for index: int in count:
		cumulative += weights[index]
		var finish: int = cells.size() if index == count - 1 else roundi(
			cells.size() * cumulative / total)
		if cells.size() >= count:
			finish = clampi(finish, start + 1, cells.size() - (count - index - 1))
		if finish > start:
			groups.append(_write_piece(cells, start, finish, source, atlas, bounds, index, center))
		start = finish
	return {"atlas": ImageTexture.create_from_image(atlas), "pieces": groups,
		"mass": cells.size(), "count": count}


## Copy one disjoint sector's unchanged color and alpha to its atlas slot, and
## measure the center of mass, core-facing pressure contact and second moment.
static func _write_piece(cells: Array[Dictionary], start: int, finish: int, source: Image,
		atlas: Image, bounds: Rect2i, index: int, core_point: Vector2) -> Dictionary:
	var shift := Vector2i(index * bounds.size.x, 0) - bounds.position
	var area := Rect2i(cells[start]["point"], Vector2i.ONE)
	var sum: Vector2 = Vector2.ZERO
	var closest: float = INF
	for i: int in range(start, finish):
		var cell: Vector2i = cells[i]["point"]
		area = area.merge(Rect2i(cell, Vector2i.ONE))
		sum += Vector2(cell) + Vector2.ONE * 0.5
		atlas.set_pixelv(cell + shift, source.get_pixelv(cell))
		closest = minf(closest, (Vector2(cell) + Vector2.ONE * 0.5).distance_to(core_point))
	var mass: int = finish - start
	var center: Vector2 = sum / float(mass)
	var variance: Vector2 = Vector2.ZERO
	var contact: Vector2 = Vector2.ZERO
	var contact_count: int = 0
	for i: int in range(start, finish):
		var point: Vector2 = Vector2(cells[i]["point"]) + Vector2.ONE * 0.5
		var offset: Vector2 = point - center
		variance += offset * offset
		if point.distance_to(core_point) <= closest + 2.0:
			contact += point
			contact_count += 1
	return {"region": area, "atlas_region": Rect2i(area.position + shift, area.size),
		"center": center, "contact": contact / maxf(1.0, contact_count), "mass": mass,
		"variance": variance / float(mass),
		"angle": (center - core_point).angle()}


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
		draw_texture_rect_region(fragment_atlas, Rect2(fragment.draw_offset, size),
			fragment.atlas_region, Color(1.0, 1.0, 1.0, opacity))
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
