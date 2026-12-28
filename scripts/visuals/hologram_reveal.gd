extends RefCounted

const UITheme = preload("res://scripts/visuals/ui_theme.gd")
const SECONDS: float = 0.20
const BLUE := Color("#499bff")

## Attach a fixed-size panel to a clipped frame with an input-transparent scanning edge.
## Return the clip and line to the caller; its layout and transition remain authoritative.
static func attach(frame: Control, panel: Control) -> Dictionary:
	var clip: Control = Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(clip)
	clip.add_child(panel)
	var line: ColorRect = ColorRect.new()
	line.color = BLUE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(line)
	return {"clip": clip, "line": line}

## Fit and center the fixed logical frame without resizing or stretching the actual contents.
static func center(frame: Control, viewport_size: Vector2, logical_size: Vector2) -> void:
	var available: Vector2 = (viewport_size - Vector2(30, 30)).max(Vector2.ONE)
	var fit: float = minf(1.0, minf(available.x / logical_size.x, available.y / logical_size.y))
	frame.size = logical_size
	frame.scale = Vector2.ONE * fit
	frame.position = (viewport_size - logical_size * fit) * 0.5

## Scan a thin energy edge down the panel, clipping rather than scaling its contents.
## Fade the contents in and draw subtle scanlines only during the transition.
static func apply_clip(clip: Control, panel: Control, line: ColorRect,
		logical_size: Vector2, fraction: float, border: float = UITheme.BORDER) -> void:
	var progress: float = clampf(fraction, 0.0, 1.0)
	var height: float = maxf(border, logical_size.y * progress)
	clip.size = Vector2(logical_size.x, height)
	panel.modulate.a = lerpf(0.28, 1.0, smoothstep(0.0, 0.85, progress))
	line.size = Vector2(logical_size.x, border)
	line.position = Vector2(0.0, height - border)
	line.visible = progress < 1.0
	line.color = BLUE.lerp(Color("#b5e0ff"), 0.5)
	if not line.has_meta("hologram_scan"):
		line.set_meta("hologram_scan", true)
		line.draw.connect(_draw_scan.bind(line))
	line.queue_redraw()

## Draw a short translucent glow and horizontal scanlines above the current bright edge.
## Graphics are transient and never consume clicks or modify the underlying UI.
static func _draw_scan(line: ColorRect) -> void:
	var width: float = line.size.x
	var revealed: float = line.position.y
	for offset: int in range(1, mini(4, floori(revealed / 4.0)) + 1):
		line.draw_rect(Rect2(0.0, -4.0 * offset, width, 4.0),
			Color(0.29, 0.61, 1.0, 0.16 / offset))
	for offset: int in range(24, int(revealed), 24):
		line.draw_rect(Rect2(0.0, -offset, width, 1.0), Color(0.29, 0.61, 1.0, 0.055))

## Animate a reveal using the standard timing and easing, including while the tree is paused
## when the owning canvas has PROCESS_MODE_ALWAYS.
static func animate(owner: Node, setter: Callable, start: float, finish: float,
		sound: bool = true) -> Tween:
	if sound and not is_equal_approx(start, finish):
		InterfaceAudio.play_cue(&"open" if finish > start else &"close")
	var easing: Tween.EaseType = Tween.EASE_OUT if finish > start else Tween.EASE_IN
	var tween: Tween = owner.create_tween().set_trans(Tween.TRANS_QUART).set_ease(easing)
	tween.tween_method(setter, start, finish, SECONDS)
	return tween
