extends Control
## Stable, low-frequency combat readout. The reward gauge and centre reticle
## draw on their own schedules so their animation never rebuilds the ribbon.
const UI = preload("res://scenes/ember_ui.gd")
const WHEEL = preload("res://scenes/build_wheel.gd")
const LABELS := ["Забор", "Стена", "Баллиста", "Катапульта", "Пушка"]
const SLOT := Vector2(144, 50)
const GAP := 6
const RIBBON_TOP := UI.GAUGE_BOTTOM + UI.GAUGE_SIZE.y + GAP + SLOT.y
const TITLE_SIZE := Vector2(380, 60)
const RUBY := Color("#f27c67")
const BRASS := Color("#b37e48")
var g: Node3D
var snapshot := []
var plate := UI.box(Color(UI.INK, .94), UI.LINE, 7)
var chip := UI.box(UI.RAISED, UI.LINE, 5)
var chosen := UI.box(UI.RAISED, UI.GOLD, 7, 0, 0, 2)
var key_gold := UI.box(UI.GOLD, UI.GOLD, 5)

func setup(game: Node3D) -> void:
	g = game
	name = "FieldHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label: Label in [g.readout, g.prompt, g.preview]:
		label.reparent(self, false)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_color", UI.TEXT)
	g.readout.position = Vector2(50, 72)
	g.readout.add_theme_color_override("font_color", UI.GOLD)
	g.readout.add_theme_font_size_override("font_size", 16)
	g.prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	g.prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	g.prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	g.prompt.offset_bottom = -RIBBON_TOP - 7
	g.prompt.offset_top = g.prompt.offset_bottom - 32
	g.prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.prompt.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, .96), UI.LINE, 7, 15, 5))
	g.preview.position = Vector2(UI.EDGE, 111)
	g.preview.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, .98), BRASS, 8, 15, 11))
	g.preview.add_theme_constant_override("line_spacing", 4)
	g.preview.hide()

# A modal owns the entire viewport. The experience overlay is also the
# level-up picker, so keep it visible only when it is the active modal.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PAUSED and what != NOTIFICATION_UNPAUSED: return
	visible = what == NOTIFICATION_UNPAUSED
	if is_instance_valid(g) and is_instance_valid(g.experience) and is_instance_valid(g.experience.overlay):
		var overlay: Control = g.experience.overlay
		overlay.visible = visible or overlay.opened

func refresh() -> void:
	var state := [g.hp, g.siege.fire, g.arcade_horde.total_kills, g.siege.enemies.size(),
		g.build.selected, g.progress.coins, g.arcade_horde.infinite_gold, g.arcade_horde.banner.visible]
	for slot in range(2, 5): state.append(g.battle_forge.base_count(g.BUILD_SLOTS[slot]))
	if state == snapshot: return
	snapshot = state
	queue_redraw()

func _text(at: Vector2, value: String, px: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, at, value, align, width, px, color)

func _diamond(p: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p+Vector2.UP*radius,p+Vector2.RIGHT*radius,p+Vector2.DOWN*radius,p+Vector2.LEFT*radius]), color)

func _status(top: int, label: String, current: int, limit: int, tint: Color) -> void:
	var p := Vector2(33,top+13)
	if label == "Герой":
		for side in [-1,1]:
			draw_circle(p+Vector2(4*side,-3), 5.6, tint, true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([p+Vector2(-9,-1),p+Vector2(9,-1),p+Vector2(0,9)]), tint)
	else:
		draw_set_transform(p)
		draw_colored_polygon(PackedVector2Array([Vector2(-8,3),Vector2(-7,-5),Vector2(-4,-2),Vector2(0,-12),Vector2(5,-3),Vector2(7,-6),Vector2(9,3),Vector2(5,9),Vector2(-4,9)]),tint)
		draw_colored_polygon(PackedVector2Array([Vector2(-4,6),Vector2(1,-2),Vector2(4,6),Vector2(0,10)]),BRASS)
		draw_set_transform(Vector2.ZERO)
	_text(Vector2(50,top+14), label, 14, UI.TEXT)
	_text(Vector2(140,top+14), "%d / %d" % [maxi(0,current),limit], 14, UI.TEXT, 102, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(50,top+18,192,5), UI.RAISED)
	draw_rect(Rect2(50,top+18,192*clampf(float(current)/limit,0,1),5), tint)

