extends Control
## One row per result. Only an explicit choice spends the displayed source.
signal closed
signal submitted(choice: Dictionary)
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const STATS = preload("res://scenes/building_focus.gd").STATS
const DESIGN := Vector2(1440,810)
const LEVELS := ["I","II","III","IV"]
const COLORS := [UI.MUTED, Color("8cd9ff"), Color("dda8ff"), UI.GOLD]

var game: Node3D
var target: Dictionary
var forge: Node
var catalog: Dictionary
var results: Array[int] = []
var sources := {}
var active := 0
var source := 0
var board := Control.new()
var scroll := ScrollContainer.new()
var rows := VBoxContainer.new()
var model := preload("res://scenes/fusion_model.gd").new()
var title := Label.new()
var role := Label.new()
var stats := Label.new()
var health := Label.new()
var boosts := Label.new()
var perk := Label.new()
var cost := Label.new()
var location := Label.new()
var previous := Button.new()
var next := Button.new()
var confirm := Button.new()

func _ready() -> void:
	name = "FusionMenu"
	forge = game.battle_forge
	catalog = forge.combat.rules.catalog
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("#07101c73")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_place(self,board,Rect2(Vector2.ZERO,DESIGN))
	board.draw.connect(_markers)
	resized.connect(_fit)
	_fit()
	_collect()
	_list()
	_preview()
	_select(0)

func _fit() -> void:
	board.scale = Vector2.ONE*minf(size.x/DESIGN.x,size.y/DESIGN.y)
	board.position = (size-DESIGN*board.scale)*.5
	board.queue_redraw()

func _place(parent: Control, item: Control, rect: Rect2) -> void:
	parent.add_child(item)
	item.position = rect.position
	item.size = rect.size

func _panel(x: float) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel",UI.oak_box())
	_place(board,panel,Rect2(x,38,414,734))
	return panel

func _label(parent: Control, rect: Rect2, text: String, px: int, tint: Color, item := Label.new()) -> void:
	item.mouse_filter = MOUSE_FILTER_IGNORE
	item.add_theme_font_override("font",UI.heading() if px>=23 else UI.body())
	item.add_theme_color_override("font_color",tint)
	item.add_theme_font_size_override("font_size",px)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_constant_override("line_spacing",0)
	# Set the width before shaping. Wrapping against a zero-width button
	# would give its first label a minimum height of one line per glyph.
	_place(parent,item,rect)
	item.text = text

func _button(parent: Control, item: Button, rect: Rect2, text: String, action: Callable) -> void:
	UI.button(item,item==confirm,19,true)
	item.text = text
	item.focus_mode = FOCUS_NONE
	item.pressed.connect(action)
	_place(parent,item,rect)

func _collect() -> void:
	var options: Array = forge.FIELD.options(forge,target)
	# A disappearing neighbour can make a result fit that the same card
	# cannot place. Offer usable sources first, preferring cards on ties.
	for blocked in [false,true]:
		for entry: Dictionary in options:
			if entry.blocked!=blocked: continue
			if not sources.has(entry.result):
				results.append(entry.result)
				sources[entry.result] = []
			sources[entry.result].append(entry)
	for card in RECIPES.BASES:
		var id := RECIPES.result(target.forge_id,card)
		if id and not sources.has(id):
			results.append(id)
			sources[id] = [forge.FIELD.option(forge,target,id,card,{})]

func _list() -> void:
	var left := _panel(24)
	_label(left,Rect2(18,17,378,42),LANG.t("СЛИЯНИЕ БАШЕН"),30,UI.GOLD)
	_label(left,Rect2(18,60,378,38),catalog[target.forge_id].name,23,UI.MINT)
	_place(left,scroll,Rect2(21,112,372,503))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.add_child(rows)
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",7)
	for id in results:
		var button := Button.new()
		button.custom_minimum_size = Vector2(350,77)
		button.focus_mode = FOCUS_NONE
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.mouse_entered.connect(_hover.bind(rows.get_child_count()))
		button.pressed.connect(_choose.bind(rows.get_child_count()))
		rows.add_child(button)
		var art := TextureRect.new()
		art.texture = load("res://assets/forge/%d.webp"%id)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = MOUSE_FILTER_IGNORE
		_place(button,art,Rect2(8,7,63,63))
		var entry: Dictionary = sources[id][0]
		var caption := _price(entry)
		var tint := UI.MINT
		if _missing(entry) or entry.blocked:
			tint = UI.MUTED
			art.modulate = Color(.57,.62,.66)
		elif sources[id].size()>1:
			caption = LANG.t("Выбери источник · %d")%sources[id].size()
		var pin: bool = game.experience.path.on_route(id)
		_label(button,Rect2(74,5,273,35),catalog[id].name,18,UI.GOLD if pin else UI.TEXT)
		_label(button,Rect2(74,38,273,33),caption,15,tint)
	_label(left,Rect2(18,620,378,42),LANG.t("↑ ↓  Результат    ·    ← →  Источник"),17,UI.MUTED)
	_button(left,Button.new(),Rect2(26,667,362,45),LANG.t("Закрыть   ·   Esc"),func(): closed.emit())

