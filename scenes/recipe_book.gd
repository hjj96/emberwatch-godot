extends Control
## Browsing and pinning a route never spends the player’s cards.
const LANG = preload("res://scenes/language.gd")
signal closed

const UI = preload("res://scenes/ember_ui.gd")
const PATH = preload("res://scenes/reward_path.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const RULES = preload("res://scenes/tower_recipes.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
const UPGRADES = preload("res://scenes/rig_upgrades.gd")
const DEMO = preload("res://scenes/forge_demo.gd")
const DESIGN := Vector2(1440,810)
const FILTERS := ["Все", "Основы", "1 слияние", "2 слияния", "3 слияния"]
const BRASS := Color("#384754")

var game: Node3D
var active: int = 1
var _catalog: Dictionary
var _balance: Dictionary
var _icons := {}
var _tiles := {}
var _filters: Array[Button] = []
var _visible_ids: Array[int] = []
var _window: Panel
var _scroll: ScrollContainer
var _page: Panel
var _preview: Button
var _stage: Control
var _goal: Button
var _route: Array = []
var _routes: Array = []
var _path := PATH.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catalog = game.battle_forge.combat.rules.catalog if game else RULES.new().catalog
	_balance = game.build.upgrades.config if game else UPGRADES.BALANCE.artillery()
	if not game: LANG.localize_rows(_balance)
	for id in _catalog:
		_icons[id] = load("res://assets/forge/%d.webp" % id)
	var shade := ColorRect.new()
	shade.color = Color("#060e1ac4")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window = Panel.new()
	_window.add_theme_stylebox_override("panel",UI.oak_box())
	_place(self,_window,Rect2(0,0,1360,750))
	resized.connect(_fit)
	_fit()
	_label(_window, Rect2(34,12,312,52), LANG.t("ЖУРНАЛ РЕЦЕПТОВ"), 31, UI.GOLD, false, true)
	_label(_window, Rect2(362,14,158,50), LANG.t("%d башен") % _catalog.size(), 19, UI.MUTED)
	_goal = _button(_window, Rect2(534,16,360,42),"",_show_goal)
	_goal.clip_text = true
	_preview = _button(_window, Rect2(908,16,222,42), LANG.t("Посмотреть атаку"), _play)
	UI.button(_preview,true,17,true)
	_button(_window, Rect2(1140,16,188,42), LANG.t("Закрыть   ·   Esc"), func(): closed.emit())
	_rule(_window,Rect2(24,68,1312,1),UI.LINE)
	_build_catalogue()
	_filter(-1)

func _show_goal() -> void:
	if _path.goal():
		select_tower(_path.goal())
	else:
		_filter(3)

func _pin() -> void:
	PATH.pinned = [] if _route==PATH.pinned else _route.duplicate()
	select_tower(active,_route)

func _cycle(step: int) -> void:
	select_tower(active, _routes[posmod(_routes.find(_route)+step,_routes.size())])

func _fit() -> void:
	var ratio := minf(size.x/DESIGN.x, size.y/DESIGN.y)
	_window.scale = Vector2.ONE * ratio
	_window.position = (size - _window.size * ratio) * .5
	if is_instance_valid(_stage):
		_stage.scale = Vector2.ONE * ratio
		_stage.position = (size - DESIGN * ratio) * .5

func _rule(parent: Control, rect: Rect2, tint: Color) -> void:
	var line := ColorRect.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = tint
	_place(parent,line,rect)

func _play() -> void:
	if not DEMO.supports(active) or is_instance_valid(_stage): return
	_stage = Control.new()
	add_child(_stage)
	_stage.size = DESIGN
	_fit()
	var demo := DEMO.new()
	_stage.add_child(demo)
	demo.closed.connect(_stop_preview)
	demo.start(_catalog[active])
	_window.hide()

func _stop_preview() -> void:
	_stage.hide()
	_stage.queue_free()
	_stage = null
	_window.show()

func _place(parent: Control, item: Control, rect: Rect2) -> void:
	parent.add_child(item)
	item.position = rect.position
	item.size = rect.size

func _panel(parent: Control, rect: Rect2, fill: Color, edge: Color) -> Panel:
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.box(fill,edge,10))
	_place(parent,panel,rect)
	return panel

func _label(parent: Control, rect: Rect2, value: String, px: int, tint: Color, centered := false, heading := false) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if centered: label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if heading:
		label.add_theme_font_override("font", UI.heading())
		while px > 18 and UI.heading().get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > rect.size.x:
			px -= 1
	else:
		label.add_theme_font_override("font", UI.body())
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_constant_override("line_spacing",0)
		# Titles and descriptions share fixed-size cells at every UI scale.
		while px > 14 and UI.body().get_multiline_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,rect.size.x,px).y > rect.size.y:
			px -= 1
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",tint)
	_place(parent,label,rect)
	label.text = value
	return label

