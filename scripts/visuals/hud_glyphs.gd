extends RefCounted

# Shared line-art glyphs use a 24-unit design grid, rendered at the actual HUD size.
enum Kind { HEART, SHIELD, HEAT, ENERGY, MONEY, SCORE, BROKEN_SHIELD, PLAY, PAUSE, AUTOPLAY, SHOP }

## Draw an antialiased monochrome glyph inside a square at origin with the given side length.
## The caller must be drawing on a valid CanvasItem; no texture or input state is changed.
static func draw_icon(canvas: CanvasItem, kind: int, origin: Vector2, side: float,
		tint: Color) -> void:
	var scale_factor: float = side / 24.0
	match kind:
		Kind.HEART:
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(12, 21), Vector2(4, 13), Vector2(2, 9), Vector2(3, 5),
				Vector2(6, 3), Vector2(9, 3), Vector2(12, 6), Vector2(15, 3),
				Vector2(18, 3), Vector2(21, 5), Vector2(22, 9), Vector2(20, 13),
				Vector2(12, 21)
			])
		Kind.SHIELD:
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(12, 2), Vector2(21, 5), Vector2(21, 12), Vector2(18, 17),
				Vector2(12, 22), Vector2(6, 17), Vector2(3, 12), Vector2(3, 5),
				Vector2(12, 2)
			])
		Kind.BROKEN_SHIELD:
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(10, 3), Vector2(3, 5), Vector2(3, 12), Vector2(6, 17),
				Vector2(10, 20), Vector2(13, 15), Vector2(8, 12), Vector2(12, 7)
			])
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(14, 3), Vector2(21, 5), Vector2(21, 12), Vector2(18, 17),
				Vector2(14, 21), Vector2(17, 14), Vector2(12, 11), Vector2(16, 6)
			])
		Kind.HEAT:
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(9, 15), Vector2(9, 5), Vector2(10, 3), Vector2(14, 3),
				Vector2(15, 5), Vector2(15, 15), Vector2(18, 18), Vector2(17, 21),
				Vector2(14, 23), Vector2(10, 23), Vector2(7, 21), Vector2(6, 18),
				Vector2(9, 15)
			])
			_stroke(canvas, origin, scale_factor, tint,
				[Vector2(12, 8), Vector2(12, 19)])
		Kind.ENERGY:
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(14, 2), Vector2(4, 14), Vector2(11, 14), Vector2(10, 22),
				Vector2(20, 10), Vector2(13, 10), Vector2(14, 2)
			])
		Kind.MONEY:
			_arc(canvas, origin, scale_factor, tint, Vector2(12, 12), 9.5)
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(16, 8), Vector2(9, 8), Vector2(8, 10), Vector2(9, 12),
				Vector2(15, 12), Vector2(16, 14), Vector2(15, 16), Vector2(8, 16)
			])
			_stroke(canvas, origin, scale_factor, tint,
				[Vector2(12, 5), Vector2(12, 19)])
		Kind.SCORE:
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(7, 3), Vector2(17, 3), Vector2(17, 11), Vector2(15, 14),
				Vector2(12, 16), Vector2(9, 14), Vector2(7, 11), Vector2(7, 3)
			])
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(7, 5), Vector2(3, 5), Vector2(3, 9), Vector2(7, 11)
			])
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(17, 5), Vector2(21, 5), Vector2(21, 9), Vector2(17, 11)
			])
			_stroke(canvas, origin, scale_factor, tint,
				[Vector2(12, 16), Vector2(12, 21)])
			_stroke(canvas, origin, scale_factor, tint,
				[Vector2(7, 21), Vector2(17, 21)])
		Kind.PLAY:
			_stroke(canvas, origin, scale_factor, tint,
				[Vector2(7, 4), Vector2(20, 12), Vector2(7, 20), Vector2(7, 4)])
		Kind.PAUSE:
			for x: float in [8.0, 16.0]:
				_stroke(canvas, origin, scale_factor, tint,
					[Vector2(x, 5), Vector2(x, 19)], 3.5)
		Kind.AUTOPLAY:
			for x: float in [3.0, 12.0]:
				_stroke(canvas, origin, scale_factor, tint, [
					Vector2(x, 5), Vector2(x + 9, 12), Vector2(x, 19), Vector2(x, 5)
				])
		Kind.SHOP:
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(4, 8), Vector2(20, 8), Vector2(21, 21), Vector2(3, 21),
				Vector2(4, 8)
			])
			_stroke(canvas, origin, scale_factor, tint, [
				Vector2(8, 10), Vector2(8, 5), Vector2(10, 3), Vector2(14, 3),
				Vector2(16, 5), Vector2(16, 10)
			])

## Scale a grid-space path and draw a smooth stroke with the supplied width and colour.
static func _stroke(canvas: CanvasItem, origin: Vector2, scale_factor: float,
		tint: Color, points: PackedVector2Array, width: float = 1.8) -> void:
	var path := PackedVector2Array()
	for point: Vector2 in points:
		path.append(origin + point * scale_factor)
	canvas.draw_polyline(path, tint, width * scale_factor, true)

## Draw an antialiased circle around a scaled grid-space center.
static func _arc(canvas: CanvasItem, origin: Vector2, scale_factor: float, tint: Color,
		center: Vector2, radius: float) -> void:
	canvas.draw_arc(origin + center * scale_factor, radius * scale_factor,
		0.0, TAU, 48, tint, 1.8 * scale_factor, true)
