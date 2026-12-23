extends Node

const LoadingScreen = preload("res://scripts/visuals/loading_screen.gd")
const LoadingQuotes = preload("res://scripts/visuals/loading_quotes.gd")
const PixelAlignment = preload("res://scripts/visuals/hud_pixel_alignment.gd")

var failures: int = 0

## Start after the root window and autoloads have initialized.
func _ready() -> void:
	_run.call_deferred()

## Exercise the quote deck, centered responsive layout, truthful progress and typed text.
func _run() -> void:
	var quotes: LoadingQuotes = LoadingQuotes.new()
	var last: String = ""
	for cycle: int in range(3):
		var seen: Dictionary = {}
		for index: int in LoadingQuotes.QUOTES.size():
			var quote: String = quotes.next_quote()
			_check(quote != last and not seen.has(quote), "Quotes do not repeat within a rotation")
			seen[quote] = true
			last = quote
		_check(seen.has("One shall stand. One shall fall. Honour to the end."),
			"Every rotation contains the unattributed personal quote")
	var screen: LoadingScreen = LoadingScreen.new()
	add_child(screen)
	screen.begin(true, 3, 11, false, last)
	screen.set_process(false)
	_check(screen.labels[1].visible and screen.labels[2].visible
		and screen.targets[1].contains("03") and screen.targets[1].contains("11"),
		"Campaign shows actual selected slot and saved wave")
	screen._process(0.05)
	_check(screen.labels[0].text.ends_with("_") and screen.typed[0] > 0
		and screen.typed[0] < screen.targets[0].length() and screen.typed[1] == 0,
		"Title types first with a blinking underscore")
	screen.set_progress(0.7)
	screen._process(0.01)
	_check(screen.fraction > 0.0 and screen.fraction < 0.7,
		"Bar smoothly approaches real progress instead of snapping")
	screen.set_progress(0.2)
	_check(is_equal_approx(screen.target_fraction, 0.7), "Progress never goes backwards")
	screen._process(2.0)
	_check(not screen.ready_to_enter(), "Text completion alone cannot enter an unloaded scene")
	screen.mark_ready()
	_check(screen.targets[2].contains("saved ship"), "Status reports the actual next step")
	for index: int in range(60):
		screen._process(0.05)
	_check(screen.ready_to_enter() and screen.percentage.text == "100%",
		"Completed resource load and typed text release the entrance")
	_check(screen.labels[3].text.trim_suffix("_") == last, "Complete quote stays visible")
	screen.dismiss()
	screen.begin(false, 0, 1, true, last)
	screen.set_process(false)
	_check(not screen.labels[1].visible and not screen.labels[2].visible,
		"Sandbox has no save metadata or operation text")
	_check(screen.targets[1].is_empty() and screen.targets[2].is_empty(),
		"No campaign data leaks into sandbox text")
	var window: Window = get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for dimensions: Vector2i in [Vector2i(1700, 900), Vector2i(1280, 720),
			Vector2i(640, 360), Vector2i(700, 900)]:
		window.size = dimensions
		await get_tree().process_frame
		await get_tree().process_frame
		var bounds: Rect2 = (
			screen.frame.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, screen.frame.size))
		_check(bounds.get_center().is_equal_approx(Vector2(dimensions) * 0.5)
			and Rect2(Vector2.ZERO, Vector2(dimensions)).encloses(bounds),
			"Complete loading block is centered and fits %s" % dimensions)
		var transform: Transform2D = (
			window.get_final_transform() * screen.gauge.get_global_transform_with_canvas())
		var border: int = PixelAlignment.border_width(transform)
		var font: Font = screen.percentage.get_theme_font("font")
		var height: float = font.get_height(25) + 2.0 * 3.0
		_check(height <= screen.gauge.size.y - 2.0 * border,
			"Bold percentage and outline remain inside the progress gauge")
		for label: Label in screen.labels:
			_check(label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER,
				"Every text line remains center aligned")
	screen.free()
	print("Loading screen checks complete; failures: %d" % failures)
	get_tree().quit(0 if failures == 0 else 1)

## Record a descriptive failure and continue checking independent assertions.
func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: " + message)