func _button(parent: Control, rect: Rect2, value: String, action: Callable) -> Button:
	var button := Button.new()
	UI.button(button,false,16,true)
	button.text = value
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	_place(parent,button,rect)
	return button

func _icon(parent: Control, rect: Rect2, id: int) -> void:
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = _icons[id]
	_place(parent,icon,rect)

func _tile(parent: Control, rect: Rect2, id: int, accent := false, route := []) -> Button:
	var button := _button(parent,rect,"",select_tower.bind(id,route))
	var width := rect.size.x
	var height := rect.size.y
	var side := minf(height - 6, 62)
	var title: String = _catalog[id].name
	button.tooltip_text = title
	_icon(button,Rect2(4,(height-side)*.5,side,side),id)
	_label(button,Rect2(side+10,1,width-side-16,height-2),title,16,UI.GOLD if accent else UI.TEXT)
	button.add_theme_stylebox_override("normal",UI.box(BRASS if accent else UI.PANEL, UI.GOLD if accent else UI.LINE,7))
	button.add_theme_stylebox_override("hover",UI.box(UI.RAISED,UI.GOLD,7,0,0,2))
	button.add_theme_stylebox_override("pressed",UI.box(UI.INK,UI.MINT,7,0,0,2))
	return button

func _shelf() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var bar := scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll",UI.box(UI.INK,UI.LINE,5,5,0))
	bar.add_theme_stylebox_override("grabber",UI.box(UI.LINE,UI.RAISED,5,5,9))
	bar.add_theme_stylebox_override("grabber_highlight",UI.box(UI.GOLD,UI.LINE,5,5,9))
	bar.add_theme_stylebox_override("grabber_pressed",UI.box(UI.MINT,UI.GOLD,5,5,9))
	return scroll

func _build_catalogue() -> void:
	var x := 24
	for index in FILTERS.size():
		var width: int = [68,91,109,109,109][index]
		var tab := _button(_window,Rect2(x,82,width,40),LANG.t(FILTERS[index]),_filter.bind(index-1))
		tab.add_theme_font_override("font",UI.body())
		tab.add_theme_font_size_override("font_size",15)
		_filters.append(tab)
		x += width + 6
	_scroll = _shelf()
	_place(_window,_scroll,Rect2(24,136,516,590))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	_scroll.add_child(grid)
	for id in _catalog:
		var tile := _tile(grid,Rect2(0,0,242,66),id)
		tile.custom_minimum_size = Vector2(242,66)
		_tiles[id] = tile

func _filter(depth: int, preferred := []) -> void:
	_visible_ids.clear()
	for id in _catalog:
		var show_id := depth < 0 or RECIPES.chain(id).size()-1 == depth
		_tiles[id].visible = show_id
		if show_id: _visible_ids.append(id)
	for i in _filters.size():
		var chosen := i == depth+1
		var tab := _filters[i]
		tab.add_theme_stylebox_override("normal",UI.box(UI.GOLD if chosen else UI.INK,UI.MINT if chosen else UI.LINE,7,4,0))
		tab.add_theme_color_override("font_color",UI.INK if chosen else UI.TEXT)
		tab.add_theme_stylebox_override("hover",UI.box(UI.RAISED,UI.GOLD,7,4,0))
		tab.add_theme_color_override("font_hover_color",UI.MINT)
	_scroll.scroll_vertical = 0
	if not _visible_ids.is_empty():
		select_tower(active if active in _visible_ids else _visible_ids[0],preferred)

