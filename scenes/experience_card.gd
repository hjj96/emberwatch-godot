extends Button
## Reusable reward card for tower inventory and family bonuses.
const UI = preload("res://scenes/ember_ui.gd")
const ART := {
	"turret":preload("res://assets/forge/1.webp"),
	"catapult":preload("res://assets/forge/2.webp"),
	"cannon":preload("res://assets/forge/3.webp"),
}
const NAMES := {"turret":"Баллиста", "catapult":"Катапульта", "cannon":"Пушка"}
const TRAIT := {"damage":"Урон", "rate":"Скорострельность", "range":"Дальность выстрела"}
const TONES := {"base":UI.GOLD, "damage":UI.DANGER, "rate":UI.MINT, "range":Color("#99d3ff")}

var index: int
var highlight := false
var kind: String
var stat: String
var reward: String
var detail: String
var title: String
var art: Texture2D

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
	title = NAMES[kind]
	art = ART[kind]
	if stat == "base":
		if item.get("tower",0) > 3:
			title = track._forge.combat.rules.catalog[item.tower].name
			art = load("res://assets/forge/%d.webp" % item.tower)
		reward = "Одна карта орудия"
		detail = "F   Установка или слияние"
	else:
		var step: int = track.BONUS_PERCENT[stat]
		var current := roundi(track.multiplier(kind, stat) * 100.0)
		reward = "%s +%d%%" % [TRAIT[stat], step]
		detail = "%d%%   →   %d%%" % [current, current + step]
	accessibility_name = "%d. %s. %s. %s" % [index + 1, title, reward, detail]
	queue_redraw()

func select(active: bool) -> void:
	if highlight == active: return
	highlight = active
	queue_redraw()

func _line(value: String, y: float, px: int, ink: Color, font: Font = null) -> void:
	if not font: font = ThemeDB.fallback_font
	var width := size.x - 32
	while px > 14 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var baseline := roundf(y + (font.get_ascent(px) - font.get_descent(px)) * .5)
	draw_string(font, Vector2(16, baseline), value, HORIZONTAL_ALIGNMENT_CENTER, width, px, ink)

func _draw() -> void:
	if kind.is_empty(): return
	var tone: Color = TONES[stat]
	var center := Vector2(size.x * .5, 135)
	var card := Rect2(Vector2.ZERO, size)
	var edge := tone if highlight else UI.LINE.lerp(tone, .4)
	var metal := UI.RAISED if highlight else UI.PANEL
	draw_style_box(UI.box(Color("#050c1280"), Color(tone, .3 if highlight else .05), 15, 0, 0, 4), card.grow(5))
	draw_style_box(UI.box(metal, edge, 11, 0, 0, 3 if highlight else 2), card)
	draw_style_box(UI.box(UI.INK.lerp(metal, .4), Color(tone,.19), 7), Rect2(8, 226, size.x-16, size.y-234))
	# Etched compass on the steel backing. The transparent model extends past it.
	for ring in range(10, 0, -1):
		draw_circle(center, ring * 9.0, Color(tone,.035), true, -1, true)
	for radius in [83, 89]:
		draw_arc(center, radius, 0, TAU, 96, Color(tone,.34), 1.0, true)
	for i in 32:
		var d := Vector2.UP.rotated(i * TAU / 32.0)
		draw_line(center+d*86, center+d*(95 if i%4==0 else 89), Color(tone,.7), 1.6, true)
	var bounds := Rect2(center-Vector2(101,101), Vector2(202,202))
	draw_texture_rect(art, Rect2(bounds.position+Vector2(0,6), bounds.size), false, Color(0,0,0,.4))
	draw_texture_rect(art, bounds, false)

	_line("ОСНОВА БАШНИ" if stat=="base" else "УСИЛЕНИЕ", 25, 16, tone, UI.DISPLAY)
	for side in [-1,1]:
		var origin := Vector2(center.x+side*119,25)
		draw_line(origin,origin+Vector2(-side*24,0),Color(tone,.6),1.0)
		draw_colored_polygon(PackedVector2Array([origin+Vector2.UP*4,origin+Vector2.RIGHT*4,origin+Vector2.DOWN*4,origin+Vector2.LEFT*4]),tone)
	_line(title.to_upper(), 254, 27, UI.TEXT, UI.DISPLAY)
	_line(reward, 292, 20, tone)
	_line(detail, 321, 17, UI.MUTED)
	var key := Rect2(24,349,size.x-48,38)
	draw_style_box(UI.box(tone if highlight else metal,edge,6),key)
	_line("%d    Выбрать" % (index+1), key.get_center().y, 17, UI.INK if highlight else UI.TEXT)
