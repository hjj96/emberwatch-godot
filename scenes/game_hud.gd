extends Control
## Stable, low-frequency combat readout. The reward gauge and centre reticle
## draw on their own schedules so their animation never rebuilds the ribbon.
const LANG = preload("res://scenes/language.gd")
const UI = preload("res://scenes/ember_ui.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const CARD = preload("res://scenes/experience_card.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const SLOT := Vector2(48, 44)
const STARTER_SLOT := Vector2(66, 62)
const GAP := 4
const PAGE_WIDTH := 60
const RIBBON_TOP := UI.GAUGE_BOTTOM + UI.GAUGE_SIZE.y + GAP + STARTER_SLOT.y
const GAUGE_WIDTH := 212.0
const RUBY := Color("#ef3e31")
const BRASS := Color("#b47129")
const SHADE := Color("#091320")
var g: Node3D
var journal := Button.new()
var fusion := preload("res://scenes/fusion_preview.gd").new()
var snapshot := []
var inventory := []
var matches: Array[bool] = []
var _page := 0
var _pages := 1
var _icons := {}
var _gray_icons := {}
var _targeting_tower := false
var _active_slot := -1
var plate := UI.box(Color("#0b1523"), Color("#6c5a44"), 5)
var hint_key := UI.box(Color("#182333"),Color("#72654f"),4)
var chosen := UI.box(UI.RAISED, UI.GOLD, 5, 0, 0, 2)
var number := UI.box(SHADE,BRASS,4)
var boost_badge := UI.box(UI.MINT,SHADE,8)
var keycap := UI.box(UI.GOLD,BRASS,5)
var gleam := Control.new()
var _health_age := Vector2.ONE
var _health_from := Vector2.ZERO
var _pick_age := 1.0
var _pick_frame := Rect2()
var _aura := GradientTexture2D.new()
var _halo := UI.box(Color(UI.MINT,.08),Color(UI.MINT,.18),8)
var match_frame := UI.box(Color("#184549"), UI.MINT, 5, 0, 0, 2)

func setup(game: Node3D) -> void:
	g = game
	name = "FieldHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label: Label in [g.readout, g.prompt]:
		label.reparent(self, false)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_override("font", UI.body())
		label.add_theme_font_size_override("font_size", 15)
		label.add_theme_color_override("font_shadow_color", SHADE)
		label.add_theme_constant_override("shadow_offset_y", 1)
		label.add_theme_color_override("font_color", UI.TEXT)
	g.readout.position = Vector2(57, 72)
	g.readout.add_theme_font_override("font", UI.heading())
	g.readout.add_theme_color_override("font_color", UI.MUTED)
	g.readout.add_theme_font_size_override("font_size", 16)
	g.prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	g.prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	g.prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	g.prompt.offset_bottom = -RIBBON_TOP - 7
	g.prompt.offset_top = g.prompt.offset_bottom - 32
	g.prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	g.prompt.add_theme_stylebox_override("normal", UI.box(Color(UI.INK, .88), Color(UI.LINE,.55), 7, 15, 5))
	add_child(fusion)
	fusion.set_anchors_preset(PRESET_CENTER_BOTTOM)
	fusion.offset_left=-fusion.FIELD.x*.5
	fusion.offset_right=fusion.FIELD.x*.5
	fusion.offset_bottom=-RIBBON_TOP-7
	fusion.offset_top=fusion.offset_bottom-fusion.FIELD.y
	g.preview.reparent(self, false)
	g.preview.position = Vector2(UI.EDGE, 111)
	g.preview.hide()
	_setup_journal()
	_aura.width = 64
	_aura.height = 64
	_aura.fill = GradientTexture2D.FILL_RADIAL
	_aura.fill_from = Vector2(.5,.5)
	_aura.fill_to = Vector2(1,.5)
	_aura.gradient = Gradient.new()
	_aura.gradient.colors = PackedColorArray([Color(Color.WHITE,.54),Color(Color.WHITE,0)])
	# Short flashes draw on their own layer, without rebuilding the hand.
	add_child(gleam)
	gleam.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	gleam.mouse_filter = MOUSE_FILTER_IGNORE
	gleam.draw.connect(_feedback)
	set_process(false)
	var watch := preload("res://scenes/hearth_hud.gd").new()
	add_child(watch)
	watch.setup(g)

func _setup_journal() -> void:
	add_child(journal)
	journal.name="RecipeJournal"
	journal.text=LANG.t("Журнал рецептов")
	journal.focus_mode=Control.FOCUS_NONE
	journal.alignment=HORIZONTAL_ALIGNMENT_RIGHT
	UI.button(journal,false,14,true)
	journal.add_theme_stylebox_override("normal", UI.face(false,12,4,Color("#998fa0ef")))
	journal.add_theme_color_override("font_color",UI.MUTED)
	for state in ["normal","hover","pressed"]:
		journal.get_theme_stylebox(state).set_content_margin(SIDE_RIGHT,18)
	journal.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	journal.offset_left=UI.EDGE
	journal.offset_right=UI.EDGE+190
	journal.offset_top=-UI.GAUGE_BOTTOM-UI.GAUGE_SIZE.y
	journal.offset_bottom=-UI.GAUGE_BOTTOM
	journal.draw.connect(func():
		journal.draw_style_box(hint_key,Rect2(9,6,36,22))
		journal.draw_string(UI.body(),Vector2(9,22),"Tab",HORIZONTAL_ALIGNMENT_CENTER,36,14,UI.TEXT))
	journal.pressed.connect(func(): g.battle_forge.open())

# Keep the compact HUD behind pause, but clear it for full-screen modals.
func _notification(what: int) -> void:
	if what != NOTIFICATION_PAUSED and what != NOTIFICATION_UNPAUSED: return
	visible = what == NOTIFICATION_UNPAUSED or (is_instance_valid(g) and is_instance_valid(g.pause_menu) and g.pause_menu.opened)
	if is_instance_valid(g) and is_instance_valid(g.experience) and is_instance_valid(g.experience.overlay):
		var overlay: Control = g.experience.overlay
		overlay.visible = visible or overlay.opened

func refresh() -> void:
	var forge: Node = g.battle_forge
	var start: int = forge.page * forge.HOTKEYS.size()
	var cards: Array = forge.cards.slice(start,start+forge.HOTKEYS.size())
	var rig: Dictionary = g.build.records.get(g.build.focused_id,{})
	fusion.sync(g,rig)
	# No target and no matching recipes can both produce an all-false list.
	var targeting: bool = forge.CHASSIS.has(rig.get("type",""))
	var compatible: Array[bool] = []
	# A repeated tower card needs only one clearance check per type.
	var cache := {}
	for card in cards:
		if not targeting: compatible.append(false)
		elif card is Dictionary: compatible.append(forge.compatible(rig,card))
		else:
			if not cache.has(card): cache[card] = forge.compatible(rig,card)
			compatible.append(cache[card])
	var active: int = g.BUILD_SLOTS.find(g.build.selected)
	if active >= 1:
		var offset: int = forge.pending.get("slot",-1) - start
		active = offset+1 if offset >= 0 else -1
	if not forge.armed.is_empty(): active=forge.armed.slot-start+1
	var state := [g.hp,g.siege.fire,active,cards,compatible,targeting,
		forge.page,forge.page_count(),g.arcade_horde.infinite_sections,g.arcade_horde.sections,g.arcade_horde.round_clock()]
	if state == snapshot: return
	if not snapshot.is_empty():
		for i in 2:
			if state[i] != snapshot[i]:
				_health_from[i] = snapshot[i]
				_health_age[i] = 0.0
		if active != _active_slot:
			_pick_age = 0.0 if active >= 0 else 1.0
		if _pick_age < 1 or _health_age != Vector2.ONE: set_process(true)
	snapshot = state
	inventory = cards
	matches = compatible
	_targeting_tower = targeting
	_active_slot = active
	_page = forge.page
	_pages = forge.page_count()
	queue_redraw()

func _process(dt: float) -> void:
	_pick_age = minf(1, _pick_age + dt/.30)
	_health_age = (_health_age + Vector2.ONE * (dt/.58)).min(Vector2.ONE)
	gleam.queue_redraw()
	if _pick_age == 1 and _health_age == Vector2.ONE: set_process(false)

func _feedback() -> void:
	for i in 2:
		var age := _health_age[i]
		if age >= 1: continue
		var amount := float(snapshot[i])
		var hurt := amount < _health_from[i]
		var limit: float = g.hero_kit.max_health() if i == 0 else g.arcade_horde.CAMP_MAX
		var y := 41 + i*27
		var tip := 60.0 + GAUGE_WIDTH*clampf(amount/limit,0,1)
		var prev := 60.0 + GAUGE_WIDTH*clampf(_health_from[i]/limit,0,1)
		var trail := lerpf(prev,tip,smoothstep(.15,.92,age))
		var ink := Color(UI.DANGER if hurt else UI.MINT,1-age)
		gleam.draw_line(Vector2(tip,y),Vector2(trail,y),ink,6)
		gleam.draw_circle(Vector2(39,y-9),11+6*age,ink,false,2,true)
	if _pick_age < 1 and _pick_frame.has_area():
		var extent := _pick_frame.size.x * (.48 - _pick_age*.42)
		var mid := _pick_frame.get_center()
		for y in [_pick_frame.position.y+2,_pick_frame.end.y-2]:
			gleam.draw_line(Vector2(mid.x-extent,y),Vector2(mid.x+extent,y),Color(UI.TEXT,1-_pick_age),3)

func _slot_size() -> Vector2:
	# Keep every page the same size once paging starts, including the last one.
	var count := inventory.size()+1
	if _pages == 1 and count * (STARTER_SLOT.x+GAP)-GAP <= UI.RIBBON_WIDTH:
		return STARTER_SLOT
	return SLOT

func _text(at: Vector2, value: String, px: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(UI.body(), at+Vector2.DOWN, value, align, width, px, SHADE)
	draw_string(UI.body(), at, value, align, width, px, color)

func _diamond(p: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p+Vector2.UP*radius,p+Vector2.RIGHT*radius,p+Vector2.DOWN*radius,p+Vector2.LEFT*radius]), color)

