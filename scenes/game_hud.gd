extends Control
## Stable, low-frequency combat readout. The reward gauge and centre reticle
## draw on their own schedules so their animation never rebuilds the ribbon.
const UI = preload("res://scenes/ember_ui.gd")
const WHEEL = preload("res://scenes/build_wheel.gd")
const LABELS := ["Забор", "Стена", "Баллиста", "Катапульта", "Пушка"]
const WIDTH := 890.0
const RUBY := Color("#f27c67")
const BRASS := Color("#b37e48")
var g: Node3D
var snapshot := []
var plate := UI.box(Color(UI.INK, .94), UI.LINE, 10)
var chip := UI.box(UI.RAISED, UI.LINE, 5)
var chosen := UI.box(UI.RAISED, UI.GOLD, 9, 0, 0, 2)
var key_gold := UI.box(UI.GOLD, UI.GOLD, 5)

func setup(game: Node3D) -> void:
	g = game
	name = "FieldHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label: Label in [g.readout, g.prompt, g.preview]:
		label.reparent(self, false)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 17)
		label.add_theme_color_override("font_color", UI.TEXT)
	g.readout.position = Vector2(70, 102)
	g.readout.add_theme_color_override("font_color", UI.GOLD)
	g.readout.add_theme_font_size_override("font_size", 20)
	g.prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	g.prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	g.prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	g.prompt.offset_bottom = -158
	g.prompt.offset_top = -198
	g.prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.prompt.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, .96), UI.LINE, 8, 24, 9))
	g.preview.position = Vector2(24, 156)
	g.preview.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, .98), BRASS, 10, 22, 16))
	g.preview.add_theme_constant_override("line_spacing", 5)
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
		g.build.selected, g.progress.coins, g.arcade_horde.infinite_gold]
	for slot in range(2, 5): state.append(g.battle_forge.base_count(g.BUILD_SLOTS[slot]))
	if state == snapshot: return
	snapshot = state
	queue_redraw()

func _text(at: Vector2, value: String, px: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, at, value, align, width, px, color)

func _diamond(p: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p+Vector2.UP*radius,p+Vector2.RIGHT*radius,p+Vector2.DOWN*radius,p+Vector2.LEFT*radius]), color)

func _status(top: int, label: String, current: int, limit: int, tint: Color) -> void:
	var p := Vector2(48,top+14)
	if label == "Герой":
		for side in [-1,1]:
			draw_circle(p+Vector2(4*side,-3), 5.6, tint, true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([p+Vector2(-9,-1),p+Vector2(9,-1),p+Vector2(0,9)]), tint)
	else:
		draw_set_transform(p)
		draw_colored_polygon(PackedVector2Array([Vector2(-8,3),Vector2(-7,-5),Vector2(-4,-2),Vector2(0,-12),Vector2(5,-3),Vector2(7,-6),Vector2(9,3),Vector2(5,9),Vector2(-4,9)]),tint)
		draw_colored_polygon(PackedVector2Array([Vector2(-4,6),Vector2(1,-2),Vector2(4,6),Vector2(0,10)]),BRASS)
		draw_set_transform(Vector2.ZERO)
	_text(Vector2(70,top+15), label, 16, UI.TEXT)
	_text(Vector2(184,top+15), "%d / %d" % [maxi(0,current),limit], 15, UI.TEXT, 143, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(70,top+22,257,6), UI.RAISED)
	draw_rect(Rect2(70,top+22,257*clampf(float(current)/limit,0,1),6), tint)

func _header() -> void:
	draw_style_box(plate,Rect2(24,22,322,118))
	_status(30, "Герой", g.hp, g.HERO_MAX_HP, RUBY)
	_status(68, "Костёр", g.siege.fire, g.arcade_horde.CAMP_MAX, UI.GOLD)
	var coin := Vector2(48,117)
	draw_circle(coin,10,UI.GOLD,true,-1,true)
	draw_circle(coin,7,BRASS,true,-1,true)
	_diamond(coin,4,UI.GOLD)
	var cx := size.x*.5
	draw_style_box(plate,Rect2(cx-254,22,508,78))
	for side in [-1,1]:
		var edge := Vector2(cx+side*231,45)
		_diamond(edge,5,UI.GOLD)
		draw_line(edge-Vector2(10*side,0),edge-Vector2(46*side,0),BRASS,1.5,true)
	draw_line(Vector2(cx-55,100),Vector2(cx+55,100),BRASS,1.5,true)
	_diamond(Vector2(cx,100),4,UI.GOLD)
	var left := size.x-378
	draw_style_box(plate,Rect2(left,73,354,46))
	_text(Vector2(left+16,102),"На поле",16,UI.MUTED)
	_text(Vector2(left+86,102),str(g.siege.enemies.size()),18,UI.TEXT,52,HORIZONTAL_ALIGNMENT_RIGHT)
	_diamond(Vector2(left+156,96),3,UI.GOLD)
	_text(Vector2(left+174,102),"Побеждено",16,UI.MUTED)
	_text(Vector2(left+268,102),str(g.arcade_horde.total_kills),18,UI.TEXT,70,HORIZONTAL_ALIGNMENT_RIGHT)

func _ribbon(at: Vector2) -> void:
	for i in 5:
		var kind: String = g.BUILD_SLOTS[i]
		var active: bool = g.build.selected == kind
		var card: bool = i >= 2 and g.battle_forge.base_count(kind) > 0
		var affordable: bool = g.progress.coins >= g.arcade_horde.coin_cost(g.arcade_horde.PRICES[kind])
		var pos := at + Vector2(180*i,0)
		draw_style_box(chosen if active else plate,Rect2(pos,Vector2(170,70)))
		WHEEL.draw_icon(self,i,pos+Vector2(37,39),53)
		draw_style_box(key_gold if active else chip,Rect2(pos+Vector2(5,5),Vector2(24,23)))
		_text(pos+Vector2(5,22), str(i+1), 15, UI.INK if active else UI.TEXT,24,HORIZONTAL_ALIGNMENT_CENTER)
		_text(pos+Vector2(65,29),LABELS[i],16,UI.GOLD if active else UI.TEXT)
		_text(pos+Vector2(65,53),g.build_slot_price(i),15,UI.MINT if card else (UI.GOLD if affordable else UI.DANGER))
	var x := at.x - 212
	draw_style_box(plate,Rect2(x,at.y,196,70))
	_text(Vector2(x,at.y+28),"F   ·   Колесо",18,UI.GOLD,196,HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(x,at.y+51),"строительства",16,UI.TEXT,196,HORIZONTAL_ALIGNMENT_CENTER)
	x = at.x + WIDTH + 16
	draw_style_box(plate,Rect2(x,at.y,196,70))
	_text(Vector2(x+20,at.y+28),"F1",16,UI.GOLD)
	_text(Vector2(x+68,at.y+28),"Управление",16,UI.TEXT)
	_text(Vector2(x+20,at.y+52),"Esc",16,UI.GOLD)
	_text(Vector2(x+68,at.y+52),"Пауза",16,UI.TEXT)

func _draw() -> void:
	if snapshot.is_empty(): return
	_header()
	_ribbon(Vector2((size.x-WIDTH)*.5,size.y-146))
