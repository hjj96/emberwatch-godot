extends Button
## Reusable reward card for the tower and upgrade inventories.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const ART := {
	"turret":preload("res://assets/forge/1.webp"),
	"catapult":preload("res://assets/forge/2.webp"),
	"cannon":preload("res://assets/forge/3.webp"),
}
const NAMES := {"turret":"Баллиста", "catapult":"Катапульта", "cannon":"Пушка"}
const TRAIT := {"damage":"Урон", "rate":"Скорострельность", "range":"Дальность выстрела"}
const TONES := {"base":UI.GOLD, "damage":UI.DANGER, "rate":UI.MINT, "range":Color("#aedfc6")}

var highlight := false
var slot_number := 0
var kind: String
var stat: String
var reward: String
var title: String
var art: Texture2D

func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "pressed", "hover", "disabled", "hover_pressed", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())

func configure(slot: int, track: Node) -> void:
	slot_number = slot + 1
	var item: Dictionary = track.choices[slot]
	kind = item.get("kind", "")
	stat = item.stat
	if stat == "base":
		title = LANG.t(NAMES[kind])
		art = ART[kind]
		if item.get("tower",0) > 3:
			title = track._forge.combat.rules.catalog[item.tower].name
			art = load("res://assets/forge/%d.webp" % item.tower)
		reward = LANG.t("Одна карта орудия")
	else:
		art = null
		title = LANG.t(TRAIT[stat])
		reward = "+%d%%" % item.percent
	accessibility_name = "%d. %s. %s" % [slot + 1, title, reward]
	queue_redraw()

func select(active: bool) -> void:
	if highlight == active: return
	highlight = active
	queue_redraw()

func _line(value: String, y: float, px: int, ink: Color, font: Font = null, margin := 16.0) -> void:
	if not font: font = UI.body()
	var width := size.x - margin * 2
	while px > 14 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
	var baseline := roundf(y + (font.get_ascent(px) - font.get_descent(px)) * .5)
	var start := Vector2(margin, baseline)
	draw_string_outline(font, start, value, HORIZONTAL_ALIGNMENT_CENTER, width, px, 3, UI.INK)
	draw_string(font, start, value, HORIZONTAL_ALIGNMENT_CENTER, width, px, ink)

# One set of engraved symbols for the draft and the small field menu.
static func draw_boost(canvas: CanvasItem, stat: String, center: Vector2, width: float) -> void:
	var tone: Color = TONES[stat]
	var scale_factor := Vector2.ONE * (width / 144.0)
	var light := tone.lightened(.7)
	var dark := tone.darkened(.44)
	match stat:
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
	var active := highlight or is_pressed()
	if active:
		draw_style_box(UI.box(Color(UI.GOLD,.18), UI.GOLD, 14, 0, 0, 3), card.grow(5))
	UI.plank(self, card, 11.0, false)
	# Recess the illustration into the board; leave the outside silhouette clear.
	draw_circle(center+Vector2.DOWN*2, 87, Color(UI.LINE,.8), true, -1, true)
	draw_circle(center, 87, UI.INK, true, -1, true)
	draw_circle(center, 83, UI.PANEL.lerp(tone,.15 if active else .06), true, -1, true)
	draw_circle(center, 83, tone if active else UI.LINE, false, 1.5, true)
	if art:
		var bounds := Rect2(center-Vector2(98,98), Vector2(196,196))
		draw_texture_rect(art, Rect2(bounds.position+Vector2(0,6), bounds.size), false, Color(0,0,0,.4))
		draw_texture_rect(art, bounds, false)
	else:
		draw_boost(self, stat, center, 144)

	var key := Rect2(14, 11, 32, 29)
	draw_style_box(UI.box(UI.GOLD if active else UI.INK, UI.MINT if active else UI.LINE, 6, 0, 0, 2), key)
	var face := UI.heading()
	var baseline := roundf(key.get_center().y + (face.get_ascent(18)-face.get_descent(18))*.5)
	draw_string(face, Vector2(key.position.x,baseline), str(slot_number), HORIZONTAL_ALIGNMENT_CENTER, key.size.x, 18, UI.INK if active else UI.TEXT)
	var category := LANG.t("ОСНОВА БАШНИ") if stat=="base" else LANG.t("УСИЛЕНИЕ")
	_line(category, 26, 16, tone, UI.heading(), 50.0)
	var label := Rect2(10, 230, size.x-20, size.y-240)
	draw_style_box(UI.box(Color(UI.INK,.87), UI.GOLD if active else UI.LINE, 7), label)
	_line(title.to_upper(), 255, 25, UI.TEXT, UI.heading(), 19.0)
	_line(reward, 294, 20 if stat=="base" else 31, tone, UI.body() if stat=="base" else UI.heading())