func _preview() -> void:
	var right := _panel(1002)
	_label(right,Rect2(15,16,384,62),"",25,UI.GOLD,title)
	var view := TextureRect.new()
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_place(right,view,Rect2(27,79,360,180))
	view.add_child(model)
	view.texture = model.get_texture()
	_label(right,Rect2(24,258,366,42),"",18,UI.TEXT,role)
	_label(right,Rect2(19,303,376,38),"",17,UI.MINT,stats)
	_label(right,Rect2(20,345,374,54),"",18,UI.GOLD,perk)
	_label(right,Rect2(18,405,378,38),"",17,UI.TEXT,health)
	_label(right,Rect2(21,447,372,56),"",16,UI.MUTED,boosts)
	_button(right,previous,Rect2(22,526,53,60),"‹",_cycle.bind(-1))
	_button(right,next,Rect2(339,526,53,60),"›",_cycle.bind(1))
	_label(right,Rect2(76,508,262,88),"",18,UI.TEXT,cost)
	_label(right,Rect2(19,597,376,60),"",17,UI.MUTED,location)
	_button(right,confirm,Rect2(26,667,362,45),LANG.t("Слить   ·   Enter"),_submit)

func _missing(entry: Dictionary) -> bool:
	return entry.slot<0 and entry.donor==""

func _price(entry: Dictionary) -> String:
	var part: String = catalog[entry.component].name
	if _missing(entry): return LANG.t("Нужно · %s")%part
	if entry.donor!="": return LANG.t("С поля · %s")%part
	return LANG.t("Карта · %s")%part

func _hover(index: int) -> void:
	if active!=index: _select(index)

func _choose(index: int) -> void:
	_hover(index)
	if sources[results[active]].size()==1: _submit()

func _select(index: int) -> void:
	active = wrapi(index,0,results.size())
	source = 0
	for i in results.size():
		var row := rows.get_child(i) as Button
		var color := UI.GOLD if game.experience.path.on_route(results[i]) else UI.LINE
		var box := UI.box(UI.RAISED if i==active else UI.INK,UI.MINT if i==active else color,8,0,0,2)
		for state in ["normal","hover","pressed"]: row.add_theme_stylebox_override(state,box)
	var id := results[active]
	var level := RECIPES.chain(id).size()-1
	title.text = LEVELS[level]+"   ·   "+catalog[id].name
	role.text = forge.ADVICE.role(forge,id)
	role.add_theme_color_override("font_color",UI.DANGER if forge.ADVICE.support(forge,id) else UI.TEXT)
	title.add_theme_color_override("font_color",COLORS[level])
	perk.add_theme_color_override("font_color",COLORS[level])
	perk.text = forge.BURST.detail(id)
	model.present(id)
	_cycle(0)

func choice() -> Dictionary:
	return sources[results[active]][source]

