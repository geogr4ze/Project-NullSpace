extends Node2D

# Preserve the scale of the original 1700 px-wide artwork rather than stretching it.
const ART: Texture2D = preload("res://assets/background/space_background.png")
const ART_SCALE: float = 1700.0 / 3150.0
const TILE_SIZE := Vector2(1700.0, 1020.0)
const ORIGIN := Vector2(0.0, -60.0)
const SPACE := Color8(9, 6, 25)
const COLUMNS: int = 10
const ROWS: int = 8
# Regions of the original artwork, including every distinct star and single-pixel light.
# Reposition these exact pixels in continuation tiles and the alternate opening field.
const STARS: Array[Rect2] = [
	Rect2(154, 854, 35, 63), Rect2(189, 1624, 7, 7), Rect2(259, 1309, 7, 7),
	Rect2(308, 644, 7, 7), Rect2(336, 882, 7, 7), Rect2(371, 1099, 7, 7),
	Rect2(399, 1715, 21, 35), Rect2(518, 504, 21, 21), Rect2(525, 266, 49, 77),
	Rect2(539, 889, 7, 7), Rect2(609, 1477, 21, 35), Rect2(658, 1295, 7, 7),
	Rect2(672, 721, 7, 7), Rect2(714, 504, 7, 7), Rect2(721, 1792, 7, 7),
	Rect2(847, 1568, 7, 7), Rect2(854, 896, 21, 35), Rect2(896, 1064, 7, 7),
	Rect2(945, 112, 7, 7), Rect2(945, 364, 7, 7), Rect2(959, 770, 7, 7),
	Rect2(1001, 567, 7, 7), Rect2(1029, 1680, 7, 7), Rect2(1043, 980, 35, 49),
	Rect2(1071, 1029, 21, 35), Rect2(1071, 1316, 7, 7), Rect2(1092, 714, 35, 49),
	Rect2(1204, 273, 35, 63), Rect2(1260, 1533, 7, 7), Rect2(1267, 805, 7, 7),
	Rect2(1358, 1260, 21, 49), Rect2(1372, 658, 7, 7), Rect2(1372, 1029, 7, 7),
	Rect2(1421, 476, 7, 7), Rect2(1428, 1183, 49, 77), Rect2(1470, 1652, 21, 35),
	Rect2(1491, 1239, 7, 14), Rect2(1533, 98, 21, 35), Rect2(1540, 875, 35, 49),
	Rect2(1617, 651, 7, 7), Rect2(1624, 1491, 7, 7), Rect2(1687, 1848, 7, 7),
	Rect2(1729, 777, 7, 7), Rect2(1743, 413, 21, 28), Rect2(1785, 980, 7, 7),
	Rect2(1827, 357, 7, 7), Rect2(1911, 693, 7, 7), Rect2(1918, 1302, 7, 7),
	Rect2(1925, 1519, 21, 35), Rect2(1939, 1057, 21, 35), Rect2(2030, 385, 49, 91),
	Rect2(2093, 938, 7, 7), Rect2(2100, 595, 7, 7), Rect2(2135, 105, 7, 7),
	Rect2(2156, 287, 7, 7), Rect2(2205, 1155, 7, 7), Rect2(2310, 1659, 7, 7),
	Rect2(2345, 539, 7, 7), Rect2(2380, 686, 21, 35), Rect2(2394, 1806, 7, 7),
	Rect2(2443, 1050, 7, 7), Rect2(2457, 833, 7, 7), Rect2(2457, 1491, 7, 7),
	Rect2(2478, 147, 7, 7), Rect2(2478, 385, 7, 7), Rect2(2485, 1281, 7, 7),
	Rect2(2653, 1582, 7, 7), Rect2(2667, 637, 7, 7), Rect2(2702, 1141, 21, 35),
	Rect2(2709, 1631, 7, 7), Rect2(2723, 245, 35, 63), Rect2(2758, 462, 7, 7),
	Rect2(2800, 861, 35, 63), Rect2(2870, 1274, 63, 91), Rect2(2912, 1820, 7, 7),
	Rect2(2919, 98, 7, 14), Rect2(3024, 448, 7, 7), Rect2(3059, 1078, 7, 7),
	Rect2(3080, 791, 7, 7), Rect2(3108, 1596, 7, 7),
]