func _crest(center: Vector2, hero: bool) -> void:
	draw_set_transform(center)
	var shape: PackedVector2Array
	if hero:
		shape = PackedVector2Array([Vector2(0,-5),Vector2(3,-8),Vector2(7,-8),Vector2(10,-5),
			Vector2(10,-1),Vector2(8,2),Vector2(0,10),Vector2(-8,2),Vector2(-10,-1),
			Vector2(-10,-5),Vector2(-7,-8),Vector2(-3,-8)])
	else:
		shape = PackedVector2Array([Vector2(-8,3),Vector2(-7,-5),Vector2(-4,-2),Vector2(0,-12),
			Vector2(5,-3),Vector2(7,-6),Vector2(9,3),Vector2(5,9),Vector2(-4,9)])
	var border := shape.duplicate()
	border.append(shape[0])
	draw_polyline(border,SHADE,3.8,true)
	draw_colored_polygon(shape,RUBY if hero else Color("#ff781d"))
	if hero:
		draw_polyline(PackedVector2Array([Vector2(-8,-3),Vector2(-6,-6),Vector2(-4,-6)]),Color("#ffbc91"),1.7,true)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-4,5),Vector2(1,-2),Vector2(4,5),Vector2(1,9),Vector2(-2,8)]),UI.MINT)
	draw_set_transform(Vector2.ZERO)

