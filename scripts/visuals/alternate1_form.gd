extends Sprite2D

# The default artwork is a 57x57 pixel grid exported with 32x32 blocks per pixel.
const ART_GRID: Vector2i = Vector2i(57, 57)
const ART_PIXEL: int = 32
const CENTER_LEFT: int = 27
const CENTER_RIGHT: int = 30
const TUCK_PIXELS: int = 3

var normal_skin: AnimatedSprite2D

## Build a temporary compact version of the original default sprite in its native pixel grid.
## If the authored frame is unavailable or has a different grid, keep the normal sprite in use.
## The source animation, texture, ship collision and other weapon skins are never modified.
func configure(skin: AnimatedSprite2D) -> void:
	hide()
	normal_skin = skin
	var source: Texture2D = skin.sprite_frames.get_frame_texture(&"primary1", 0)
	if source == null:
		return
	var image: Image = source.get_image()
	if image == null or image.is_empty() or image.get_size() != ART_GRID * ART_PIXEL:
		return
	if image.is_compressed() and image.decompress() != OK:
		return
	image.convert(Image.FORMAT_RGBA8)
	image.resize(ART_GRID.x, ART_GRID.y, Image.INTERPOLATE_NEAREST)
	texture = ImageTexture.create_from_image(tucked_image(image))
	position = skin.position
	scale = skin.scale * float(ART_PIXEL)
	centered = skin.centered
	offset = skin.offset / float(ART_PIXEL)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

## Return a compact copy of a 57x57 RGBA8 default-frame image without modifying the source.
## Translate the two arms horizontally by three art pixels. Overlay the untouched center last
## so the overlapping inner support struts cannot obscure the main body or muzzle.
static func tucked_image(source: Image) -> Image:
	var compact: Image = Image.create(ART_GRID.x, ART_GRID.y, false, Image.FORMAT_RGBA8)
	var left: Rect2i = Rect2i(0, 0, CENTER_LEFT, ART_GRID.y)
	var right: Rect2i = Rect2i(CENTER_RIGHT, 0, ART_GRID.x - CENTER_RIGHT, ART_GRID.y)
	var center: Rect2i = Rect2i(CENTER_LEFT, 0, CENTER_RIGHT - CENTER_LEFT, ART_GRID.y)
	compact.blend_rect(source, left, Vector2i(TUCK_PIXELS, 0))
	compact.blend_rect(source, right, Vector2i(CENTER_RIGHT - TUCK_PIXELS, 0))
	compact.blend_rect(source, center, center.position)
	return compact

## Switch between the temporary tucked sprite and the normal animated skin.
## Calling repeatedly is safe; an unavailable compact texture leaves the normal skin untouched.
func set_tucked(enabled: bool) -> void:
	if texture == null or not is_instance_valid(normal_skin):
		return
	if enabled:
		normal_skin.hide()
		show()
	elif visible:
		hide()
		normal_skin.show()
