extends RefCounted

# Each metric uses a native seven-by-seven pixel silhouette; nearest filtering preserves the grid.
const PATTERNS: Dictionary = {
	"damage_dealt": ["...#...", "..###..", ".#####.", "#######", ".#####.", "..###..", "...#..."],
	"damage_taken": ["##...##", "#.#.#.#", "..###..", "...#...", "..###..", "#.#.#.#", "##...##"],
	"hull_healed": [".##.##.", "#######", "###.###", "##...##", ".##.##.", "..###..", "...#..."],
	"shield_recovered": ["#######", "#.....#", "#..#..#", "#.###.#", ".#.#.#.", "..#.#..", "...#..."],
	"enemies_defeated": [".#####.", "##.#.##", "#..#..#", "#######", ".#.#.#.", "..###..", "..#.#.."],
	"primary1_shots": ["..##...", "..###..", "..###..", "..###..", "..###..", "..###..", "..###.."],
	"primary2_shots": ["#.....#", ".#...#.", "..#.#..", "...#...", "..#.#..", ".#...#.", "#.....#"],
	"primary3_shots": [".....##", "....##.", "...##..", "..##...", ".##....", "##.....", "#......"],
	"alternate1_used": ["#..#...", ".#..#..", "..#..#.", "...#..#", "..#..#.", ".#..#..", "#..#..."],
	"alternate2_used": ["...#...", ".#.#.#.", "..###..", "#######", "..###..", ".#.#.#.", "...#..."],
	"alternate3_used": [".#####.", "##...#.", "#.###.#", "#.#.#.#", "#.###.#", ".#...##", ".#####."],
	"alternate1_kills": ["##.....", ".##....", "..##..#", "...####", "..##..#", ".##....", "##....."],
	"alternate2_kills": ["..###..", ".#.#.#.", "#..#..#", "#######", "#..#..#", ".#.#.#.", "..###.."],
	"alternate3_kills": ["..###..", ".#...#.", "#.###.#", "#.#.#.#", "#.###.#", ".#...#.", "..###.."],
	"enhanced_kills": ["...#...", "..###..", ".#####.", "###.###", "..###..", ".#.#.#.", "#..#..#"],
	"credits_earned": [".#####.", "#..#..#", "#.###.#", "#..#..#", "#.###.#", "#..#..#", ".#####."],
	"credits_spent": ["#######", "#..#..#", "#..#..#", "#.###.#", "#..#..#", "..###..", "...#..."],
	"energy_collected": ["...#...", "..##...", ".###...", "######.", "...###.", "...##..", "...#..."],
	"energy_consumed": ["..###..", ".#...#.", "##...##", "##.#.##", "##...##", ".#...#.", "..###.."],
	"kill_bonus_score": ["...#...", "..###..", "#######", ".#####.", "..###..", ".#...#.", "#.....#"],
	"wave_bonus_score": ["......#", ".....##", "....###", "...###.", "..###..", ".###...", "###...."],
	"flawless_waves": ["######.", "#....#.", "#...#..", "#..#...", "#.#....", "##.....", "#......"],
	"best_kill_streak": ["...#...", "..###..", "..###..", ".#####.", ".#####.", "#######", ".#####."],
}
static var _cache: Dictionary = {}

## Build and cache a monochrome pixel icon for a known metric, with no filtering or external assets.
static func texture(key: String) -> ImageTexture:
	if _cache.has(key):
		return _cache[key]
	var art: Array = PATTERNS.get(key, PATTERNS["damage_dealt"])
	var image: Image = Image.create(7, 7, false, Image.FORMAT_RGBA8)
	image.fill(Color.TRANSPARENT)
	for y: int in 7:
		for x: int in 7:
			if art[y][x] == "#":
				image.set_pixel(x, y, Color.WHITE)
	var glyph: ImageTexture = ImageTexture.create_from_image(image)
	_cache[key] = glyph
	return glyph
