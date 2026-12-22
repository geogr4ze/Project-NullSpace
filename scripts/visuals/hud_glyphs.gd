extends RefCounted

# Preserve the line-art silhouettes, but rasterize them to a finer pixel-art grid.
enum Kind { HEART, SHIELD, HEAT, ENERGY, MONEY, SCORE, BROKEN_SHIELD, PLAY, PAUSE, AUTOPLAY, SHOP, SETTINGS }

const DESIGN_SIZE: float = 24.0
const PIXEL_GRID_SIZE: int = 18
static var _masks: Dictionary = {}

## Draw a monochrome glyph as snapped pixel runs rather than antialiased vector strokes.
## The caller must be drawing on a valid CanvasItem; input and texture filtering stay unchanged.
static func draw_icon(canvas: CanvasItem, kind: int, origin: Vector2, side: float,
		tint: Color) -> void:
	if side <= 0.0:
		return
	var mask: PackedByteArray = icon_mask(kind)
	var pixel_size: float = side / PIXEL_GRID_SIZE
	for y: int in PIXEL_GRID_SIZE:
		var x: int = 0
		while x < PIXEL_GRID_SIZE:
			if mask[y * PIXEL_GRID_SIZE + x] == 0:
				x += 1
				continue
			var start: int = x
			while x < PIXEL_GRID_SIZE and mask[y * PIXEL_GRID_SIZE + x] != 0:
				x += 1
			var top_left: Vector2 = (origin + Vector2(start, y) * pixel_size).round()
			var bottom_right: Vector2 = (origin + Vector2(x, y + 1) * pixel_size).round()
			canvas.draw_rect(Rect2(top_left, bottom_right - top_left), tint)

## Return the cached binary 18-by-18 mask for the requested glyph kind.
## Rasterize once from the original paths; callers must treat the returned mask as read-only.
static func icon_mask(kind: int) -> PackedByteArray:
	if _masks.has(kind):
		return _masks[kind]
	var mask := PackedByteArray()
	mask.resize(PIXEL_GRID_SIZE * PIXEL_GRID_SIZE)
	mask.fill(0)
	match kind:
		Kind.HEART:
			_stroke(mask, [
				Vector2(12, 21), Vector2(4, 13), Vector2(2, 9), Vector2(3, 5),
				Vector2(6, 3), Vector2(9, 3), Vector2(12, 6), Vector2(15, 3),
				Vector2(18, 3), Vector2(21, 5), Vector2(22, 9), Vector2(20, 13),
				Vector2(12, 21)
			])
		Kind.SHIELD:
			_stroke(mask, [
				Vector2(12, 2), Vector2(21, 5), Vector2(21, 12), Vector2(18, 17),
				Vector2(12, 22), Vector2(6, 17), Vector2(3, 12), Vector2(3, 5),
				Vector2(12, 2)
			])
		Kind.BROKEN_SHIELD:
			# Two closed fragments retain the shield's tapered outline. Leave a wide
			# empty gap between the jagged edges and offset the right fragment down.
			_stroke(mask, [
				Vector2(8, 2), Vector2(2, 5), Vector2(2, 12), Vector2(5, 17),
				Vector2(8, 20), Vector2(9, 14), Vector2(5.5, 11), Vector2(9, 6),
				Vector2(8, 2)
			])
			_stroke(mask, [
				Vector2(15.5, 4), Vector2(22, 6), Vector2(22, 13), Vector2(19, 19),
				Vector2(14.5, 22), Vector2(17, 15), Vector2(14, 12), Vector2(17, 7),
				Vector2(15.5, 4)
			])
		Kind.HEAT:
			_stroke(mask, [
				Vector2(9, 15), Vector2(9, 5), Vector2(10, 3), Vector2(14, 3),
				Vector2(15, 5), Vector2(15, 15), Vector2(18, 18), Vector2(17, 21),
				Vector2(14, 23), Vector2(10, 23), Vector2(7, 21), Vector2(6, 18),
				Vector2(9, 15)
			])
			_stroke(mask,
				[Vector2(12, 8), Vector2(12, 19)])
		Kind.ENERGY:
			_stroke(mask, [
				Vector2(14, 2), Vector2(4, 14), Vector2(11, 14), Vector2(10, 22),
				Vector2(20, 10), Vector2(13, 10), Vector2(14, 2)
			])
		Kind.MONEY:
			_arc(mask, Vector2(12, 12), 9.5)
			_stroke(mask, [
				Vector2(16, 8), Vector2(9, 8), Vector2(8, 10), Vector2(9, 12),
				Vector2(15, 12), Vector2(16, 14), Vector2(15, 16), Vector2(8, 16)
			])
			_stroke(mask,
				[Vector2(12, 5), Vector2(12, 19)])
		Kind.SCORE:
			_stroke(mask, [
				Vector2(7, 3), Vector2(17, 3), Vector2(17, 11), Vector2(15, 14),
				Vector2(12, 16), Vector2(9, 14), Vector2(7, 11), Vector2(7, 3)
			])
			_stroke(mask, [
				Vector2(7, 5), Vector2(3, 5), Vector2(3, 9), Vector2(7, 11)
			])
			_stroke(mask, [
				Vector2(17, 5), Vector2(21, 5), Vector2(21, 9), Vector2(17, 11)
			])
			_stroke(mask,
				[Vector2(12, 16), Vector2(12, 21)])
			_stroke(mask,
				[Vector2(7, 21), Vector2(17, 21)])
		Kind.PLAY:
			_stroke(mask,
				[Vector2(7, 4), Vector2(20, 12), Vector2(7, 20), Vector2(7, 4)])
		Kind.PAUSE:
			for x: float in [8.0, 16.0]:
				_stroke(mask,
					[Vector2(x, 5), Vector2(x, 19)], 3.5)
		Kind.AUTOPLAY:
			for x: float in [3.0, 12.0]:
				_stroke(mask, [
					Vector2(x, 5), Vector2(x + 9, 12), Vector2(x, 19), Vector2(x, 5)
				])
		Kind.SETTINGS:
			_gear(mask)
		Kind.SHOP:
			_stroke(mask, [
				Vector2(4, 8), Vector2(20, 8), Vector2(21, 21), Vector2(3, 21),
				Vector2(4, 8)
			])
			_stroke(mask, [
				Vector2(8, 10), Vector2(8, 5), Vector2(10, 3), Vector2(14, 3),
				Vector2(16, 5), Vector2(16, 10)
			])

	_masks[kind] = mask
	return mask

