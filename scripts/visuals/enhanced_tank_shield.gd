extends Node2D

const Pixels = preload("res://scripts/visuals/harvester_pixels.gd")
const RADIUS: float = 190.0
const FORWARD_RADIUS: float = 150.0
const GRID: float = 5.0
const BAND: float = 25.0
const ROWS: int = int(RADIUS * 2.0 / GRID)
const HALF_ROWS: int = int(ROWS / 2.0)
# Each symmetric reveal stage has the same geometry for every enhanced tank.
static var cached_polygons: Dictionary[int, PackedVector2Array] = {}
var revealed_half_rows: int = 0

## Return the stepped forward width of a half-ellipse row at the given inward inset.
## Rows outside the inset ellipse return zero. All edges use the same five-pixel grid.
static func _row_width(index: int, inset: float = 0.0) -> float:
	if index < 0 or index >= ROWS:
		return 0.0
	var y: float = -RADIUS + (float(index) + 0.5) * GRID
	var height: float = RADIUS - inset
	var depth: float = FORWARD_RADIUS - inset
	if absf(y) >= height or depth <= 0.0:
		return 0.0
	var width: float = depth * sqrt(maxf(0.0, 1.0 - pow(y / height, 2.0)))
	return floorf(width / GRID) * GRID


## Return one stepped boundary along the given nonempty half-open range of row indices.
## Coalesce equal-width rows. Ends lie on their actual widths, never on the hull center.
static func _edge(inset: float, first: int, last: int) -> PackedVector2Array:
	var start_y: float = -RADIUS + float(first) * GRID
	var end_y: float = -RADIUS + float(last) * GRID
	var width: float = _row_width(first, inset)
	var points: PackedVector2Array = PackedVector2Array([Vector2(width, start_y)])
	for index: int in range(first + 1, last):
		var next_width: float = _row_width(index, inset)
		if next_width == width:
			continue
		var y: float = -RADIUS + float(index) * GRID
		points.append(Vector2(width, y))
		points.append(Vector2(next_width, y))
		width = next_width
	points.append(Vector2(width, end_y))
	return points


## Return the symmetric number of revealed rows per side for a clamped animation fraction.
## The forward midpoint appears at full radius first; more rows extend to both arc ends.
static func reveal_rows(progress: float) -> int:
	return ceili(smoothstep(0.0, 1.0, clampf(progress, 0.0, 1.0)) * HALF_ROWS)


## Return the exact hollow stepped arc polygon for the supplied symmetric reveal stage.
## Zero rows returns an empty polygon. Cache the finite stages across all tanks.
static func points_for_rows(half_rows: int) -> PackedVector2Array:
	var count: int = clampi(half_rows, 0, HALF_ROWS)
	if count == 0:
		return PackedVector2Array()
	if cached_polygons.has(count):
		return cached_polygons[count]
	var first: int = HALF_ROWS - count
	var last: int = HALF_ROWS + count
	var points: PackedVector2Array = _edge(0.0, first, last)
	var inner: PackedVector2Array = _edge(BAND, first, last)
	inner.reverse()
	points.append_array(inner)
	cached_polygons[count] = points
	return points


## Return the full-sized shield polygon, including both outer tips.
static func shield_points() -> PackedVector2Array:
	return points_for_rows(HALF_ROWS)


## Set the symmetric reveal stage; return true only when the raster geometry changes.
## No scaling is applied, and the same integer stage selects the collision polygon.
func set_reveal_progress(progress: float) -> bool:
	var next_rows: int = reveal_rows(progress)
	if next_rows == revealed_half_rows:
		return false
	revealed_half_rows = next_rows
	visible = next_rows > 0
	queue_redraw()
	return true


## Draw only the revealed rows at their final coordinates. Use the original tank's
## dark purple rim and pale lavender fill, fading inward to an empty, transparent center.
func _draw() -> void:
	for index: int in range(HALF_ROWS - revealed_half_rows, HALF_ROWS + revealed_half_rows):
		var y: float = -RADIUS + float(index) * GRID
		for band_index: int in int(BAND / GRID):
			var inset: float = float(band_index) * GRID
			var outer: float = _row_width(index, inset)
			var inner: float = _row_width(index, inset + GRID)
			if outer <= inner:
				continue
			var fraction: float = float(band_index) / (BAND / GRID - 1.0)
			var tone: Color = Pixels.SHIELD_DARK if band_index == 0 else Pixels.SHIELD_LIGHT
			var opacity: float = 0.45 if band_index == 0 else lerpf(0.38, 0.05, fraction)
			draw_rect(Rect2(Vector2(inner, y), Vector2(outer - inner, GRID)),
				Color(tone, opacity))