var alternate_field: bool = false
var scroll_offset: Vector2 = Vector2.ZERO
var parallax_offset: Vector2 = Vector2.ZERO
var tile_cache: Dictionary = {}

## Render with the same pixel filtering at every arena size and redraw when the viewport expands.
func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	get_viewport().size_changed.connect(queue_redraw)
	queue_redraw()

## Set an isolated cinematic view. Alternate fields rearrange the original star art.
## Gameplay and menu scenes leave the defaults intact and use the original central tile.
func set_view(alternate: bool, scroll: Vector2, parallax: Vector2 = Vector2.ZERO) -> void:
	alternate_field = alternate
	scroll_offset = scroll
	parallax_offset = parallax
	queue_redraw()

## Return the unscaled tile footprint in logical viewport pixels, including camera scroll.
func tile_rect(tile: Vector2i, offset: Vector2) -> Rect2:
	return Rect2(ORIGIN + Vector2(tile) * TILE_SIZE + offset, TILE_SIZE)

## Return all tile coordinates intersecting the viewport for an arbitrary signed scroll offset.
func visible_tiles(view: Rect2, offset: Vector2) -> Array[Vector2i]:
	var start: Vector2i = Vector2i(((view.position - ORIGIN - offset) / TILE_SIZE).floor())
	var end: Vector2i = Vector2i(((view.end - ORIGIN - offset) / TILE_SIZE).ceil())
	var tiles: Array[Vector2i] = []
	for y: int in range(start.y, end.y):
		for x: int in range(start.x, end.x):
			tiles.append(Vector2i(x, y))
	return tiles

## Cache a seeded permutation of all 80 original stars in jittered cells.
## The base-image tile is never regenerated in gameplay; every extension uses a new arrangement.
func _tile_stars(tile: Vector2i, alternate: bool) -> Array:
	var key := Vector3i(tile.x, tile.y, int(alternate))
	if tile_cache.has(key):
		return tile_cache[key]
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(key) ^ 0x23FEAC
	var order: Array[int] = []
	for index: int in STARS.size():
		order.append(index)
	for index: int in range(order.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var old: int = order[index]
		order[index] = order[other]
		order[other] = old
	var cell: Vector2 = TILE_SIZE / Vector2(COLUMNS, ROWS)
	var stars: Array = []
	for index: int in order.size():
		var source: Rect2 = STARS[order[index]]
		var origin: Vector2 = Vector2(index % COLUMNS, floori(float(index) / COLUMNS)) * cell
		var point: Vector2 = origin + cell * Vector2(rng.randf_range(0.16, 0.84),
			rng.randf_range(0.18, 0.82))
		stars.append([source, point])
	tile_cache[key] = stars
	return stars

## Draw a generated tile's original star stamps at their unchanged uniform scale.
## Split the small and bright stars into layers only for the opening cinematic.
func _draw_tile(tile: Vector2i, offset: Vector2, layer: int) -> void:
	var origin: Vector2 = tile_rect(tile, offset).position
	for star: Array in _tile_stars(tile, alternate_field):
		var source: Rect2 = star[0]
		var near: bool = source.size.x > 14.0
		if layer >= 0 and int(near) != layer:
			continue
		var dimensions: Vector2 = source.size * ART_SCALE
		var center: Vector2 = origin + star[1]
		draw_texture_rect_region(ART, Rect2((center - dimensions * 0.5).round(), dimensions),
			source)

## Cover the viewport without stretching or cropping stars to a new scale.
## Only the original tile uses the unchanged source image; additional tiles extend it seamlessly.
func _draw() -> void:
	var view: Rect2 = get_viewport_rect()
	draw_rect(view, SPACE)
	for tile: Vector2i in visible_tiles(view, scroll_offset):
		if not alternate_field and tile == Vector2i.ZERO:
			draw_texture_rect(ART, tile_rect(tile, scroll_offset), false)
		else:
			_draw_tile(tile, scroll_offset, 0 if alternate_field else -1)
	if alternate_field:
		var near_offset: Vector2 = scroll_offset + parallax_offset
		for tile: Vector2i in visible_tiles(view, near_offset):
			_draw_tile(tile, near_offset, 1)
