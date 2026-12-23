extends RefCounted

const BORDER: int = 3
const MAX_BORDER: int = 6
const TEXT_GAP: int = 4
const SPACING: int = 12
const FONT = preload("res://assets/fonts/SpaceGrotesk-VariableFont_wght.ttf")
const INK := Color("#101318")
const PANEL := Color("#1c2129")
const FRAME := Color("#747b86")
const BLUE := Color("#499bff")
const TEXT := Color("#e9edf3")
const MUTED := Color("#aeb8c5")

## Construct square-edged surfaces with at least four logical pixels between text and border.
## Padding arguments include the border; callers can request larger panel margins.
static func surface(fill: Color, outline: Color, border: int = BORDER,
		padding: float = 10.0) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = outline
	style.set_border_width_all(border)
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, maxf(padding, border + TEXT_GAP))
	return style

## Build an independent UI theme so adaptive borders never mutate other menus.
## Font size is chosen for the panel's existing density; HUD numbers retain their own styling.
static func build(font_size: int = 22, border: int = BORDER,
		padding: float = 10.0, panel_padding: float = 18.0) -> Theme:
	var theme: Theme = Theme.new()
	theme.default_font = FONT
	theme.default_font_size = font_size
	theme.set_constant("separation", "HBoxContainer", SPACING)
	theme.set_constant("separation", "VBoxContainer", SPACING)
	theme.set_color("font_color", "Label", TEXT)
	theme.set_stylebox("panel", "PanelContainer", surface(INK, BLUE, border, panel_padding))
	for kind: String in ["Button", "OptionButton"]:
		theme.set_color("font_color", kind, TEXT)
		theme.set_color("font_disabled_color", kind, MUTED)
		theme.set_stylebox("normal", kind, surface(PANEL, FRAME, border, padding))
		theme.set_stylebox("hover", kind, surface(Color("#253747"), BLUE, border, padding))
		theme.set_stylebox("pressed", kind, surface(Color("#20394c"), BLUE, border, padding))
		theme.set_stylebox("disabled", kind, surface(INK, FRAME, border, padding))
		theme.set_stylebox("focus", kind, surface(Color.TRANSPARENT, BLUE, border, padding))
	theme.set_stylebox("normal", "LineEdit", surface(INK, FRAME, border, padding))
	theme.set_stylebox("focus", "LineEdit", surface(Color.TRANSPARENT, BLUE, border, padding))
	theme.set_stylebox("panel", "PopupMenu", surface(INK, FRAME, border, padding))
	theme.set_stylebox("hover", "PopupMenu", surface(PANEL, BLUE, border, padding))
	theme.set_constant("v_separation", "PopupMenu", TEXT_GAP * 2)
	theme.set_constant("h_separation", "OptionButton", SPACING)
	return theme