func _status(top: int, label: String, current: int, limit: int, tint: Color) -> void:
	_crest(Vector2(39,top+13),label == LANG.t("Герой"))
	_text(Vector2(57,top+14), label, 15, UI.TEXT)
	_text(Vector2(128,top+14), "%d / %d" % [maxi(0,current),limit], 16, UI.DANGER if current*4<=limit else UI.TEXT, GAUGE_WIDTH-65, HORIZONTAL_ALIGNMENT_RIGHT)
	var start := Vector2(60,top+22)
	var finish := start + Vector2(GAUGE_WIDTH,0)
	# A dark recessed track remains visible when the gauge is empty.
	draw_line(start,finish,SHADE,10,true)
	for point in [start,finish]:
		draw_circle(point,5,SHADE,true,-1,true)
	var filled := GAUGE_WIDTH*clampf(float(current)/limit,0,1)
	if filled > 0.0:
		var tip := start + Vector2(filled,0)
		var pigment := UI.DANGER if filled < GAUGE_WIDTH*.25 else tint
		draw_line(start,tip,pigment,6,true)
		for point in [start,tip]:
			draw_circle(point,3,pigment,true,-1,true)
		draw_line(start+Vector2.UP*1.5,tip+Vector2.UP*1.5,pigment.lightened(.58),1.2,true)
	for i in range(1,4):
		var mark := start + Vector2(GAUGE_WIDTH*.25*i,0)
		draw_line(mark-Vector2(0,4),mark+Vector2(0,4),Color(SHADE,.56),1.5)