func _header() -> void:
	draw_style_box(plate,Rect2(UI.EDGE,14,238,86))
	_status(18, "Герой", g.hp, g.HERO_MAX_HP, RUBY)
	_status(46, "Костёр", g.siege.fire, g.arcade_horde.CAMP_MAX, UI.GOLD)
	var coin := Vector2(33,84)
	draw_circle(coin,9,UI.GOLD,true,-1,true)
	draw_circle(coin,6,BRASS,true,-1,true)
	_diamond(coin,3,UI.GOLD)
	if g.arcade_horde.banner.visible:
		var cx := size.x*.5
		draw_style_box(plate, Rect2(Vector2(cx-TITLE_SIZE.x*.5,14), TITLE_SIZE))
		for side in [-1,1]:
			var edge := Vector2(cx+side*172,31)
			_diamond(edge,4,UI.GOLD)
			draw_line(edge-Vector2(8*side,0),edge-Vector2(23*side,0),BRASS,1.5,true)
		draw_line(Vector2(cx-40,74),Vector2(cx+40,74),BRASS,1.5,true)
		_diamond(Vector2(cx,74),3,UI.GOLD)
	var left := size.x-UI.EDGE-UI.TOOLS_WIDTH
	draw_style_box(plate,Rect2(left,52,UI.TOOLS_WIDTH,32))
	_text(Vector2(left+12,73),"На поле",14,UI.MUTED)
	_text(Vector2(left+72,73),str(g.siege.enemies.size()),15,UI.TEXT,39,HORIZONTAL_ALIGNMENT_RIGHT)
	_diamond(Vector2(left+126,68),3,UI.GOLD)
	_text(Vector2(left+140,73),"Побеждено",14,UI.MUTED)
	_text(Vector2(left+220,73),str(g.arcade_horde.total_kills),15,UI.TEXT,54,HORIZONTAL_ALIGNMENT_RIGHT)

func _ribbon(at: Vector2) -> void:
	for i in 5:
		var kind: String = g.BUILD_SLOTS[i]
		var active: bool = g.build.selected == kind
		var card: bool = i >= 2 and g.battle_forge.base_count(kind) > 0
		var affordable: bool = g.progress.coins >= g.arcade_horde.coin_cost(g.arcade_horde.PRICES[kind])
		var pos := at + Vector2((SLOT.x+GAP)*i,0)
		draw_style_box(chosen if active else plate,Rect2(pos,SLOT))
		WHEEL.draw_icon(self,i,pos+Vector2(29,28),40)
		draw_style_box(key_gold if active else chip,Rect2(pos+Vector2(3,3),Vector2(19,19)))
		_text(pos+Vector2(3,17), str(i+1), 13, UI.INK if active else UI.TEXT,19,HORIZONTAL_ALIGNMENT_CENTER)
		_text(pos+Vector2(51,21),LABELS[i],14,UI.GOLD if active else UI.TEXT)
		_text(pos+Vector2(51,40),g.build_slot_price(i),14,UI.MINT if card else (UI.GOLD if affordable else UI.DANGER))

func _shortcuts() -> void:
	var y := size.y-UI.GAUGE_BOTTOM-UI.GAUGE_SIZE.y
	draw_style_box(plate,Rect2(UI.EDGE,y,165,UI.GAUGE_SIZE.y))
	_text(Vector2(UI.EDGE+13,y+22),"F",15,UI.GOLD)
	_text(Vector2(UI.EDGE+34,y+22),"Строительство",14,UI.TEXT)
	var x := size.x-UI.EDGE-202
	draw_style_box(plate,Rect2(x,y,202,UI.GAUGE_SIZE.y))
	_text(Vector2(x+12,y+22),"F1",14,UI.GOLD)
	_text(Vector2(x+37,y+22),"Справка",14,UI.TEXT)
	_diamond(Vector2(x+106,y+17),2.5,UI.LINE)
	_text(Vector2(x+119,y+22),"Esc",14,UI.GOLD)
	_text(Vector2(x+149,y+22),"Пауза",14,UI.TEXT)

func _draw() -> void:
	if snapshot.is_empty(): return
	_header()
	_ribbon(Vector2((size.x-UI.RIBBON_WIDTH)*.5,size.y-RIBBON_TOP))
	_shortcuts()
