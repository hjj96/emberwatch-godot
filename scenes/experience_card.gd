extends Button
## Reusable reward card for the tower and upgrade inventories.
const UI = preload("res://scenes/ember_ui.gd")
const ART := {
	"turret":preload("res://assets/forge/1.webp"),
	"catapult":preload("res://assets/forge/2.webp"),
	"cannon":preload("res://assets/forge/3.webp"),
}
const NAMES := {"turret":"Баллиста", "catapult":"Катапульта", "cannon":"Пушка"}
const TRAIT := {"damage":"Урон", "rate":"Скорострельность", "range":"Дальность выстрела",
	"hero_damage":"Урон топора", "hero_rate":"Скорость ударов"}
const TONES := {"base":UI.GOLD, "damage":UI.DANGER, "rate":UI.MINT, "range":Color("#99d3ff"),
	"hero_damage":Color("#ffac72"), "hero_rate":Color("#c8b3ff")}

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
	kind = item.get("kind", "")
	stat = item.stat
	if stat == "base":
		title = NAMES[kind]
		art = ART[kind]
		if item.get("tower",0) > 3:
			title = track._forge.combat.rules.catalog[item.tower].name
			art = load("res://assets/forge/%d.webp" % item.tower)
		reward = "Одна карта орудия"
		detail = "F   Установка или улучшение"
	else:
		art = null
		title = TRAIT[stat]
		reward = "+%d%%" % item.percent
		detail = "Для любой башни"
		if track.HERO_CAPS.has(stat):
			detail = "Сразу  ·  Станет +%d%%" % (track.hero_bonuses[stat]+item.percent)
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

