extends Control
## Fixed center reticle with one contextual hint for the selected building.

const UI = preload("res://scenes/ember_ui.gd")
const CARD = preload("res://scenes/experience_card.gd")
const LANG = preload("res://scenes/language.gd")
const STATS := {"damage":"Урон", "rate":"Темп огня", "range":"Дальность", "size":"Размер снаряда"}
const ROW_HEIGHT := 25
var bonuses := {}
var hint := RichTextLabel.new()
var hold := 0.0
var action := ""
var _action_box := UI.box(Color(UI.INK,.87),Color(UI.LINE,.76),6)
var repair_bars := [Vector2.ZERO,Vector2.ZERO]
var durability := [-1.0,-1.0]

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hint.add_theme_stylebox_override("normal", UI.box(Color.TRANSPARENT, Color.TRANSPARENT, 7, 13, 8, 0))
	hint.add_theme_font_override("normal_font", UI.body())
	hint.add_theme_color_override("font_outline_color", UI.INK)
	hint.add_theme_constant_override("outline_size", 2)
	hint.add_theme_font_size_override("normal_font_size", 14)
	hint.add_theme_color_override("default_color", UI.TEXT)
	hint.add_theme_constant_override("line_separation", 2)
	hint.bbcode_enabled = true
	hint.fit_content = true
	hint.scroll_active = false
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.hide()
	add_child(hint)
	hint.resized.connect(queue_redraw)
	get_parent_control().resized.connect(_layout_hint)
	_layout_hint()

func _layout_hint() -> void:
	# The reticle stays centred. Grow the card upwards from the F1/Esc plate.
	var corner := get_parent_control().size * .5
	hint.size.x = UI.SHORTCUT_WIDTH
	hint.position = corner - Vector2(UI.EDGE + UI.SHORTCUT_WIDTH, UI.GAUGE_BOTTOM + UI.GAUGE_SIZE.y + 6 + hint.size.y)
	queue_redraw()

func show_target(caption: String, applied: Dictionary = {}) -> void:
	var active := not caption.is_empty()
	# A second card can change one value without changing the tower,
	# durability or hint. Keep a snapshot so the display updates in place.
	if bonuses != applied:
		bonuses = applied.duplicate()
		queue_redraw()
	if not active and durability[0]>=0.0: set_repair(false,-1.0)
	if active != hint.visible:
		hint.visible = active
		queue_redraw()
	if active and hint.text != caption:
		hint.text = caption
		hint.size.y = 0
		_layout_hint()

func set_action(label: String) -> void:
	if label==action: return
	action=label
	queue_redraw()

func set_hold(fraction: float) -> void:
	hold = clampf(fraction, 0.0, 1.0)
	queue_redraw()

func set_repair(guest: bool, value: float, at := Vector2.ZERO) -> void:
	var i := int(guest)
	durability[i] = value
	repair_bars[i] = at
	queue_redraw()

func finish_repair(guest: bool) -> void:
	var i := int(guest)
	if durability[i]<0.0: return
	set_repair(guest,1.0,repair_bars[i])
	var fade := create_tween()
	fade.tween_interval(.36)
	fade.tween_callback(func():
		if durability[i]==1.0: set_repair(guest,-1.0))

func _durability_bar(at: Vector2, value: float) -> void:
	var left := at-Vector2(45,0)
	var right := at+Vector2(45,0)
	var end := left.lerp(right,clampf(value,0.0,1.0))
	draw_line(left,right,UI.INK,11,true)
	draw_line(left,right,UI.GOLD,7,true)
	draw_line(left,right,UI.PANEL,5,true)
	draw_line(left,end,Color("#61df99"),5,true)
	draw_line(left-Vector2(0,1),end-Vector2(0,1),Color("#c1ffbd"),1,true)
	draw_circle(end,2.4,UI.TEXT,true,-1,true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		show_target("")
		set_action("")

func _draw_bonuses() -> void:
	var box := hint.get_rect()
	box.size.y = ROW_HEIGHT*bonuses.size()+14
	box.position.y -= box.size.y+4
	UI.plank(self,box,7.0,false)
	var line := box.position+Vector2(11,7+ROW_HEIGHT*.5)
	for stat in STATS:
		if not bonuses.has(stat): continue
		CARD.draw_boost(self,stat,line+Vector2(10,0),21)
		var title := LANG.t(STATS[stat])
		draw_string(UI.body(),line+Vector2(25,5),title,HORIZONTAL_ALIGNMENT_LEFT,105,13,UI.TEXT)
		draw_string(UI.body(),line+Vector2(130,5),"+%d%%"%bonuses[stat],HORIZONTAL_ALIGNMENT_RIGHT,50,14,CARD.TONES[stat])
		line.y += ROW_HEIGHT

func _draw() -> void:
	for i in durability.size():
		if durability[i]>=0.0: _durability_bar(repair_bars[i],durability[i])
	var ink := Color(UI.INK, .94)
	if hint.visible:
		if not bonuses.is_empty(): _draw_bonuses()
		UI.plank(self, hint.get_rect(), 8.0, false)
		draw_circle(Vector2.ZERO, 9.0, ink, false, 4.0, true)
		draw_circle(Vector2.ZERO, 9.0, UI.GOLD, false, 2.0, true)
	if action!="":
		var width:=UI.body().get_string_size(action,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+24
		draw_style_box(_action_box,Rect2(34,-12,width,24))
		draw_string(UI.body(),Vector2(34,5),action,HORIZONTAL_ALIGNMENT_CENTER,width,14,UI.TEXT)
	if hold > 0.0:
		var start := -PI*.5
		var finish := start + TAU*hold
		draw_circle(Vector2.ZERO, 17.0, ink, false, 6.0, true)
		draw_arc(Vector2.ZERO, 17.0, start, finish, 48, UI.GOLD, 4.0, true)
		draw_circle(Vector2.from_angle(finish)*17, 2.5, UI.TEXT, true, -1.0, true)
	draw_circle(Vector2.ZERO, 5.0, ink, true, -1.0, true)
	draw_circle(Vector2.ZERO, 3.2, UI.GOLD if hint.visible else UI.TEXT, true, -1.0, true)