func _header() -> void:
	UI.plank(self,Rect2(UI.EDGE,14,GAUGE_WIDTH+68,86),9.0)
	_status(19, LANG.t("Герой"), g.hp, g.hero_kit.max_health(), RUBY)
	_status(46, LANG.t("Костёр"), g.siege.fire, g.arcade_horde.CAMP_MAX, UI.GOLD)
	_wall_icon(Vector2(38,82),22)
	# Remaining defence time stays visible during scouting and the final assault.
	draw_line(Vector2(190,75),Vector2(190,90),UI.LINE,1)
	draw_circle(Vector2(206,82),7,UI.MUTED,false,1.5,true)
	draw_polyline(PackedVector2Array([Vector2(206,77),Vector2(206,82),Vector2(210,84)]),UI.GOLD,1.5,true)
	_text(Vector2(213,88),g.arcade_horde.round_clock(),17,UI.GOLD,59,HORIZONTAL_ALIGNMENT_RIGHT)

func _badge(p: Vector2, text: String, tint: Color, width: float) -> void:
	draw_style_box(number, Rect2(p,Vector2(width,16)))
	var px := 13 if UI.body().get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x <= width-2 else 11
	_text(p+Vector2(0,13),text,px,tint,width,HORIZONTAL_ALIGNMENT_CENTER)

func _boost_badge(rect:Rect2,card:Dictionary) -> void:
	var compact:=rect.size==SLOT
	var width:=27. if compact else 43.
	var box:=Rect2(rect.end.x-width-2.,rect.position.y+2.,width,16.)
	var label:=(("%d%%" if compact else "+%d%%")%card.percent)
	var px:=12
	while px>9 and UI.body().get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x>width-2: px-=1
	boost_badge.bg_color=CARD.TONES[card.stat].lightened(.2)
	draw_style_box(boost_badge,box)
	draw_string(UI.body(),box.position+Vector2(0,12),label,HORIZONTAL_ALIGNMENT_CENTER,width,px,SHADE)

func _tower_icon(index: int) -> Texture2D:
	var id: int = inventory[index]
	# Don't load the entire catalogue at the start of each run.
	if not _icons.has(id): _icons[id] = load("res://assets/forge/%d.webp" % id)
	if not _targeting_tower or matches[index]: return _icons[id]
	if not _gray_icons.has(id):
		var gray: Image = _icons[id].get_image()
		gray.resize(112,112)
		gray.convert(Image.FORMAT_LA8)
		_gray_icons[id] = ImageTexture.create_from_image(gray)
	return _gray_icons[id]

func _ribbon() -> void:
	# One permanent wall key plus at most eight separate rewards.
	var count := inventory.size()+1
	# Centre the visible slots and include the page indicator in their width.
	var tile := _slot_size()
	var extra := tile.x-SLOT.x
	var row_width := count*(tile.x+GAP)-GAP
	if _pages > 1: row_width += GAP+PAGE_WIDTH
	var pos := Vector2(roundf((size.x-row_width)*.5),size.y-UI.GAUGE_BOTTOM-UI.GAUGE_SIZE.y-GAP-tile.y)
	_pick_frame = Rect2()
	for slot in count:
		var active := slot==_active_slot
		var ready := slot>=1 and matches[slot-1]
		var rect := Rect2(pos,tile)
		if ready or active:
			for ring in [4,2]:
				draw_style_box(_halo,rect.grow(ring))
		if active: _pick_frame = rect
		UI.plank(self,rect,7.0,false,not ready and not active)
		draw_style_box(match_frame if ready else chosen if active else plate,rect.grow(-3))
		var center := rect.get_center()
		if slot==0:
			_wall_icon(center+Vector2(3,-4),34+extra)
			var stock: String = g.arcade_horde.stock_text()
			_badge(pos+Vector2(6+extra*.5,tile.y-18),"×"+stock,UI.MINT if stock!="0" else UI.MUTED,36)
		else:
			var card = inventory[slot-1]
			if card is int:
				var tier := RECIPES.chain(card).size() if RECIPES.PAIRS.has(card) else 1
				var ink: Color = UI.MUTED if _targeting_tower and not ready else CARD.TIER_TONES[tier]
				if not _targeting_tower or ready:
					draw_texture_rect(_aura,rect.grow(-3),false,ink)
				var icon := Vector2.ONE * (tile.y-10)
				draw_texture_rect(_tower_icon(slot-1),Rect2(center+Vector2(0,5)-icon*.5,icon),false)
				_badge(pos+Vector2(tile.x-22,2),["I","II","III","IV"][tier-1],ink,20)
			else:
				CARD.draw_boost(self,card.stat,center+Vector2(0,8),25+extra)
				_boost_badge(rect,card)
		var legend := str((slot+2)%10)
		if active:
			draw_style_box(keycap,Rect2(pos+Vector2(2,2),Vector2(17,17)))
			draw_string(UI.body(),pos+Vector2(2,16),legend,HORIZONTAL_ALIGNMENT_CENTER,17,14,SHADE)
			_diamond(pos+Vector2(tile.x*.5,tile.y-3),4,UI.MINT)
		else: _badge(pos+Vector2(2,2),legend,UI.TEXT,16)
		if ready: _diamond(rect.end-Vector2(8,8),4,UI.MINT)
		pos.x += tile.x + GAP
	if _pages>1:
		UI.plank(self,Rect2(pos,Vector2(PAGE_WIDTH,SLOT.y)),7.0,false,true)
		_text(pos+Vector2(0,19),"%d/%d"%[_page+1,_pages],14,UI.GOLD,PAGE_WIDTH,HORIZONTAL_ALIGNMENT_CENTER)
		_text(pos+Vector2(7,35),"Shift",12,UI.MUTED,31,HORIZONTAL_ALIGNMENT_CENTER)
		# Mouse silhouette with an illuminated wheel.
		var mouse:=pos+Vector2(44,30)
		draw_arc(mouse,5,PI,TAU,9,UI.MUTED,1.3,true)
		draw_arc(mouse+Vector2.DOWN*3,5,0,PI,9,UI.MUTED,1.3,true)
		for side in [-5,5]:
			draw_line(mouse+Vector2(side,0),mouse+Vector2(side,3),UI.MUTED,1.3,true)
		draw_line(mouse+Vector2.UP*2,mouse+Vector2.DOWN*1.5,UI.GOLD,2.2,true)