# One set of engraved symbols for the draft and the small field menu.
static func draw_boost(canvas: CanvasItem, stat: String, center: Vector2, width: float) -> void:
	var tone: Color = TONES[stat]
	var scale_factor := Vector2.ONE * (width / 144.0)
	var light := tone.lightened(.7)
	var dark := tone.darkened(.44)
	match stat:
		"hero_damage","hero_rate":
			# The hero's single-edged axe, with a longer trail for rapid strikes.
			canvas.draw_set_transform(center,0,scale_factor)
			for i in (3 if stat == "hero_rate" else 1):
				canvas.draw_arc(Vector2.ZERO,60+i*7,PI*1.03,PI*(1.60-.08*i),24,tone,4-i,true)
			canvas.draw_set_transform(center,PI*.21,scale_factor)
			canvas.draw_line(Vector2(0,-62),Vector2(0,68),UI.INK,21,true)
			canvas.draw_line(Vector2(0,-62),Vector2(0,68),dark,14,true)
			canvas.draw_line(Vector2(-4,-62),Vector2(-4,68),tone,4,true)
			for y in range(25,60,8):
				canvas.draw_line(Vector2(-7,y+3),Vector2(7,y-3),UI.GOLD,4,true)
			canvas.draw_circle(Vector2(0,67),8,UI.GOLD,true,-1,true)
			var edge := PackedVector2Array([Vector2(39,-62),Vector2(47,-43),Vector2(47,-24),Vector2(39,-4)])
			var blade := PackedVector2Array([Vector2(-19,-50),Vector2(6,-50)])
			blade.append_array(edge)
			blade.append_array(PackedVector2Array([Vector2(10,-23),Vector2(-19,-23)]))
			canvas.draw_colored_polygon(blade,dark)
			canvas.draw_colored_polygon(PackedVector2Array([Vector2(7,-37),edge[0],edge[1],edge[2],edge[3]]),tone)
			canvas.draw_polyline(edge,light,7,true)
			canvas.draw_circle(Vector2(0,-37),8,UI.GOLD,true,-1,true)
			canvas.draw_circle(Vector2(0,-37),4,UI.INK,true,-1,true)
		"damage":
			# Bevelled blade, brass guard and wrapped hilt.
			canvas.draw_set_transform(center, PI*.25, scale_factor)
			canvas.draw_line(Vector2(0,20),Vector2(0,62),UI.INK,21,true)
			canvas.draw_line(Vector2(0,20),Vector2(0,62),dark,13,true)
			for y in [36,44,52]:
				canvas.draw_line(Vector2(-6,y+3),Vector2(6,y-3),tone,3,true)
			canvas.draw_circle(Vector2(0,62),8,UI.GOLD,true,-1,true)
			var tip := Vector2(0,-72)
			var foot := Vector2(0,23)
			for side in [-1,1]:
				var shoulder := Vector2(side*16,-42)
				var end := Vector2(side*13,23)
				canvas.draw_colored_polygon(PackedVector2Array([tip,shoulder,end,foot]), light if side<0 else tone)
				canvas.draw_polyline(PackedVector2Array([tip,shoulder,end]),tone if side<0 else dark,4,true)
				canvas.draw_line(Vector2(side*28,-31),Vector2(side*25,1),tone,4,true)
			var guard := PackedVector2Array([Vector2(-36,13),Vector2(-21,23),Vector2(21,23),Vector2(36,13)])
			canvas.draw_polyline(guard,UI.INK,18,true)
			canvas.draw_polyline(guard,UI.GOLD,11,true)
			canvas.draw_circle(foot,12,dark,true,-1,true)
			canvas.draw_circle(foot,7,tone,true,-1,true)
		"rate":
			# A staggered volley of three bright arrowheads.
			for i in [-1,0,1]:
				var offset := Vector2(i*32,abs(i)*23).rotated(PI*.25)
				canvas.draw_set_transform(center + offset*scale_factor, PI*.25, scale_factor)
				var tip := Vector2(0,-68)
				var neck := Vector2(0,-29)
				canvas.draw_line(neck,Vector2(0,37),dark,12,true)
				canvas.draw_line(neck,Vector2(0,37),tone,6,true)
				for side in [-1,1]:
					var wing := Vector2(16*side,-20)
					canvas.draw_colored_polygon(PackedVector2Array([tip,wing,neck]),light if side<0 else tone)
					canvas.draw_line(Vector2(0,26),Vector2(10*side,37),UI.GOLD,5,true)
		"range":
			# A sight with four inward-pointing brass marks.
			canvas.draw_set_transform(center, 0, scale_factor)
			canvas.draw_circle(Vector2.ZERO,51,dark,false,13,true)
			canvas.draw_circle(Vector2.ZERO,53,tone,false,7,true)
			canvas.draw_circle(Vector2.ZERO,33,light,false,4,true)
			for dir in [Vector2.UP,Vector2.RIGHT,Vector2.DOWN,Vector2.LEFT]:
				canvas.draw_line(dir*26,dir*70,UI.INK,13,true)
				canvas.draw_line(dir*26,dir*70,UI.GOLD,7,true)
			canvas.draw_circle(Vector2.ZERO,14,tone,true,-1,true)
			canvas.draw_circle(Vector2.ZERO,7,light,true,-1,true)
	canvas.draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if stat.is_empty(): return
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
	if art:
		var bounds := Rect2(center-Vector2(101,101), Vector2(202,202))
		draw_texture_rect(art, Rect2(bounds.position+Vector2(0,6), bounds.size), false, Color(0,0,0,.4))
		draw_texture_rect(art, bounds, false)
	else:
		draw_boost(self, stat, center, 144)

	var category := "ОСНОВА БАШНИ" if stat=="base" else "УСИЛЕНИЕ"
	if stat.begins_with("hero_"): category = "ГЕРОЙ"
	_line(category, 25, 16, tone, UI.DISPLAY)
	for side in [-1,1]:
		var origin := Vector2(center.x+side*119,25)
		draw_line(origin,origin+Vector2(-side*24,0),Color(tone,.6),1.0)
		draw_colored_polygon(PackedVector2Array([origin+Vector2.UP*4,origin+Vector2.RIGHT*4,origin+Vector2.DOWN*4,origin+Vector2.LEFT*4]),tone)
	_line(title.to_upper(), 254, 27, UI.TEXT, UI.DISPLAY)
	_line(reward, 292, 20 if stat=="base" else 32, tone, UI.heading() if stat!="base" else null)
	_line(detail, 321, 17, UI.MUTED)
	var key := Rect2(24,349,size.x-48,38)
	draw_style_box(UI.box(tone if highlight else metal,edge,6),key)
	_line("%d    Выбрать" % (index+1), key.get_center().y, 17, UI.INK if highlight else UI.TEXT)
