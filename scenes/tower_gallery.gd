extends Control
## Read-only tower gallery, shared by the main menu and the paused battle.
const LANG = preload("res://scenes/language.gd")
signal closed

const UI = preload("res://scenes/ember_ui.gd")
const LEVELS = preload("res://scenes/tower_levels.gd")
const RULES = preload("res://scenes/tower_catalog.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
const UPGRADES = preload("res://scenes/rig_upgrades.gd")
const DEMO = preload("res://scenes/forge_demo.gd")
const DESIGN := Vector2(1440,810)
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
var _steps: Array[Button] = []
var _next: Label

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
	_label(_window, Rect2(34,12,312,52), LANG.t("Башни и уровни").to_upper(), 31, UI.GOLD, false, true)
	_label(_window, Rect2(362,14,158,50), LANG.t("%d башен") % _catalog.size(), 19, UI.MUTED)
	_label(_window, Rect2(516,14,376,50), LANG.t("%d основ · %d уровней") % [LEVELS.BASES.size(), LEVELS.MAX_LEVEL], 19, UI.MINT)
	_preview = _button(_window, Rect2(908,16,222,42), LANG.t("Посмотреть атаку"), _play)
	UI.button(_preview,true,17,true)
	_button(_window, Rect2(1140,16,188,42), LANG.t("Закрыть   ·   Esc"), func(): closed.emit())
	_rule(_window,Rect2(24,68,1312,1),UI.LINE)
	_build_catalogue()
	_filter(0)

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

func _icon(parent: Control, rect: Rect2, texture: Texture2D) -> void:
	var icon := TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = texture
	_place(parent,icon,rect)

func _tile(parent: Control, rect: Rect2, id: int, step := false) -> Button:
	var button := _button(parent,rect,"",select_tower.bind(id))
	var title: String = _catalog[id].name
	var tier := LANG.t("УР. %d") % LEVELS.level(id)
	button.tooltip_text = "%s · %s" % [title,tier]
	button.accessibility_name = button.tooltip_text
	if step:
		_label(button,Rect2(4,4,134,24),tier,16,UI.MINT,true)
		_icon(button,Rect2(25,28,92,92),_icons[id])
		_label(button,Rect2(6,121,130,48),title,16,UI.TEXT,true)
	else:
		_icon(button,Rect2(4,3,60,60),_icons[id])
		_label(button,Rect2(72,2,164,21),tier,14,UI.MUTED)
		_label(button,Rect2(72,22,164,42),title,16,UI.TEXT)
	var accent := step and id == active
	button.add_theme_stylebox_override("normal",UI.box(BRASS if accent else UI.PANEL, UI.GOLD if accent else UI.LINE,7,0,0,2 if accent else 1))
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
	for level in LEVELS.MAX_LEVEL+1:
		var caption := LANG.t("Все") if level == 0 else LANG.t("УР. %d") % level
		var tab := _button(_window,Rect2(24+level*87,82,81,40),caption,_filter.bind(level))
		tab.add_theme_constant_override("outline_size",0)
		_filters.append(tab)
	_scroll = _shelf()
	_place(_window,_scroll,Rect2(24,136,516,590))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	_scroll.add_child(grid)
	# Keep the same row order across all level filters.
	for line in LEVELS.LINES:
		for id in line:
			var tile := _tile(grid,Rect2(0,0,242,66),id)
			tile.custom_minimum_size = Vector2(242,66)
			_tiles[id] = tile

func _filter(level: int) -> void:
	_visible_ids.clear()
	for id in _tiles:
		var show_id := level == 0 or LEVELS.level(id) == level
		_tiles[id].visible = show_id
		if show_id: _visible_ids.append(id)
	for i in _filters.size():
		var chosen := i == level
		var tab := _filters[i]
		tab.add_theme_stylebox_override("normal",UI.box(UI.GOLD if chosen else UI.INK,UI.MINT if chosen else UI.LINE,7,4,0))
		tab.add_theme_color_override("font_color",UI.INK if chosen else UI.TEXT)
		tab.add_theme_stylebox_override("hover",UI.box(UI.RAISED,UI.GOLD,7,4,0))
		tab.add_theme_color_override("font_hover_color",UI.MINT)
	select_tower(active if level == 0 else LEVELS.line(active)[level-1])

func select_tower(id: int) -> void:
	if not _catalog.has(id): return
	_tiles[active].add_theme_stylebox_override("normal",UI.box(UI.PANEL,UI.LINE,7))
	active = id
	_preview.visible = DEMO.supports(id)
	if id not in _visible_ids:
		_filter(LEVELS.level(id))
		return
	_tiles[id].add_theme_stylebox_override("normal",UI.box(BRASS,UI.GOLD,7,0,0,2))
	if is_instance_valid(_page):
		_page.hide()
		_page.queue_free()
	_page = _panel(_window,Rect2(554,82,782,644),Color(UI.PANEL,.90),UI.LINE)
	var data: Dictionary = _catalog[id]
	var art := _panel(_page,Rect2(20,18,176,168),UI.INK,UI.LINE)
	_icon(art,Rect2(4,0,168,168),_icons[id])
	var tier:=LANG.t("УР. %d")%LEVELS.level(id)
	var role := "№ %02d  ·  %s  ·  %s" % [id,tier,data.role]
	if id in [75,85]:
		role += "  ·  " + LANG.t("урон по %d целям") % COMBAT.RESONANCE.LIMIT[id]
	elif COMBAT.RESONANCE.LIMIT.has(id):
		role += "  ·  " + LANG.t("до %d целей за атаку") % COMBAT.RESONANCE.LIMIT[id]
	_label(_page,Rect2(216,14,548,28),role,17,UI.MINT)
	_label(_page,Rect2(216,40,548,44),data.name.to_upper(),31,UI.GOLD,false,true)
	var description: String = data.effect
	if id in COMBAT.BALANCE.METEOR_FIRE:
		description += "\n" + LANG.t("Уязвимость +%d%% на %s с. Раз в секунду от +%d к удару.") % [
			COMBAT.BALANCE.METEOR_FIRE[id],_number(COMBAT.BURN_SECONDS),COMBAT.BALANCE.support_minimum(id,{})]
	elif id in COMBAT.BALANCE.MIXED_ICE:
		description += "\n" + LANG.t("Замедление %d%% на %s с у цели и на %s с у соседей. Раскол +%d%%.") % [
			COMBAT.BALANCE.MIXED_ICE[id],_number(COMBAT.SHELL_SECONDS),
			_number(COMBAT.ICE_SECONDS),COMBAT.BALANCE.MIXED_SHATTER[id]]
	_label(_page,Rect2(216,83,546,104),description,17,UI.TEXT)
	_draw_stats(id)
	_draw_steps(id)
	# Filtering resizes the grid. Reveal only the latest selection once
	# the scroll range and the tile positions have both been updated.
	await get_tree().process_frame
	if _window.is_visible_in_tree() and id == active:
		_scroll.ensure_control_visible(_tiles[active])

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
		var count := COMBAT.projectile_count(id)
		if count>1: damage="%d × %s"%[count,damage]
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
	_label(_page,Rect2(20,280,742,36),LANG.t("Развитие башни").to_upper(),23,UI.GOLD,false,true)
	_steps.clear()
	for tower in LEVELS.line(id):
		var x := 20 + _steps.size()*150
		_steps.append(_tile(_page,Rect2(x,324,142,174),tower,true))
	var following := LEVELS.next(id)
	var title := LANG.t("Максимальный уровень")
	if following:
		var data: Dictionary = _catalog[following]
		title = "%s  ·  %s" % [LANG.t("Следующий уровень"),data.name]
		if data.role != data.name: title += "  ·  " + data.role
	_next = _label(_page,Rect2(20,509,742,50),title,19,UI.MINT)
	if not following:
		_label(_page,Rect2(20,562,742,62),LANG.t("Усиливай характеристики этой башни или повышай уровень других башен."),18,UI.TEXT)
		return
	_icon(_page,Rect2(20,562,62,62),preload("res://assets/rewards/level.svg"))
	_label(_page,Rect2(94,562,668,30),LANG.t("Наведи прицел на башню и нажми цифру подсвеченной карты."),17,UI.TEXT)
	_label(_page,Rect2(94,594,668,30),LANG.t("Уровень башни")+" +1   ·   "+LANG.t("ЛКМ · Повысить уровень   ПКМ · Отменить"),17,UI.GOLD)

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
