extends Button
## One reusable reward card. The three illustrations are the actual forge bases.
const FACE: Font = preload("res://assets/ember-hewn.ttf")
const ART := {
	"turret":preload("res://assets/forge/1.webp"),
	"catapult":preload("res://assets/forge/2.webp"),
	"cannon":preload("res://assets/forge/3.webp"),
}
const NAMES := {"turret":"Баллиста", "catapult":"Катапульта", "cannon":"Пушка"}
const BUILD_KEYS := {"turret":"4", "catapult":"6", "cannon":"7"}
const TRAIT := {"damage":"Урон", "rate":"Скорострельность", "range":"Дальность"}
const INK := Color("#fff1d5")
const TONES := {"base":Color("#ffd28a"), "damage":Color("#ff966e"), "rate":Color("#73e5ce"), "range":Color("#90c5ff")}

var index: int
var highlight := false
var kind: String
var stat: String
var reward: String
var detail: String

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "pressed", "hover", "disabled", "hover_pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())

func configure(slot: int, track: Node) -> void:
	index = slot
	var item: Dictionary = track.choices[slot]
	kind = item.kind
	stat = item.stat
	if stat == "base":
		reward = "Бесплатная установка" if track.arcade else "+1 на верстак"
		detail = "%s · Поставить   /   F4 · Верстак" % BUILD_KEYS[kind] if track.arcade else "Установи через F4"
	else:
		var step: int = track.BONUS_PERCENT[stat]
		var current := roundi(track.multiplier(kind, stat) * 100.0)
		reward = "%s +%d%%" % [TRAIT[stat], step]
		detail = "%d%%   →   %d%%" % [current, current + step]
	accessibility_name = "%d. %s. %s. %s" % [index + 1, NAMES[kind], reward, detail]
	queue_redraw()

func select(active: bool) -> void:
	if highlight == active: return
	highlight = active
	queue_redraw()

func _line(value: String, y: float, px: int, ink: Color, font: Font = null) -> void:
	if not font: font = ThemeDB.fallback_font
	draw_string(font, Vector2(0, y), value, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, ink)

func _panel(rect: Rect2, fill: Color, edge: Color, width: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_corner_radius_all(13)
	draw_style_box(box, rect)

func _draw() -> void:
	if kind.is_empty(): return
	var tone: Color = TONES[stat]
	var dark := Color("#14121d")
	var center := Vector2(size.x * .5, 139)
	var card := Rect2(Vector2.ZERO, size)
	var edge := tone if highlight else tone.darkened(.37)
	_panel(card.grow(5), Color("#080810c4"), Color(tone, .22 if highlight else .05), 4)
	_panel(card, dark.lerp(tone, .125 if highlight else .05), edge, 3 if highlight else 2)
	_panel(card.grow(-8), Color.TRANSPARENT, Color(tone,.23), 1)
	# A graduated halo and etched sights frame the transparent render.
	for ring in range(10, 0, -1):
		draw_circle(center, ring * 9.0, Color(tone,.033), true, -1, true)
	for radius in [83, 89]:
		draw_arc(center, radius, 0, TAU, 96, Color(tone,.27), 1.0, true)
	for i in 32:
		var d := Vector2.UP.rotated(i * TAU / 32.0)
		draw_line(center+d*86, center+d*(94 if i%4==0 else 89), Color(tone,.6), 1.6, true)
	var art: Texture2D = ART[kind]
	var bounds := Rect2(center-Vector2(101,101), Vector2(202,202))
	draw_texture_rect(art, Rect2(bounds.position+Vector2(0,6), bounds.size), false, Color(0,0,0,.4))
	draw_texture_rect(art, bounds, false)
	_line("БАЗОВАЯ БАШНЯ" if stat=="base" else "УСИЛЕНИЕ", 34, 16, tone, FACE)
	_line(NAMES[kind].to_upper(), 264, 28, INK, FACE)
	for sign_x in [-1,1]:
		var origin := Vector2(center.x, 280)
		draw_line(origin+Vector2(sign_x*9,0),origin+Vector2(sign_x*99,0),Color(tone,.5),1.0)
	draw_colored_polygon(PackedVector2Array([Vector2(center.x,275), Vector2(center.x+5,280), Vector2(center.x,285), Vector2(center.x-5,280)]),tone)
	_line(reward, 313, 19 if stat=="rate" else 22, tone)
	_line(detail, 342, 17, Color("#dfd9d4"))
	var key := Rect2(center.x-25,360,50,31)
	_panel(key, tone if highlight else dark, edge, 1)
	_line(str(index+1), 382, 19, dark if highlight else INK, FACE)
