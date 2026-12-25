extends Control

const Motion = preload("res://scripts/visuals/health_bar_motion.gd")
const EMPTY := Color("#343943")
const PREVIEW := Color("#e2bc67")
const PURCHASED := Color("#499bff")

var fill_fraction: float = 0.0
var fill_target: float = 0.0
var fill_color: Color = PREVIEW
var color_target: Color = PREVIEW

## Initialize a tier from its visible state, then animate toward the requested state if needed.
## Owned tiers are blue; queued tiers are gold. Neither state changes gameplay.
func configure(owned: bool, queued: bool) -> void:
	fill_fraction = 1.0 if owned or queued else 0.0
	fill_color = PURCHASED if owned else PREVIEW
	set_target(owned, queued)
	queue_redraw()

## Retarget the fill without resetting its current position, including rapid plus/minus clicks.
func set_target(owned: bool, queued: bool) -> void:
	fill_target = 1.0 if owned or queued else 0.0
	color_target = PURCHASED if owned else PREVIEW
	set_process(true)

## Use exactly the health/shield bar response; stop processing when both properties settle.
func _process(delta: float) -> void:
	fill_fraction = Motion.advance(fill_fraction, fill_target, 1.0, delta)
	var blend: float = 1.0 - exp(-Motion.RESPONSE * maxf(delta, 0.0))
	fill_color = fill_color.lerp(color_target, blend)
	if fill_fraction == fill_target and fill_color.is_equal_approx(color_target):
		fill_color = color_target
		set_process(false)
	queue_redraw()

## Draw a stationary dark cell and a left-to-right fill with a sharp pixel-aligned edge.
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), EMPTY)
	var width: float = roundf(size.x * fill_fraction)
	if width > 0.0:
		draw_rect(Rect2(Vector2.ZERO, Vector2(width, size.y)), fill_color)