## Draw a symmetric eight-tooth stepped gear with a transparent central hole.
## The authored binary cells share the same native 18-by-18 grid as the other HUD glyphs.
static func _gear(mask: PackedByteArray) -> void:
	var half: Array[String] = [
		".......####.......",
		".......####.......",
		"..##...####...##..",
		".####.######.####.",
		"..##############..",
		"...############...",
		"..#####....#####..",
		"######......######",
		"######......######"
	]
	for y: int in PIXEL_GRID_SIZE:
		var row: String = half[mini(y, PIXEL_GRID_SIZE - 1 - y)]
		for x: int in PIXEL_GRID_SIZE:
			if row[x] == "#":
				mask[y * PIXEL_GRID_SIZE + x] = 1


## Rasterize a polyline into the supplied binary mask using the original design coordinates.
## A pixel is filled if its center falls within the stroke radius of any segment.
static func _stroke(mask: PackedByteArray, points: PackedVector2Array,
		width: float = 1.8) -> void:
	var radius_squared: float = pow(width * 0.5, 2)
	for y: int in PIXEL_GRID_SIZE:
		for x: int in PIXEL_GRID_SIZE:
			var index: int = y * PIXEL_GRID_SIZE + x
			if mask[index] != 0:
				continue
			var center: Vector2 = _pixel_center(x, y)
			for segment: int in range(1, points.size()):
				var closest: Vector2 = Geometry2D.get_closest_point_to_segment(
					center, points[segment - 1], points[segment]
				)
				if center.distance_squared_to(closest) <= radius_squared:
					mask[index] = 1
					break

## Rasterize the circular coin outline into the supplied mask without fractional coverage.
static func _arc(mask: PackedByteArray, center: Vector2, radius: float) -> void:
	for y: int in PIXEL_GRID_SIZE:
		for x: int in PIXEL_GRID_SIZE:
			var distance: float = _pixel_center(x, y).distance_to(center)
			if absf(distance - radius) <= 0.9:
				mask[y * PIXEL_GRID_SIZE + x] = 1

## Convert a mask cell's integer coordinates to its center on the original design grid.
static func _pixel_center(x: int, y: int) -> Vector2:
	return (Vector2(x, y) + Vector2(0.5, 0.5)) * (DESIGN_SIZE / PIXEL_GRID_SIZE)