func _cycle(step: int) -> void:
	var count: int = sources[results[active]].size()
	source = wrapi(source+step,0,count)
	previous.visible = count>1
	next.visible = count>1
	var entry := choice()
	cost.text = _price(entry)
	if count>1: cost.text = "%d / %d\n"%[source+1,count]+cost.text
	cost.add_theme_color_override("font_color",UI.DANGER if entry.donor!="" else UI.TEXT)
	var branch: String = target.get("branch","")
	stats.text = forge.ADVICE.stats(forge,{"branch":branch,"boosts":entry.boosts},entry.result)
	health.text = LANG.t("Прочность   %d / %d")%[entry.hp,entry.max_hp]
	if branch!="": health.text+="   ·   "+(LANG.t("Мощь") if branch=="power" else LANG.t("Контроль"))
	var bonuses := PackedStringArray()
	for key in STATS:
		if entry.boosts.get(key,0)<=0: continue
		var duration: bool = key=="damage" and forge.ADVICE.support(forge,entry.result)
		var stat := LANG.t("Длительность") if duration else LANG.t(STATS[key])
		bonuses.append("%s +%d%%"%[stat,entry.boosts[key]])
	boosts.text = "   ·   ".join(bonuses)
	confirm.disabled = entry.blocked or _missing(entry)
	if _missing(entry): location.text = LANG.t("Выбери эту карту при повышении уровня")
	elif entry.blocked: location.text = forge.NO_ROOM
	elif entry.donor!="":
		var row: Dictionary = game.build.records[entry.donor]
		location.text = LANG.t("Исчезнет башня на позиции (%d, %d)")%[row.x,row.z]
	else: location.text = LANG.t("Будет потрачена одна карта")
	board.queue_redraw()

func _submit() -> void:
	if not confirm.disabled: submitted.emit(choice())

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			closed.emit()
		return
	if not event is InputEventKey or event.alt_pressed: return
	get_viewport().set_input_as_handled()
	if not event.pressed: return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	match key:
		KEY_C, KEY_ESCAPE, KEY_TAB:
			if not event.echo: closed.emit()
		KEY_UP, KEY_DOWN:
			_select(active+(-1 if key==KEY_UP else 1))
			scroll.ensure_control_visible(rows.get_child(active))
		KEY_LEFT, KEY_RIGHT: _cycle(-1 if key==KEY_LEFT else 1)
		KEY_ENTER, KEY_KP_ENTER:
			if not event.echo: _submit()

func _mark(rig: Dictionary, tint: Color, caption: String) -> void:
	var point: Vector3 = rig.node.global_position+Vector3.UP*.9
	if game.cam.is_position_behind(point): return
	var pos: Vector2 = (game.cam.unproject_position(point)-board.position)/board.scale
	if pos.x<440 or pos.x>1000: return
	board.draw_arc(pos,39,0,TAU,64,UI.INK,7,true)
	board.draw_arc(pos,39,0,TAU,64,tint,4,true)
	var tag := Vector2(clampf(pos.x-85,444,826),maxf(8,pos.y-82))
	board.draw_style_box(UI.box(UI.INK,tint),Rect2(tag,Vector2(170,32)))
	board.draw_string(UI.body(),tag+Vector2(0,22),caption,HORIZONTAL_ALIGNMENT_CENTER,170,17,tint)

func _markers() -> void:
	if results.is_empty(): return
	var keep := LANG.t("Останется")
	var consume := LANG.t("Исчезнет")
	_mark(target,UI.MINT,keep)
	var donor: Dictionary = game.build.records.get(choice().donor,{})
	if donor.is_empty(): return
	_mark(donor,UI.DANGER,consume)
	# North-up locator also covers donors outside the camera frustum.
	var center := Vector2(720,665)
	var origin := Vector2(target.x,target.z)
	var other := Vector2(donor.x,donor.z)
	var midpoint := (origin+other)*.5
	var factor := 156.0/maxf(8,origin.distance_to(other))
	var delta := (other-origin)*.5*factor
	var rect := Rect2(center-Vector2(169,96),Vector2(338,192))
	board.draw_style_box(UI.box(Color(UI.INK,.95),UI.LINE),rect)
	for rig in game.build.records.values():
		if not rig.has("forge_id") or rig.hp<=0: continue
		var pos: Vector2 = center+(Vector2(rig.x,rig.z)-midpoint)*factor
		if rect.grow(-8).has_point(pos): board.draw_circle(pos,4,UI.MUTED)
	board.draw_dashed_line(center-delta,center+delta,UI.GOLD,2,6)
	board.draw_circle(center-delta,9,UI.MINT)
	board.draw_circle(center+delta,9,UI.DANGER)
	board.draw_string(UI.body(),center+Vector2(-154,81),keep,HORIZONTAL_ALIGNMENT_LEFT,130,17,UI.MINT)
	board.draw_string(UI.body(),center+Vector2(24,81),consume,HORIZONTAL_ALIGNMENT_RIGHT,130,17,UI.DANGER)
