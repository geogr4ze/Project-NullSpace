extends Node2D

const Pixels = preload("res://scripts/visuals/harvester_pixels.gd")
const RADIUS: float = 190.0
const GRID: float = 5.0
const ROWS: int = int(RADIUS * 2.0 / GRID)

## Return the forward shield width for a row of the shared raster, or zero outside it.
static func _row_width(index: int) -> float:
	if index < 0 or index >= ROWS:
		return 0.0
	return Pixels.row_width(RADIUS, -RADIUS + (float(index) + 0.5) * GRID, GRID)

## Return the exact stepped outer boundary used by the collision polygon and painted rows.
## Coalesce consecutive equal-width rows to avoid redundant collision vertices.
static func shield_points() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array([Vector2(0.0, -RADIUS)])
	var width: float = _row_width(0)
	points.append(Vector2(width, -RADIUS))
	for index: int in range(1, ROWS):
		var next_width: float = _row_width(index)
		if next_width == width:
			continue
		var y: float = -RADIUS + float(index) * GRID
		points.append(Vector2(width, y))
		points.append(Vector2(next_width, y))
		width = next_width
	points.append(Vector2(width, RADIUS))
	points.append(Vector2(0.0, RADIUS))
	return points

## Render the enlarged half-disc in hard pixel rows using the original tank shield colors.
## The painted boundary and physical collision polygon use identical row widths.
func _draw() -> void:
	for index: int in ROWS:
		var width: float = _row_width(index)
		var y: float = -RADIUS + float(index) * GRID
		var inner: float = maxf(0.0, minf(width, minf(
			_row_width(index - 1), _row_width(index + 1)
		)) - GRID)
		if inner > 0.0:
			draw_rect(Rect2(Vector2(0.0, y), Vector2(inner, GRID)),
				Color(Pixels.SHIELD_LIGHT, 0.30))
		draw_rect(Rect2(Vector2(inner, y), Vector2(width - inner, GRID)),
			Color(Pixels.SHIELD_DARK, 0.70))