func select_tower(id: int, preferred := []) -> void:
	if not _catalog.has(id): return
	_tiles[active].add_theme_stylebox_override("normal",UI.box(UI.PANEL,UI.LINE,7))
	active = id
	_preview.visible = DEMO.supports(id)
	if id not in _visible_ids:
		_filter(-1,preferred)
		return
	_goal.text = LANG.t("Выбрать цель IV") if not _path.goal() else LANG.t("Цель · %s") % _catalog[_path.goal()].name
	_tiles[id].add_theme_stylebox_override("normal",UI.box(BRASS,UI.GOLD,7,0,0,2))
	_reveal_active.call_deferred(id)
	if is_instance_valid(_page):
		_page.hide()
		_page.queue_free()
	_page = _panel(_window,Rect2(554,82,782,644),Color(UI.PANEL,.90),UI.LINE)
	var data: Dictionary = _catalog[id]
	var art := _panel(_page,Rect2(20,18,176,168),UI.INK,UI.LINE)
	_icon(art,Rect2(4,0,168,168),id)
	var tier:=LANG.t("УР. %d")%RECIPES.chain(id).size()
	var role := "№ %02d  ·  %s  ·  %s" % [id,tier,data.role]
	if COMBAT.RESONANCE.LIMIT.has(id):
		role += "  ·  " + LANG.t("до %d целей за атаку") % COMBAT.RESONANCE.LIMIT[id]
	_label(_page,Rect2(216,14,548,28),role,17,UI.MINT)
	_label(_page,Rect2(216,40,548,44),data.name.to_upper(),31,UI.GOLD,false,true)
	_label(_page,Rect2(216,83,546,104),data.effect,17,UI.TEXT)
	_draw_stats(id)
	if id in RECIPES.BASES:
		_draw_base(id)
	else:
		_routes = RECIPES.routes(id)
		_route = _default_route(preferred)
		_draw_steps(id)

func _default_route(preferred: Array) -> Array:
	if preferred in _routes: return preferred
	if PATH.pinned in _routes: return PATH.pinned
	var best: Array = _routes.front()
	if not game or _routes.size()==1: return best
	var tier := 0
	for rig: Dictionary in game.build.records.values():
		if rig.get("hp",0)<=0: continue
		for route: Array in _routes:
			var step := route.find(rig.get("forge_id",0))+1
			if step>tier and step<route.size():
				tier = step
				best = route
	return best

func _reveal_active(id: int) -> void:
	# Several key events can arrive before the grid has finished laying out.
	if is_visible_in_tree() and id == active: _scroll.ensure_control_visible(_tiles[id])

func _number(value: float) -> String:
	return LANG.decimal(str(snappedf(value,.01)))

func _draw_stats(id: int) -> void:
	var damage: String
	var interval: float
	var reach: float
	if id <= 3:
		var kind: String = ["turret","catapult","cannon"][id-1]
		var profile: Dictionary = _balance[kind].base
		if id == 2:
			var full := int(profile.base + profile.impact)
			damage = "%d–%d / %d–%d" % [UPGRADES.base_damage(profile.base),UPGRADES.base_damage(full),
				UPGRADES.base_damage(UPGRADES.runner_damage(profile.base)),UPGRADES.base_damage(UPGRADES.runner_damage(full))]
		elif id == 1:
			damage = "%d / %d" % [UPGRADES.base_damage(profile.damage),UPGRADES.base_damage(UPGRADES.runner_damage(profile.damage))]
		else:
			damage = str(UPGRADES.base_damage(profile.damage))
		interval = UPGRADES.base_interval(profile.interval)
		reach = profile.max if id == 2 else profile.range
	else:
		var attack: Array = COMBAT.ATTACKS[id]
		damage = str(UPGRADES.base_damage(attack[1]))
		if id in COMBAT.MOTION.BURSTS:
			damage="%d × %s"%[COMBAT.MOTION.BURSTS[id],damage]
		interval = UPGRADES.base_interval(attack[2])
		reach = attack[3]
	reach = UPGRADES.base_range(reach)
	var strip := _panel(_page,Rect2(20,200,742,68),UI.INK,UI.LINE)
	var titles := [LANG.t("Базовый урон"),LANG.t("Интервал"),LANG.t("Дальность"),LANG.t("Цели")]
	if id in [1,2]: titles[0] = LANG.t("Урон  ·  орк / бегун")
	if id in COMBAT.ICE_TOWERS:
		titles[0] = LANG.t("Замедление")
		var duration := COMBAT.SHELL_SECONDS if id == 53 else COMBAT.ICE_SECONDS
		damage = "%d%% · "%COMBAT.ICE_TOWERS[id] + _number(duration) + LANG.t(" с")
	elif id in COMBAT.FIRE_TOWERS:
		titles[0] = LANG.t("Уязвимость")
		damage = "+%d%% · "%COMBAT.FIRE_TOWERS[id] + _number(COMBAT.BURN_SECONDS) + LANG.t(" с")
	var stats := [damage,_number(interval)+LANG.t(" с"),_number(reach)+LANG.t(" м"),LANG.t("Земля и воздух")]
	for i in stats.size():
		if i > 0: _rule(strip,Rect2(i*185,13,1,42),UI.LINE)
		_label(strip,Rect2(i*185,5,185,24),titles[i],15,UI.MUTED,true)
		_label(strip,Rect2(i*185,29,185,32),stats[i],20,UI.TEXT,true)

