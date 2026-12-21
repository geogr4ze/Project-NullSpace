extends RefCounted

# Shared top-right settings tab geometry; the sandbox reserves its full revealed height.
const GEAR_SIZE: float = 56.0
const GEAR_MARGIN: float = 20.0
const GEAR_GAP: float = 10.0
const HUD_REFERENCE_SIZE := Vector2(1400.0, 700.0)


## Return the responsive HUD scale shared by the top-right gear and sandbox panel.
static func hud_fit(viewport_size: Vector2) -> float:
	return clampf(minf(viewport_size.x / HUD_REFERENCE_SIZE.x,
		viewport_size.y / HUD_REFERENCE_SIZE.y), 0.01, 1.0)


## Return the top position of a sandbox panel with space for the revealed settings tab.
static func sandbox_top(fit: float) -> float:
	return (GEAR_MARGIN + GEAR_SIZE + GEAR_GAP) * fit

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
