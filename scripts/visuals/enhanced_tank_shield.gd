extends Node2D

const RADIUS: float = 145.0

## Return the same forward half-disc vertices used by the temporary shield collider.
static func shield_points() -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for step: int in range(25):
		var angle: float = -PI * 0.5 + PI * float(step) / 24.0
		points.append(Vector2.from_angle(angle) * RADIUS)
	return points

## Render the expanded purple forward shield with collision-matched shape.
func _draw() -> void:
	var points: PackedVector2Array = shield_points()
	draw_colored_polygon(points, Color(0.66, 0.38, 0.96, 0.22))
	draw_polyline(points, Color(0.72, 0.45, 1.0, 0.85), 2.5)
