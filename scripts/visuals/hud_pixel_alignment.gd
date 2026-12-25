extends RefCounted

# Shared responsive HUD and pixel geometry.
const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const GEAR_SIZE: float = 56.0
const GEAR_MARGIN: float = 20.0
const HUD_REFERENCE_SIZE := Vector2(1400.0, 700.0)


## Return the responsive HUD scale shared by the top-right gear and sandbox panel.
static func hud_fit(viewport_size: Vector2) -> float:
	return clampf(minf(viewport_size.x / HUD_REFERENCE_SIZE.x,
		viewport_size.y / HUD_REFERENCE_SIZE.y), 0.01, 1.0)


## Return the smallest local-to-display scale, including fractional viewport stretching.
static func display_scale(transform: Transform2D) -> float:
	var scale: Vector2 = transform.get_scale().abs()
	return maxf(0.001, minf(scale.x, scale.y))

## Return at least three logical pixels and target three display pixels at usable sizes.
## Cap at six logical pixels so tiny or headless windows cannot consume the content area.
static func border_width(transform: Transform2D) -> int:
	return clampi(ceili(UITheme.BORDER / display_scale(transform)), UITheme.BORDER, UITheme.MAX_BORDER)

## Snap a stationary point to physical pixels without changing its coordinate system.
static func snap_point(point: Vector2, transform: Transform2D) -> Vector2:
	return transform.affine_inverse() * (transform * point).round()

## Snap both edges of an axis-aligned stationary rectangle to display pixels.
static func snap_rect(rect: Rect2, transform: Transform2D) -> Rect2:
	var start: Vector2 = snap_point(rect.position, transform)
	var end: Vector2 = snap_point(rect.end, transform)
	return Rect2(start, end - start)
