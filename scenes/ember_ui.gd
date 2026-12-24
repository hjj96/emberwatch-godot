extends RefCounted
## Shared palette and typography for the menus, in-world hints and HUD.
const INK := Color("#101b24")
const PANEL := Color("#172b35")
const RAISED := Color("#223e47")
const LINE := Color("#425b60")
const GOLD := Color("#ffcb77")
const TEXT := Color("#fff2d8")
const MUTED := Color("#b9cccb")
const MINT := Color("#72dcc2")
const DANGER := Color("#ff8d72")
# Shared bounds for the permanent combat panels in the 1440 × 810 canvas.
const EDGE := 16
const TOOLS_WIDTH := 286
const RIBBON_WIDTH := 744
const GAUGE_SIZE := Vector2(RIBBON_WIDTH, 34)
const GAUGE_BOTTOM := 12
const DISPLAY: Font = preload("res://assets/ember-hewn.ttf")

# The carved typeface has only a subset of punctuation. Preserve readable
# timers and fractional amounts even when the OS offers no fallback font.
static var _heading: FontVariation

static func heading() -> Font:
	if not _heading:
		_heading = FontVariation.new()
		_heading.base_font = DISPLAY
		_heading.fallbacks = [ThemeDB.fallback_font]
	return _heading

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

static func button(control: Button, primary := false, px := 17, compact := false) -> void:
	var pad := 4 if compact else 6
	control.custom_minimum_size.y = 32 if compact else 42
	control.add_theme_font_size_override("font_size", px)
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	control.add_theme_stylebox_override("normal", box(GOLD if primary else Color(INK,.95), GOLD if primary else LINE, 7, 12, pad))
	control.add_theme_stylebox_override("hover", box(GOLD.lightened(.18) if primary else RAISED, GOLD, 7, 12, pad))
	control.add_theme_stylebox_override("pressed", box(GOLD.darkened(.13) if primary else PANEL, MINT, 7, 12, pad))
	control.add_theme_stylebox_override("focus", box(Color.TRANSPARENT, MINT, 7, 0, 0, 2))
	control.add_theme_color_override("font_color", INK if primary else TEXT)
	control.add_theme_color_override("font_hover_color", INK if primary else GOLD)
	control.add_theme_color_override("font_pressed_color", INK if primary else MINT)
	control.add_theme_color_override("font_focus_color", INK if primary else TEXT)

static func field_button(control: Button, right: int, width: int) -> void:
	button(control, false, 14, true)
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	control.offset_top = 14
	control.offset_bottom = 46
	control.offset_left = -right - width
	control.offset_right = -right

static func form(count: int, one: String, few: String, many: String) -> String:
	var n := absi(count)
	if n%100 in [11,12,13,14]: return many
	if n%10 == 1: return one
	return few if n%10 in [2,3,4] else many

static func coins(amount: float) -> String:
	var value := ("%.1f" % amount).trim_suffix(".0").replace(".", ",")
	var unit := "монеты" if amount != floorf(amount) else form(int(amount), "монета", "монеты", "монет")
	return value + " " + unit

static func seconds(count: int) -> String:
	return "%d %s" % [count, form(count, "секунда", "секунды", "секунд")]
