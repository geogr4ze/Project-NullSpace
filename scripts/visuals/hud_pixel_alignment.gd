extends RefCounted

## Return the smallest local-to-display scale, including fractional viewport stretching.
static func display_scale(transform: Transform2D) -> float:
	var scale: Vector2 = transform.get_scale().abs()
	return maxf(0.001, minf(scale.x, scale.y))

## Return at least two logical pixels and target 1.5 display pixels at usable window sizes.
## Cap at eight logical pixels so tiny or headless windows cannot consume the content area.
static func border_width(transform: Transform2D) -> int:
	return clampi(ceili(1.5 / display_scale(transform)), 2, 8)

## Snap a stationary point to physical pixels without changing its coordinate system.
static func snap_point(point: Vector2, transform: Transform2D) -> Vector2:
	return transform.affine_inverse() * (transform * point).round()

## Snap both edges of an axis-aligned stationary rectangle to display pixels.
static func snap_rect(rect: Rect2, transform: Transform2D) -> Rect2:
	var start: Vector2 = snap_point(rect.position, transform)
	var end: Vector2 = snap_point(rect.end, transform)
	return Rect2(start, end - start)
