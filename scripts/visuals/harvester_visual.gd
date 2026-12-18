extends Node2D

# Hand-authored mirrored pixel rows based on the approved Relay concept.
# Each half-row runs from the center spine outwards; "." is transparent.
const PIXEL: float = 3.0
const HULL_ROWS: Array[String] = [
	"p", "vp", "Vvp", "gVv", "gGV", "kgG", "kkg", "vkg",
	"YVvp", "WVvp", "vVpk", "pkk", "vkg", "Vkg", "Vkg", "pkkg",
	"vkkgG", "pkkgGg", "vkkgGgk", "kkkgGggk", "kkkkGggkkg",
	"kkkkGggkkGg", "kkkkGggkkgGp", "kkkkGggkkgGvp", "kkkgGggkkgG.vp",
	"kkgGggkkkG...vp", "kgGggkkkG.....vp", "gGggkkkG.......vp",
	"gGgkkkG.........vp", "gGgkkG...........Y", "gGgkG",
	"gGgG", "gGg", "kg", "v", "p"
]
const PALETTE: Dictionary = {
	"k": Color("#101014"), "g": Color("#44434a"), "G": Color("#89858f"),
	"p": Color("#6909e8"), "v": Color("#9d49fa"), "V": Color("#c69afa"),
	"Y": Color("#f5ef42"), "W": Color("#efddff")
}
var fill_count: int = 0
var current_state: int = 0
var state_time: float = 0.0

## Update the artwork from the AI state; preserve the shared enemy damage flash.
func update_art(cells: int, state: int, elapsed: float, flash: Color) -> void:
	fill_count = clampi(cells, 0, 3)
	current_state = state
	state_time = elapsed
	self_modulate = flash
	queue_redraw()

## Draw one integral pixel in the upright sprite coordinate system.
func _pixel(x: int, y: int, color: Color) -> void:
	draw_rect(Rect2(Vector2(x, y) * PIXEL, Vector2.ONE * PIXEL), color)

## Draw a gray-framed energy chamber, lit blue only when it contains a pickup.
func _cell(center_x: int, top: int, filled: bool) -> void:
	draw_rect(Rect2(Vector2(center_x - 2, top) * PIXEL, Vector2(5, 7) * PIXEL),
		PALETTE["g"])
	draw_rect(Rect2(Vector2(center_x - 1, top + 1) * PIXEL, Vector2(3, 5) * PIXEL),
		Color("#0985fa") if filled else Color("#252833"))
	if filled:
		_pixel(center_x - 1, top + 2, Color("#d6efff"))
		_pixel(center_x + 1, top + 4, Color("#61c8ff"))

## Draw the short forward prongs with state-dependent opening, closing and purple pulse.
func _prong(side: int) -> void:
	var offset: int = 2 if current_state == 1 else (0 if current_state == 2 else 1)
	var tip: Color = PALETTE["v"]
	if current_state == 3:
		tip = Color("#7725ff").lerp(Color("#eed5ff"),
			0.5 + 0.5 * sin(state_time * 14.0))
	for step: int in range(7):
		var x: int = side * (4 + offset + floori(float(step) / 3.0))
		var y: int = -8 + step
		_pixel(x, y, tip)
		_pixel(x - side, y + 1, PALETTE["G"])
		if step > 2:
			_pixel(x - side * 2, y + 1, PALETTE["k"])

## Draw the original pixel sprite above its collision hull, facing the parent's +X axis.
## Offset the pixel centers by half a cell so the mirrored hull spine lies exactly on y = 0.
func _draw() -> void:
	draw_set_transform(Vector2(0.0, -PIXEL * 0.5), PI * 0.5)
	for row: int in HULL_ROWS.size():
		var half: String = HULL_ROWS[row]
		for x: int in half.length():
			var key: String = half[x]
			if not PALETTE.has(key):
				continue
			_pixel(x, row - 18, PALETTE[key])
			if x != 0:
				_pixel(-x, row - 18, PALETTE[key])
	_prong(-1)
	_prong(1)
	_cell(-5, 1, fill_count >= 1)
	_cell(5, 1, fill_count >= 2)
	_cell(0, 9, fill_count >= 3)
