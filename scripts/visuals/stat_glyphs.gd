extends RefCounted

# Each metric uses a native seven-by-seven pixel silhouette; nearest filtering preserves the grid.
const PATTERNS: Dictionary = {
	"Damage dealt": ["...#...", "..###..", ".#####.", "#######", ".#####.", "..###..", "...#..."],
	"Damage taken": ["##...##", "#.#.#.#", "..###..", "...#...", "..###..", "#.#.#.#", "##...##"],
	"Hull healed": [".##.##.", "#######", "###.###", "##...##", ".##.##.", "..###..", "...#..."],
	"Shield recovered": ["#######", "#.....#", "#..#..#", "#.###.#", ".#.#.#.", "..#.#..", "...#..."],
	"Enemies defeated": [".#####.", "##.#.##", "#..#..#", "#######", ".#.#.#.", "..###..", "..#.#.."],
	"Default shots": ["..##...", "..###..", "..###..", "..###..", "..###..", "..###..", "..###.."],
	"Shockwave shots": ["#.....#", ".#...#.", "..#.#..", "...#...", "..#.#..", ".#...#.", "#.....#"],
	"Laser shots": [".....##", "....##.", "...##..", "..##...", ".##....", "##.....", "#......"],
	"Dashes used": ["#..#...", ".#..#..", "..#..#.", "...#..#", "..#..#.", ".#..#..", "#..#..."],
	"Stun pulses used": ["...#...", ".#.#.#.", "..###..", "#######", "..###..", ".#.#.#.", "...#..."],
	"Gravity wells used": [".#####.", "##...#.", "#.###.#", "#.#.#.#", "#.###.#", ".#...##", ".#####."],
	"Dash kills": ["##.....", ".##....", "..##..#", "...####", "..##..#", ".##....", "##....."],
	"Stunned kills": ["..###..", ".#.#.#.", "#..#..#", "#######", "#..#..#", ".#.#.#.", "..###.."],
	"Gravity well kills": ["..###..", ".#...#.", "#.###.#", "#.#.#.#", "#.###.#", ".#...#.", "..###.."],
	"Enhanced kills": ["...#...", "..###..", ".#####.", "###.###", "..###..", ".#.#.#.", "#..#..#"],
	"Credits earned": [".#####.", "#..#..#", "#.###.#", "#..#..#", "#.###.#", "#..#..#", ".#####."],
	"Credits spent": ["#######", "#..#..#", "#..#..#", "#.###.#", "#..#..#", "..###..", "...#..."],
	"Energy collected": ["...#...", "..##...", ".###...", "######.", "...###.", "...##..", "...#..."],
	"Energy consumed": ["..###..", ".#...#.", "##...##", "##.#.##", "##...##", ".#...#.", "..###.."],
	"Kill bonus score": ["...#...", "..###..", "#######", ".#####.", "..###..", ".#...#.", "#.....#"],
	"Wave bonus score": ["......#", ".....##", "....###", "...###.", "..###..", ".###...", "###...."],
	"Flawless waves": ["######.", "#....#.", "#...#..", "#..#...", "#.#....", "##.....", "#......"],
	"Best kill streak": ["...#...", "..###..", "..###..", ".#####.", ".#####.", "#######", ".#####."],
}
static var _cache: Dictionary = {}

## Build and cache a monochrome pixel icon for a known metric, with no filtering or external assets.
static func texture(key: String) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var art: Array = PATTERNS.get(key, PATTERNS["Damage dealt"])
	var image: Image = Image.create(7, 7, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y: int in 7:
		for x: int in 7:
			if art[y][x] == "#":
				image.set_pixel(x, y, Color.WHITE)
	var glyph: ImageTexture = ImageTexture.create_from_image(image)
	_cache[key] = glyph
	return glyph