func _wall_icon(center: Vector2, width: float) -> void:
	var unit := width * .01
	var iron := Color("#554943")
	var oak := Color("#ae5926")
	_block(center, unit, Vector3(0,-29,0), Vector3(88,10,31), Color("#393f4a"))
	for course in 3:
		var seams := [-42,-16,13,42] if course != 1 else [-42,-29,0,29,42]
		for i in seams.size()-1:
			var start: float = seams[i]
			var end: float = seams[i+1]
			var stone := Color(PLATFORM.SLATE[(i+course*2)%PLATFORM.SLATE.size()]).lightened(.20)
			_block(center, unit, Vector3((start+end)*.5,course*15-16,0), Vector3(end-start-1.6,13.4,23), stone)
	_block(center, unit, Vector3(0,27,0), Vector3(92,10,29), oak)
	for x in [-34,34]:
		_block(center, unit, Vector3(x,27,0), Vector3(6,12,31), iron)

func _block(center: Vector2, unit: float, p: Vector3, dims: Vector3, pigment: Color) -> void:
	var at := center + Vector2(p.x*.89 - p.z*.52, p.x*.23 + p.z*.36 - p.y*.9)*unit
	var right := Vector2(.89,.23) * dims.x * unit * .5
	var front := Vector2(-.52,.36) * dims.z * unit * .5
	var down := Vector2.DOWN * dims.y * unit * .45
	var tip := at + right + front - down
	draw_colored_polygon(PackedVector2Array([tip,tip-right*2,tip-right*2+down*2,tip+down*2]),pigment)
	draw_colored_polygon(PackedVector2Array([tip,tip+down*2,tip-front*2+down*2,tip-front*2]),pigment.darkened(.42))
	draw_colored_polygon(PackedVector2Array([tip,tip-front*2,tip-(front+right)*2,tip-right*2]),pigment.lightened(.32))

func _key(at: Vector2, width: float, legend: String) -> void:
	draw_style_box(hint_key,Rect2(at,Vector2(width,22)))
	draw_string(UI.body(),at+Vector2(0,16),legend,HORIZONTAL_ALIGNMENT_CENTER,width,14,UI.TEXT)

func _shortcuts() -> void:
	var y := size.y-UI.GAUGE_BOTTOM-UI.GAUGE_SIZE.y
	var x := size.x-UI.EDGE-UI.SHORTCUT_WIDTH
	UI.plank(self,Rect2(x,y,UI.SHORTCUT_WIDTH,UI.GAUGE_SIZE.y),9.0,false,true)
	_key(Vector2(x+8,y+6),26,"F1")
	_text(Vector2(x+39,y+22),LANG.t("Справка"),14,UI.MUTED)
	_key(Vector2(x+108,y+6),33,"Esc")
	_text(Vector2(x+146,y+22),LANG.t("Пауза"),14,UI.MUTED)

func _draw() -> void:
	if snapshot.is_empty(): return
	_header()
	_ribbon()
	_shortcuts()
