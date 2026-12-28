extends RefCounted

# (side inset, sum of perpendicular edge distances) in logical pixels.
# Certified against every authored opaque hull frame and every rotation, including
# the Harvester's prong states and visual shake. See tests/check_enemy_hull_visibility.py.
const LIMITS: Array[Vector2i] = [
	Vector2i(9, 59),
	Vector2i(13, 78),
	Vector2i(6, 60),
	Vector2i(10, 115),
	Vector2i(9, 114),
	Vector2i(19, 115),
	Vector2i(19, 91),
	Vector2i(24, 212)
]
const CORNER_NORMALS: Array[Vector2] = [
	Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)
]


## Return a corner bevel measured inward from the side-inset arena for a valid enemy type.
## Cap it for extreme viewport sizes where the normal polygon would not fit.
static func bevel(enemy_type: int, arena: Rect2) -> float:
	var limit: Vector2i = LIMITS[enemy_type]
	return minf(float(limit.y - 2 * limit.x), minf(arena.size.x, arena.size.y) * 0.5)


## Return the inward plane threshold for one corner of the side-inset arena.
## The unnormalized inward normal has components of +/-1; points above the plane are safe.
static func _corner_threshold(arena: Rect2, normal: Vector2, inset: float) -> float:
	var corner: Vector2 = Vector2(
		arena.position.x if normal.x > 0.0 else arena.end.x,
		arena.position.y if normal.y > 0.0 else arena.end.y
	)
	return corner.dot(normal) + inset


## Project a point onto the beveled corners, after rectangular side constraints.
## If previous was outside (spawn/resize), allow entry without teleporting or moving farther out.
static func constrain_corners(
		point: Vector2, previous: Vector2, arena: Rect2, inset: float
) -> Vector2:
	for normal: Vector2 in CORNER_NORMALS:
		var limit: float = minf(_corner_threshold(arena, normal, inset), previous.dot(normal))
		var deficit: float = limit - point.dot(normal)
		if deficit > 0.0:
			point += normal * (deficit * 0.5)
	return point


## Return a target inside the 50%-visible hull polygon, including its four beveled corners.
static func clamp_goal(point: Vector2, arena: Rect2, inset: float) -> Vector2:
	return constrain_corners(point.clamp(arena.position, arena.end),
		arena.get_center(), arena, inset)


## Return the permitted fraction of a straight displacement before it hits a hull boundary.
## Supports existing offscreen positions during resize without allowing additional outward travel.
static func recoil_fraction(
		start: Vector2, displacement: Vector2, arena: Rect2, inset: float
) -> float:
	var target: Vector2 = start + displacement
	var bounded: Vector2 = target.clamp(arena.position.min(start), arena.end.max(start))
	var fraction: float = 1.0
	for axis: int in 2:
		if bounded[axis] != target[axis] and not is_zero_approx(displacement[axis]):
			fraction = minf(fraction, (bounded[axis] - start[axis]) / displacement[axis])
	for normal: Vector2 in CORNER_NORMALS:
		var travel: float = displacement.dot(normal)
		if travel >= 0.0:
			continue
		var projection: float = start.dot(normal)
		var limit: float = minf(_corner_threshold(arena, normal, inset), projection)
		if target.dot(normal) < limit:
			fraction = minf(fraction, (limit - projection) / travel)
	return clampf(fraction, 0.0, 1.0)
