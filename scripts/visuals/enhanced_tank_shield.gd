extends Node2D

const Pixels = preload("res://scripts/visuals/harvester_pixels.gd")
const RADIUS: float = 190.0
const FORWARD_RADIUS: float = 150.0
const GRID: float = 5.0
const BAND: float = 25.0
const ROWS: int = int(RADIUS * 2.0 / GRID)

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

## Return a stepped half-ellipse boundary from its top to bottom along the forward edge.
## Coalesce equal-width rows so the collision polygon need not contain redundant vertices.
static func _edge(inset: float) -> PackedVector2Array:
	var first: int = roundi(inset / GRID)
	var last: int = ROWS - first
	var start_y: float = -RADIUS + float(first) * GRID
	var end_y: float = -RADIUS + float(last) * GRID
	var width: float = _row_width(first, inset)
	var points: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, start_y), Vector2(width, start_y)
	])
	for index: int in range(first + 1, last):
		var next_width: float = _row_width(index, inset)
		if next_width == width:
			continue
		var y: float = -RADIUS + float(index) * GRID
		points.append(Vector2(width, y))
		points.append(Vector2(next_width, y))
		width = next_width
	points.append(Vector2(width, end_y))
	points.append(Vector2(0.0, end_y))
	return points

## Return the open-backed, hollow stepped arc polygon. The transparent interior is
## excluded from the physical shield; the outer and inner boundaries match the raster.
static func shield_points() -> PackedVector2Array:
	var points: PackedVector2Array = _edge(0.0)
	var inner: PackedVector2Array = _edge(BAND)
	inner.reverse()
	points.append_array(inner)
	return points

## Return the eased, uniform deployment scale at a clamped progress fraction.
static func deployment_scale(progress: float) -> float:
	return smoothstep(0.0, 1.0, clampf(progress, 0.0, 1.0))

## Draw an open pixel gradient arc, without any filled interior. Successive inset
## bands fade inward; the collision uses the same outermost and innermost edges.
func _draw() -> void:
	for index: int in ROWS:
		var y: float = -RADIUS + float(index) * GRID
		for band_index: int in int(BAND / GRID):
			var inset: float = float(band_index) * GRID
			var outer: float = _row_width(index, inset)
			var inner: float = _row_width(index, inset + GRID)
			if outer <= inner:
				continue
			var fraction: float = float(band_index) / (BAND / GRID - 1.0)
			var tone: Color = Pixels.SHIELD_DARK.lerp(Pixels.SHIELD_LIGHT, fraction)
			var opacity: float = lerpf(0.90, 0.08, fraction)
			draw_rect(Rect2(Vector2(inner, y), Vector2(outer - inner, GRID)),
				Color(tone, opacity))
