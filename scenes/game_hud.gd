extends Control
## Stable, low-frequency combat readout. The reward gauge and centre reticle
## draw on their own schedules so their animation never rebuilds the ribbon.
const UI = preload("res://scenes/ember_ui.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const CARD = preload("res://scenes/experience_card.gd")
const WHEEL = preload("res://scenes/build_wheel.gd")
const SLOT := Vector2(62, 50)
const GAP := 6
const RIBBON_TOP := UI.GAUGE_BOTTOM + UI.GAUGE_SIZE.y + GAP + SLOT.y
const TITLE_SIZE := Vector2(380, 60)
const RUBY := Color("#f27c67")
const BRASS := Color("#b37e48")
var g: Node3D
var snapshot := []
var inventory := []
var matches: Array[bool] = []
var _page := 0
var _pages := 1
var _icons := {}
var _active_slot := -1
var plate := UI.box(Color(UI.INK, .94), UI.LINE, 7)
var chosen := UI.box(UI.RAISED, UI.GOLD, 7, 0, 0, 2)
var number := UI.box(Color(UI.INK,.95),UI.LINE,4)
var match_frame := UI.box(Color("#174a47"), UI.MINT, 7, 0, 0, 2)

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
	var start: int = forge.page * forge.HOTKEYS.size()
	var cards: Array = forge.cards.slice(start,start+forge.HOTKEYS.size())
	var rig: Dictionary = g.build.records.get(g.build.focused_id,{})
	var compatible: Array[bool] = []
	# A repeated tower card needs only one clearance check per type.
	var cache := {}
	for card in cards:
		if rig.is_empty(): compatible.append(false)
		elif card is Dictionary: compatible.append(forge.compatible(rig,card))
		else:
			if not cache.has(card): cache[card] = forge.compatible(rig,card)
			compatible.append(cache[card])
	var active: int = g.BUILD_SLOTS.find(g.build.selected)
	if active >= 2:
		var offset: int = forge.pending.get("slot",-1) - start
		active = offset+2 if offset >= 0 else -1
	var state := [g.hp,g.siege.fire,g.arcade_horde.banner.visible,active,cards,compatible,
		forge.page,forge.page_count(),g.arcade_horde.infinite_gold,g.progress.coins]
	if state == snapshot: return
	snapshot = state
	inventory = cards
	matches = compatible
	_active_slot = active
	_page = forge.page
	_pages = forge.page_count()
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

func _badge(p: Vector2, text: String, tint: Color, width: float) -> void:
	draw_style_box(number, Rect2(p,Vector2(width,18)))
	_text(p+Vector2(0,14),text,13,tint,width,HORIZONTAL_ALIGNMENT_CENTER)

func _ribbon() -> void:
	# Two permanent barrier keys plus at most eight separate rewards.
	var count := inventory.size()+2
	# Anchor the full row to the gauge so removing a card never shifts keys
	# to the left of it, including the two permanent barriers.
	var pos := Vector2(roundf((size.x-UI.RIBBON_WIDTH)*.5)+2,size.y-RIBBON_TOP)
	for slot in count:
		var active := slot==_active_slot
		var ready := slot>=2 and matches[slot-2]
		var rect := Rect2(pos,SLOT)
		if ready:
			for ring in [7,4,2]:
				draw_style_box(UI.box(Color(UI.MINT,.08),Color(UI.MINT,.18),8),rect.grow(ring))
		draw_style_box(match_frame if ready else chosen if active else plate,rect)
		var center := rect.get_center()
		if slot<2:
			WHEEL.draw_icon(self,slot,center+Vector2(2,-4),42)
			var cost: int = g.arcade_horde.coin_cost(g.arcade_horde.PRICES[g.BUILD_SLOTS[slot]])
			var price := "∞" if g.arcade_horde.infinite_gold else str(cost)
			_badge(pos+Vector2(26,30),price,UI.GOLD if g.progress.coins>=cost else UI.DANGER,19)
			draw_circle(pos+Vector2(52,39),6,BRASS,true,-1,true)
			draw_circle(pos+Vector2(52,38),5,UI.GOLD,true,-1,true)
		else:
			var card = inventory[slot-2]
			if card is int:
				draw_texture_rect(_icons[card],Rect2(center-Vector2(21,24),Vector2(48,48)),false)
			else:
				CARD.draw_boost(self,card.stat,center+Vector2(5,-7),32)
				_badge(pos+Vector2(4,30),"+%d%%"%card.percent,CARD.TONES[card.stat],54)
		_badge(pos+Vector2(2,2),str((slot+1)%10),UI.GOLD if active else UI.TEXT,18)
		if ready: _diamond(pos+Vector2(53,9),5,UI.MINT)
		pos.x += SLOT.x + GAP
	if _pages>1:
		draw_style_box(plate,Rect2(pos,Vector2(60,SLOT.y)))
		_text(pos+Vector2(0,19),"%d/%d"%[_page+1,_pages],14,UI.GOLD,60,HORIZONTAL_ALIGNMENT_CENTER)
		_text(pos+Vector2(0,39),"Колесо",13,UI.MUTED,60,HORIZONTAL_ALIGNMENT_CENTER)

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
	_ribbon()
	_shortcuts()
