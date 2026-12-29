extends RefCounted
## Shared palette and typography for the menus, in-world hints and HUD.
const LANG = preload("res://scenes/language.gd")
const INK := Color("#0d1621")
const PANEL := Color("#172838")
const RAISED := Color("#2c475c")
const LINE := Color("#a37b4e")
const GOLD := Color("#ffd381")
const TEXT := Color("#fff5dc")
const MUTED := Color("#b7cbdb")
const MINT := Color("#91ebd5")
const DANGER := Color("#ff927b")
const OAK = preload("res://assets/oak/oak-panel.svg")
const WOOD = preload("res://assets/oak/oak-button.svg")
const HONEY = preload("res://assets/oak/honey-button.svg")
const KNOB = preload("res://assets/oak/brass-knob.svg")
const HELM = preload("res://assets/oak/watch-helm.svg")
const BODY_FONT = preload("res://assets/oak/FiraSans-Medium.ttf")
const TITLE_FONT = preload("res://assets/oak/Podkova.ttf")
# Shared bounds for the permanent combat panels in the 1440 × 810 canvas.
const EDGE := 16
const SHORTCUT_WIDTH := 202
const RIBBON_WIDTH := 584
const GAUGE_SIZE := Vector2(RIBBON_WIDTH, 34)
const GAUGE_BOTTOM := 12
const DISPLAY: Font = preload("res://assets/ember-hewn.ttf")

# Ember Hewn remains the logo. Podkova carries Cyrillic and lowercase titles.
static var _heading: FontVariation
static var _bars := {}

static func heading() -> Font:
	if not _heading:
		_heading = FontVariation.new()
		_heading.base_font = TITLE_FONT
		_heading.variation_opentype = {0x77676874: 800} # wght
		_heading.fallbacks = [BODY_FONT, ThemeDB.fallback_font]
	return _heading

static func body() -> Font:
	return BODY_FONT

# Slice once at the corner joins. Only the centre field stretches.
static func _slice(art: Texture2D, cut: int, x: int, y: int, tint := Color.WHITE) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = art
	style.modulate_color = tint
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_texture_margin(side, cut)
		style.set_content_margin(side, x if side == SIDE_LEFT or side == SIDE_RIGHT else y)
	return style

static func oak_box(x := 0, y := 0) -> StyleBoxTexture:
	return _slice(OAK, 25, x, y)

static func plank(canvas: CanvasItem, rect: Rect2, radius := 8.0, hardware := true, muted := false) -> void:
	var cap := clampi(roundi(radius * 2.65), 12, 24) if hardware else 12
	var key := (cap if hardware else 0) + (32 if muted else 0)
	if not _bars.has(key):
		var tint := Color("#998fa0ef") if muted else (Color.WHITE if hardware else Color("#fafbff"))
		_bars[key] = _slice(OAK if hardware else WOOD, cap, 0, 0, tint)
	canvas.draw_style_box(_bars[key], rect)

static func box(fill: Color, stroke: Color, radius := 8, x := 0, y := 0, weight := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = stroke
	style.set_border_width_all(weight)
	style.set_corner_radius_all(radius)
	style.content_margin_left = x
	style.content_margin_right = x
	style.content_margin_top = y
	style.content_margin_bottom = y
	return style

static func face(primary := false, x := 12, y := 5, tint := Color.WHITE) -> StyleBoxTexture:
	return _slice(HONEY if primary else WOOD, 12, x, y, tint)

static func button(control: Button, primary := false, px := 17, compact := false, danger := false) -> void:
	var pad := 4 if compact else 6
	control.custom_minimum_size.y = 32 if compact else 42
	control.add_theme_font_override("font", heading() if px >= 18 else body())
	control.add_theme_font_size_override("font_size", px)
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var paint := Color("#bc4442") if danger else Color.WHITE
	var bright := primary or danger
	var text := INK if primary else TEXT
	control.add_theme_stylebox_override("normal", face(bright, 12, pad, paint))
	control.add_theme_stylebox_override("hover", face(bright, 12, pad, paint * Color(1.14, 1.14, 1.14)))
	control.add_theme_stylebox_override("pressed", face(bright, 12, pad, paint.darkened(.17)))
	control.add_theme_stylebox_override("disabled", face(false, 12, pad, Color("#927b6b")))
	control.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, MINT, 8, 0, 0, 2))
	control.add_theme_color_override("font_color", text)
	control.add_theme_color_override("font_hover_color", INK if primary else MINT)
	control.add_theme_color_override("font_pressed_color", INK if primary else TEXT)
	control.add_theme_color_override("font_focus_color", text)
	control.add_theme_color_override("font_disabled_color", MUTED.darkened(.18))
	if not primary:
		control.add_theme_constant_override("outline_size", 3)
		control.add_theme_color_override("font_outline_color", Color("#050e16ba"))

static func slider(control: HSlider) -> void:
	control.add_theme_stylebox_override("slider", box(Color("#080f1a"), LINE, 5, 0, 5))
	for key in ["grabber_area", "grabber_area_highlight"]:
		control.add_theme_stylebox_override(key, box(GOLD, Color("#ca893f"), 5, 0, 5))
	for key in ["grabber", "grabber_highlight"]:
		control.add_theme_icon_override(key, KNOB)

# Inlaid divider, shared by the title, results, settings and pause panels.
static func divider(canvas: CanvasItem, center: Vector2, span: float, tint := GOLD) -> void:
	for side in [-1,1]:
		var dir: Vector2 = Vector2.RIGHT*side
		canvas.draw_line(center+dir*12,center+dir*span,Color(tint,.56),1.0,true)
		canvas.draw_line(center+dir*15+Vector2.DOWN*3,center+dir*span*.55+Vector2.DOWN*3,Color(tint,.18),1.0,true)
		for offset in [10.,span]:
			var p: Vector2 = center+dir*offset
			canvas.draw_colored_polygon(PackedVector2Array([p+Vector2.UP*2,p+dir*3,p+Vector2.DOWN*2,p-dir*3]),tint)
	var jewel := PackedVector2Array([center+Vector2.UP*5,center+Vector2.RIGHT*4,center+Vector2.DOWN*5,center+Vector2.LEFT*4])
	canvas.draw_colored_polygon(jewel,tint)
	canvas.draw_circle(center,1.65,INK,true,-1,true)

static func form(count: int, one: String, few: String, many: String) -> String:
	var n := absi(count)
	if LANG.current == "en": return one if n == 1 else many
	if n%100 in [11,12,13,14]: return many
	if n%10 == 1: return one
	return few if n%10 in [2,3,4] else many

static func seconds(count: int) -> String:
	return "%d %s" % [count, form(count, LANG.t("секунда"), LANG.t("секунды"), LANG.t("секунд"))]