func _draw_steps(id: int) -> void:
	_label(_page,Rect2(20,278,194,36),LANG.t("КАК СОБРАТЬ"),23,UI.GOLD,false,true)
	if _routes.size()>1:
		_button(_page,Rect2(225,278,42,36),"‹",_cycle.bind(-1))
		_label(_page,Rect2(269,278,148,36),LANG.t("Путь %d / %d")%[_routes.find(_route)+1,_routes.size()],17,UI.TEXT,true)
		_button(_page,Rect2(420,278,42,36),"›",_cycle.bind(1))
	var final := _route.size()==4
	if final:
		var chosen := _route==PATH.pinned
		var pin := _button(_page,Rect2(536,278,226,36),LANG.t("Убрать цель") if chosen else LANG.t("Хочу собрать"),_pin)
		UI.button(pin,not chosen,16,true)
	var heads := [LANG.t("На поле"),LANG.t("Добавить"),LANG.t("Результат")]
	for i in heads.size():
		_label(_page,Rect2(20+i*258,317,226,28),heads[i],16,UI.MUTED,true)
	var state := PATH.progress(game.battle_forge if game else null,_route)
	for step in range(1,_route.size()):
		var result: int = _route[step]
		var source: int = _route[step-1]
		var card := RECIPES.ingredient(source,result)
		var y := 352+(step-1)*80
		_tile(_page,Rect2(20,y,226,70),source,state.step==step,_route.slice(0,step))
		_label(_page,Rect2(246,y,32,70),"+",25,UI.GOLD,true)
		_tile(_page,Rect2(278,y,226,70),card,card==state.need and step>=state.step)
		_label(_page,Rect2(504,y,32,70),"=",25,UI.GOLD,true)
		_tile(_page,Rect2(536,y,226,70),result,result==id,_route.slice(0,step+1))
		if step<state.step: _rule(_page,Rect2(13,y+2,4,66),UI.MINT)
	if final:
		var hint := LANG.t("Закрепи путь, чтобы чаще получать нужные карты.")
		if _route==PATH.pinned:
			hint = _path.summary(game.battle_forge) if game else LANG.t("Цель закреплена для следующего забега")
		_label(_page,Rect2(20,590,742,40),hint,17,UI.MINT,true)
	else:
		_label(_page,Rect2(20,516,742,32),LANG.t("Следующее слияние"),18,UI.MINT)
		var x := 20
		for card in RECIPES.BASES:
			var output := RECIPES.result(id,card)
			if not output: continue
			_tile(_page,Rect2(x,554,238,66),output,false,_route+[output])
			x+=250

func _draw_base(id: int) -> void:
	_label(_page,Rect2(20,278,742,36),LANG.t("БАЗОВАЯ БАШНЯ"),23,UI.GOLD,false,true)
	_label(_page,Rect2(20,321,742,60),LANG.t("Наведи прицел на землю и нажми цифру карты над шкалой опыта. Поверни силуэт колёсиком. Левая кнопка мыши ставит башню, правая отменяет установку."),17,UI.TEXT)
	_label(_page,Rect2(20,392,742,34),LANG.t("Рецепты с этой башней"),19,UI.MINT)
	var scroll := _shelf()
	_place(_page,scroll,Rect2(20,438,742,188))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	scroll.add_child(grid)
	for result in RECIPES.PAIRS:
		for route: Array in RECIPES.routes(result):
			var source: int=route[-2]
			if id!=source and id!=RECIPES.ingredient(source,result): continue
			var tile := _tile(grid,Rect2(0,0,234,84),result,false,route)
			tile.custom_minimum_size = Vector2(234,84)
			break

func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed: return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if key == KEY_TAB and (game or event.alt_pressed): return
	if is_instance_valid(_stage):
		if key in [KEY_ESCAPE,KEY_TAB] and not event.echo:
			get_viewport().set_input_as_handled()
			_stop_preview()
		return
	var index := _visible_ids.find(active)
	match key:
		KEY_ESCAPE, KEY_TAB:
			get_viewport().set_input_as_handled()
			if not event.echo: closed.emit()
			return
		KEY_LEFT: index -= 1
		KEY_RIGHT: index += 1
		KEY_UP: index -= 2
		KEY_DOWN: index += 2
		KEY_PAGEUP: index -= 16
		KEY_PAGEDOWN: index += 16
		KEY_HOME: index = 0
		KEY_END: index = _visible_ids.size()-1
		_: return
	get_viewport().set_input_as_handled()
	if not _visible_ids.is_empty():
		select_tower(_visible_ids[clampi(index,0,_visible_ids.size()-1)])
