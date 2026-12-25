extends Control
## Read-only catalogue. The run owns the pause, mouse and inventory.
signal closed

const UI = preload("res://scenes/ember_ui.gd")
const RECIPES = preload("res://scenes/fusion_recipes.gd")
const RULES = preload("res://scenes/tower_recipes.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
const UPGRADES = preload("res://scenes/rig_upgrades.gd")
const DEMO = preload("res://scenes/forge_demo.gd")
const DESIGN := Vector2(1440,810)
const FILTERS := ["Все", "Основы", "1 слияние", "2 слияния", "3 слияния"]
const BRASS := Color("#4b3826")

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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catalog = game.battle_forge.combat.rules.catalog if game else RULES.new().catalog
	_balance = game.build.upgrades.config if game else JSON.parse_string(FileAccess.get_file_as_string("res://data/artillery-v430.json")).balance
	for id in _catalog:
		_icons[id] = load("res://assets/forge/%d.webp" % id)
	var shade := ColorRect.new()
	shade.color = Color("#060f19c9")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window = _panel(self, Rect2(0,0,1360,750), UI.INK, UI.LINE)
	resized.connect(_fit)
	_fit()
	_label(_window, Rect2(24,12,312,52), "КНИГА РЕЦЕПТОВ", 34, UI.GOLD, false, true)
	_label(_window, Rect2(344,14,140,50), "%d башен" % _catalog.size(), 19, UI.MUTED)
	_preview = _button(_window, Rect2(908,16,222,42), "Посмотреть атаку", _play)
	_button(_window, Rect2(1148,16,188,42), "Закрыть   ·   Esc", func(): closed.emit())
	_build_catalogue()
	_filter(-1)

func _fit() -> void:
	var ratio := minf(size.x/DESIGN.x, size.y/DESIGN.y)
	_window.scale = Vector2.ONE * ratio
	_window.position = (size - _window.size * ratio) * .5
	if is_instance_valid(_stage):
		_stage.scale = Vector2.ONE * ratio
		_stage.position = (size - DESIGN * ratio) * .5

func _rule(parent: Control, rect: Rect2, tint: Color) -> void:
	var line := ColorRect.new()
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
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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

func _tile(parent: Control, rect: Rect2, id: int, accent := false) -> Button:
	var button := _button(parent,rect,"",select_tower.bind(id))
	var width := rect.size.x
	var height := rect.size.y
	var side := minf(height - 6, 62)
	var title: String = _catalog[id].name
	button.tooltip_text = title
	_icon(button,Rect2(4,(height-side)*.5,side,side),id)
	_label(button,Rect2(side+10,1,width-side-16,height-2),title,16,UI.GOLD if accent else UI.TEXT)
	button.add_theme_stylebox_override("normal",UI.box(BRASS if accent else UI.PANEL, UI.GOLD if accent else UI.LINE,7))
	return button

func _build_catalogue() -> void:
	var x := 24
	for index in FILTERS.size():
		var width: int = [68,91,109,109,109][index]
		_filters.append(_button(_window,Rect2(x,82,width,40),FILTERS[index],_filter.bind(index-1)))
		x += width + 6
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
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

func _filter(depth: int) -> void:
	_visible_ids.clear()
	for id in _catalog:
		var show_id := depth < 0 or RECIPES.chain(id).size()-1 == depth
		_tiles[id].visible = show_id
		if show_id: _visible_ids.append(id)
	for i in _filters.size():
		var chosen := i == depth+1
		_filters[i].add_theme_stylebox_override("normal",UI.box(UI.RAISED if chosen else UI.INK,UI.MINT if chosen else UI.LINE,7))
		_filters[i].add_theme_color_override("font_color",UI.MINT if chosen else UI.MUTED)
	_scroll.scroll_vertical = 0
	if not _visible_ids.is_empty():
		select_tower(active if active in _visible_ids else _visible_ids[0])

func select_tower(id: int) -> void:
	if not _catalog.has(id): return
	_tiles[active].add_theme_stylebox_override("normal",UI.box(UI.PANEL,UI.LINE,7))
	active = id
	_preview.visible = DEMO.supports(id)
	if id not in _visible_ids:
		_filter(-1)
		return
	_tiles[id].add_theme_stylebox_override("normal",UI.box(BRASS,UI.GOLD,7,0,0,2))
	_reveal_active.call_deferred(id)
	if is_instance_valid(_page):
		_page.hide()
		_page.queue_free()
	_page = _panel(_window,Rect2(554,82,782,644),UI.PANEL,UI.LINE)
	var data: Dictionary = _catalog[id]
	var art := _panel(_page,Rect2(20,18,176,168),UI.INK,UI.LINE)
	_icon(art,Rect2(4,0,168,168),id)
	_label(_page,Rect2(216,14,548,28),"№ %02d    ·    %s" % [id,data.role],17,UI.MINT)
	_label(_page,Rect2(216,40,548,44),data.name.to_upper(),31,UI.GOLD,false,true)
	_label(_page,Rect2(216,83,546,104),data.effect,17,UI.TEXT)
	_draw_stats(id)
	if id in RECIPES.BASES:
		_draw_base(id)
	else:
		_draw_steps(id)

func _reveal_active(id: int) -> void:
	# Several key events can arrive before the grid has finished laying out.
	if is_visible_in_tree() and id == active: _scroll.ensure_control_visible(_tiles[id])

func _number(value: float) -> String:
	return str(snappedf(value,.01)).replace(".",",")

func _draw_stats(id: int) -> void:
	var damage: String
	var interval: float
	var reach: float
	var air := id in COMBAT.AIR_TARGETS
	if id <= 3:
		var kind: String = ["turret","catapult","cannon"][id-1]
		var profile: Dictionary = _balance[kind].base
		if id == 2:
			var full := int(profile.base + profile.impact)
			damage = "%d–%d / %d–%d" % [profile.base,full,UPGRADES.runner_damage(profile.base),UPGRADES.runner_damage(full)]
		elif id == 1:
			damage = "%d / %d" % [profile.damage,UPGRADES.runner_damage(profile.damage)]
		else:
			damage = str(int(profile.damage))
		interval = profile.interval
		reach = profile.max if id == 2 else profile.range
		air = profile.get("flying",false)
	else:
		var attack: Array = COMBAT.ATTACKS[id]
		damage = str(attack[1])
		interval = attack[2]
		reach = attack[3]
	var strip := _panel(_page,Rect2(20,200,742,68),UI.INK,UI.LINE)
	var titles := ["Базовый урон","Интервал","Дальность","Цели"]
	if id in [1,2]: titles[0] = "Урон  ·  орк / бегун"
	var stats := [damage,_number(interval)+" с",_number(reach)+" м","Земля и воздух" if air else "Земля"]
	for i in stats.size():
		_label(strip,Rect2(i*185,5,185,24),titles[i],15,UI.MUTED,true)
		_label(strip,Rect2(i*185,29,185,32),stats[i],20,UI.TEXT,true)

func _draw_steps(id: int) -> void:
	var chain := RECIPES.chain(id)
	_label(_page,Rect2(20,278,742,36),"КАК СОБРАТЬ",23,UI.GOLD,false,true)
	var heads := ["На поле","Из инвентаря","Результат"]
	for i in heads.size():
		_label(_page,Rect2(20+i*258,317,226,28),heads[i],16,UI.MUTED,true)
	for step in range(1,chain.size()):
		var result: int = chain[step]
		var pair: Array = RECIPES.PAIRS[result]
		var y := 352+(step-1)*80
		_tile(_page,Rect2(20,y,226,70),pair[0])
		_label(_page,Rect2(246,y,32,70),"+",25,UI.GOLD,true)
		_tile(_page,Rect2(278,y,226,70),pair[1])
		_label(_page,Rect2(504,y,32,70),"=",25,UI.GOLD,true)
		_tile(_page,Rect2(536,y,226,70),result,result == id)
	_label(_page,Rect2(20,590,742,40),"Улучшение   ·   Наведи прицел на башню и нажми F для выбора карты.",17,UI.MINT,true)

func _draw_base(id: int) -> void:
	_label(_page,Rect2(20,278,742,36),"БАЗОВАЯ БАШНЯ",23,UI.GOLD,false,true)
	_label(_page,Rect2(20,321,742,60),"Наведи прицел на землю, нажми F и цифру карты. Поверни силуэт колёсиком и поставь башню левой кнопкой мыши. Правая кнопка отменяет установку.",17,UI.TEXT)
	_label(_page,Rect2(20,392,742,34),"Рецепты с этой башней",19,UI.MINT)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(_page,scroll,Rect2(20,438,742,188))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	scroll.add_child(grid)
	for result in RECIPES.PAIRS:
		if id not in RECIPES.PAIRS[result]: continue
		var tile := _tile(grid,Rect2(0,0,234,84),result)
		tile.custom_minimum_size = Vector2(234,84)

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
