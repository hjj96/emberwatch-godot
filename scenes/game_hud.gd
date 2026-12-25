extends Control
## Stable, low-frequency combat readout. The reward gauge and centre reticle
## draw on their own schedules so their animation never rebuilds the ribbon.
const UI = preload("res://scenes/ember_ui.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const CARD = preload("res://scenes/experience_card.gd")
const STATS := ["damage", "rate", "range"]
const SLOT := Vector2(62, 50)
const GAP := 6
const RIBBON_TOP := UI.GAUGE_BOTTOM + UI.GAUGE_SIZE.y + GAP + SLOT.y
const TITLE_SIZE := Vector2(380, 60)
const RUBY := Color("#f27c67")
const BRASS := Color("#b37e48")
var g: Node3D
var snapshot := []
var inventory := {}
var _icons := {}
var _active_id := 0
var plate := UI.box(Color(UI.INK, .94), UI.LINE, 7)
var chip := UI.box(UI.RAISED, UI.LINE, 5)
var chosen := UI.box(UI.RAISED, UI.GOLD, 7, 0, 0, 2)
var key_gold := UI.box(UI.GOLD, UI.GOLD, 5)

func setup(game: Node3D) -> void:
	g = game
	name = "FieldHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in RECIPES.BASES:
		_icons[id] = load("res://assets/forge/%d.webp" % id)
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
	var forge: Node = g.battle_forge
	var cards := {}
	for id in RECIPES.BASES:
		var count: int = forge.card_count(id)
		if count > 0: cards[id] = count
	# Keep the ribbon stable when cards of different strengths are used.
	# The F menu still distinguishes their individual percentages.
	var totals := {}
	for boost in g.experience.boosts:
		totals[boost.stat] = totals.get(boost.stat, 0) + 1
	for stat in STATS:
		if totals.has(stat): cards[stat] = totals[stat]
	var active: int = forge.pending.get("id",0)
	var state := [g.hp, g.siege.fire, g.arcade_horde.banner.visible, active, cards]
	if state == snapshot: return
	snapshot = state
	inventory = cards
	_active_id = active
	g.prompt.offset_bottom = -RIBBON_TOP - 7 + (SLOT.y + GAP if cards.is_empty() else 0)
	g.prompt.offset_top = g.prompt.offset_bottom - 32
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

func _label(key: Variant) -> String:
	if key is int: return g.battle_forge.combat.rules.catalog[key].name
	return CARD.TRAIT[key]

func _quantity(pos: Vector2, span: float, count: int, compact: bool, tone: Color) -> void:
	var text := "×%d" % count
	var px := 14 if compact else 15
	var natural := ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	var space := minf(natural,span-(11 if compact else 65))
	var origin := pos+Vector2(57,40)
	if compact:
		var badge := Vector2(space+7,18)
		var corner := pos+SLOT-badge-Vector2(2,2)
		draw_style_box(plate,Rect2(corner,badge))
		origin = corner+Vector2(3.5,14)
	# Repeated engineering grants can make even a compact badge very wide.
	draw_set_transform(origin,0,Vector2(space/natural,1))
	_text(Vector2.ZERO,text,px,tone)
	draw_set_transform(Vector2.ZERO)

func _ribbon() -> void:
	if inventory.is_empty(): return
	# Show full names while they fit. Even all eight towers and the three
	# boost families fit in one compact row inside the experience bar width.
	var font := ThemeDB.fallback_font
	var widths := {}
	var width := -float(GAP)
	for key in inventory:
		if width > UI.RIBBON_WIDTH: break
		var label_width := font.get_string_size(_label(key),HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
		widths[key] = maxf(120, label_width + 69)
		width += widths[key] + GAP
	var compact := width > UI.RIBBON_WIDTH
	if compact: width = (SLOT.x+GAP)*inventory.size()-GAP
	var pos := Vector2(roundf((size.x-width)*.5),size.y-RIBBON_TOP)
	for key in inventory:
		var tower := key is int
		var active: bool = tower and key == _active_id
		var span: float = SLOT.x if compact else widths[key]
		var tone: Color = UI.GOLD if tower else CARD.TONES[key]
		draw_style_box(chosen if active else plate,Rect2(pos,Vector2(span,SLOT.y)))
		var center := pos + Vector2(31,25)
		if tower:
			draw_texture_rect(_icons[key],Rect2(center-Vector2(22,22),Vector2(44,44)),false)
			if key <= 3:
				draw_style_box(key_gold if active else chip,Rect2(pos+Vector2(3,3),Vector2(19,19)))
				_text(pos+Vector2(3,17),str(key+2),13,UI.INK if active else UI.TEXT,19,HORIZONTAL_ALIGNMENT_CENTER)
		else:
			CARD.draw_boost(self,key,center,38)
		if not compact:
			_text(pos+Vector2(57,21),_label(key),14,UI.GOLD if active else UI.TEXT)
		_quantity(pos,span,inventory[key],compact,tone)
		pos.x += span + GAP

func _shortcuts() -> void:
	var y := size.y-UI.GAUGE_BOTTOM-UI.GAUGE_SIZE.y
	draw_style_box(plate,Rect2(UI.EDGE,y,165,UI.GAUGE_SIZE.y))
	_text(Vector2(UI.EDGE+13,y+22),"C",15,UI.GOLD)
	_text(Vector2(UI.EDGE+34,y+22),"Строительство",14,UI.TEXT)
	var x := size.x-UI.EDGE-UI.SHORTCUT_WIDTH
	draw_style_box(plate,Rect2(x,y,UI.SHORTCUT_WIDTH,UI.GAUGE_SIZE.y))
	_text(Vector2(x+12,y+22),"F1",14,UI.GOLD)
	_text(Vector2(x+37,y+22),"Справка",14,UI.TEXT)
	_diamond(Vector2(x+106,y+17),2.5,UI.LINE)
	_text(Vector2(x+119,y+22),"Esc",14,UI.GOLD)
	_text(Vector2(x+149,y+22),"Пауза",14,UI.TEXT)

func _draw() -> void:
	if snapshot.is_empty(): return
	_header()
	if not g.fusion.opened: _ribbon()
	_shortcuts()
