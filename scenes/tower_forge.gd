extends Control
## Recipe book and the workbench used both in training and during a run.
const LANG = preload("res://scenes/language.gd")
signal closed
signal cards_chosen(index: int)
signal deployed(layout: String, id: int, alternate: bool)
signal new_tower
var battle_mode := false
var battle_bonuses := {}
const UPGRADES = preload("res://scenes/rig_upgrades.gd")
var _bolt_profile := {}
var _bonus_line: Label
var _hand := {}
var _offers: Array[PackedStringArray] = []
var _rig_name := ""
var _refitting := false
var _battle_base := "B"
var _draft: Control
var _offer_button: Button
var _build_button: Button
var _offer_cards: Array[Button] = []
var _offer_title: Label
const RULES = preload("res://scenes/tower_recipes.gd")
const DEMO = preload("res://scenes/forge_demo.gd")
const COMBAT = preload("res://scenes/forge_combat.gd")
const HEAVY = preload("res://scenes/heavy_rigs.gd")
const SAVE_VERSION := 2
const UI = preload("res://scenes/ember_ui.gd")
const LEVEL_STATS := {"damage":"Урон", "rate":"Скорострельность", "range":"Дальность"}
const SAVE := "user://tower_forge.cfg"
const NAMES := {"B":"Баллиста", "K":"Катапульта", "P":"Пушка", "Y":"Яд", "M":"Магия", "L":"Молния", "F":"Огонь", "I":"Заморозка", "D":"Дискомёт", "C":"Боевой колокол"}
const BONUSES := {"B":"Скорострельность", "K":"Область удара", "P":"Прямой урон", "Y":"Яд", "M":"Повтор", "L":"Разряд", "F":"Поджог", "I":"Холод", "D":"Возвратный диск", "C":"Удар по кромке"}
const HUES := {"B":"ffd093", "K":"ffb778", "P":"ffcf96", "Y":"baef72", "M":"ce9aff", "L":"74dcff", "F":"ff9164", "I":"bdefff", "D":"62e9ff", "C":"ffd464"}
const INK := UI.TEXT
const MUTED := UI.MUTED
const GOLD := UI.GOLD
const MINT := UI.MINT
const LINE := UI.LINE
const PAPER := UI.PANEL
const RAISED := UI.RAISED
const BRASS := Color("#733b16")
# The crafting hint explicitly calls out green cells.
const GUIDE_FILL := Color("#304321")
const GUIDE_EDGE := Color("#c4e57b")
const DARK := UI.INK

var rules := RULES.new()
var board := "....B...."
var held := ""
var seen := {1:true, 2:true, 3:true}
# Positive numbers are the standard patterns, negative numbers their corner variants.
var learned := {1:true, 2:true, 3:true}
var _demo_button: Button
var _demo: Control
var _chime: AudioStreamPlayer
var _pulse: Tween
var target := 0
var active := 1
var alternate := false
var reveal := false
var preview_id := 0
var path := SAVE
var _root: Control
var _bench: Control
var _book: Control
var _cards := {}
var _textures := {}
var _cells: Array[Button] = []
var _tiles: Array[Button] = []
var _legends: Label
var _choices: Array[Button] = []
var _result: TextureRect
var _dial: Control
var _targets: Label
var _heading: Label
var _role: Label
var _effect: Label
var _tip: Label
var _status: Label
var _guide: Label
var _progress: Label
var _limit: Label
var _extras: Label
var _modes: Label
var _variant: Button
var _switch: Button
var _spoilers: Button
var _clue: Label
var _hits: Array[Dictionary] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = DARK
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame := Panel.new()
	frame.add_theme_stylebox_override("panel",UI.oak_box())
	_root = _place(self, frame, Rect2(0,0,1440,810))
	resized.connect(_fit)
	_fit()
	var cfg := ConfigFile.new()
	if cfg.load(path) == OK:
		var legacy: bool = cfg.get_value("collection", "version", 1) == 1
		var forms = cfg.get_value("collection", "forms", [])
		if forms is Array:
			for key in forms:
				if key is not int or not rules.catalog.has(absi(key)):
					continue
				# The original #19 unlocked the retired harpoon, not the Tesla coil.
				if legacy and absi(key) == 19:
					continue
				if key > 0 or rules.catalog[-key].has("alternate"):
					seen[absi(key)] = true
					learned[key] = true
	_chime = AudioStreamPlayer.new()
	_chime.stream = preload("res://assets/siege_audio/runeSeat.wav")
	_chime.volume_db = -9.0
	add_child(_chime)
	for id in rules.catalog:
		_textures[id] = load("res://assets/forge/%d.webp" % id)
	for key in RULES.DECK:
		_textures[key] = _textures[RULES.CENTER_IDS[key]] if RULES.CENTER_IDS.has(key) else load("res://assets/forge/%s.webp" % key)
	_label(_root, Rect2(48,22,248,52), LANG.t("КУЗНИЦА"), 36, GOLD, true)
	_rule(_root, Rect2(275,28,2,40), LINE)
	_progress = _label(_root, Rect2(304,24,550,50), "", 20, MUTED)
	_switch = _button(_root, Rect2(929,24,259,50), LANG.t("Книга башен"), _toggle_book)
	_button(_root, Rect2(1203,24,188,50), LANG.t("Назад   ·   Esc"), _back)
	_rule(_root, Rect2(48,86,1343,1), LINE)
	_bench = _place(_root, Control.new(), Rect2(0,90,1440,710))
	_book = _place(_root, Control.new(), Rect2(0,90,1440,710))
	_book.hide()
	_build_bench()
	_build_book()
	if battle_mode:
		_build_battle_controls()
	_refresh()
	if battle_mode and not _offers.is_empty():
		_show_draft()
	else:
		_cards.I.grab_focus()

func _fit() -> void:
	var ratio := minf(size.x / 1440.0, size.y / 810.0)
	_root.scale = Vector2.ONE * ratio
	_root.position = (size - _root.size * ratio) * 0.5

func _place(parent: Control, item: Control, rect: Rect2) -> Control:
	parent.add_child(item)
	item.position = rect.position
	item.size = rect.size
	return item

func _style(bg: Color, edge: Color, wide := 1) -> StyleBoxFlat:
	return UI.box(bg, edge, 7, 0, 0, wide)

func _rule(parent: Control, rect: Rect2, tint: Color) -> void:
	var line := ColorRect.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.color = tint
	_place(parent, line, rect)

func _draw_compass(dial: Control) -> void:
	var center := dial.size * 0.5
	var color := Color(GOLD, 0.34)
	dial.draw_circle(center, 95, Color(DARK, 0.60))
	for radius in [83, 95]:
		dial.draw_arc(center, radius, 0, TAU, 96, color, 1.0, true)
	for i in 24:
		var ray := Vector2.RIGHT.rotated(TAU * i / 24.0)
		if i % 6 == 0:
			var tip := center + ray * 95
			var side := ray.orthogonal() * 4
			dial.draw_colored_polygon(PackedVector2Array([tip - ray * 9, tip + side, tip + ray * 9, tip - side]), Color(GOLD, 0.7))
		else:
			dial.draw_line(center + ray * 89, center + ray * 95, color, 1.5, true)
	for direction in [-1, 1]:
		dial.draw_line(center + Vector2(direction * 111,0), center + Vector2(direction * 215,0), color)

func _panel(rect: Rect2) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", _style(Color(PAPER,.92), LINE))
	_place(_bench, p, rect)

func _label(parent: Control, rect: Rect2, value: String, px: int, ink: Color, display := false) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", ink)
	l.add_theme_font_override("font", UI.heading() if display else UI.body())
	l.add_theme_constant_override("line_spacing", 0)
	_place(parent, l, rect)
	l.text = value
	return l

func _fit_line(label: Label, px: int) -> void:
	var font := label.get_theme_font("font")
	while px > 15 and font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > label.size.x - 2:
		px -= 1
	label.add_theme_font_size_override("font_size", px)

func _fit_copy(label: Label, px: int, height: int) -> void:
	var font := label.get_theme_font("font")
	while px > 15 and font.get_multiline_string_size(label.text,HORIZONTAL_ALIGNMENT_LEFT,label.size.x,px).y > height:
		px -= 1
	label.add_theme_font_size_override("font_size",px)

func _button(parent: Control, rect: Rect2, value: String, action: Callable) -> Button:
	var b := Button.new()
	UI.button(b, false, 19)
	b.text = value
	# Art cards need a dark surface for their labels and illustration in every state.
	if value.is_empty():
		b.add_theme_stylebox_override("normal", _style(PAPER, LINE))
		b.add_theme_stylebox_override("hover", _style(RAISED, GOLD, 2))
		b.add_theme_stylebox_override("pressed", _style(DARK, GOLD))
	b.add_theme_color_override("font_disabled_color", MUTED)
	b.add_theme_stylebox_override("disabled", _style(DARK, LINE))
	b.pressed.connect(action)
	_place(parent, b, rect)
	return b

func _picture(parent: Control, rect: Rect2, icon: Texture2D = null) -> TextureRect:
	var img := TextureRect.new()
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.texture = icon
	_place(parent, img, rect)
	return img

func _build_bench() -> void:
	_panel(Rect2(48,10,261,635))
	_label(_bench, Rect2(67,23,222,40), LANG.t("КАРТЫ"), 25, GOLD, true)
	_rule(_bench, Rect2(65,67,227,1), LINE)
	for i in RULES.DECK.length():
		var key := RULES.DECK[i]
		var b := _button(_bench, Rect2(65,80+i*55,227,50), "", _select.bind(key))
		b.name = "Card_" + key
		_picture(b, Rect2(6,2,46,46), _textures[key])
		_label(b, Rect2(56,0,116 if battle_mode else 166,50), LANG.t(NAMES[key]), 18 if battle_mode else 20, Color(HUES[key]))
		if battle_mode:
			var count := _label(b, Rect2(177,0,41,50), "", 17, INK)
			count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_cards[key] = b

	_panel(Rect2(327,10,489,635))
	_label(_bench, Rect2(355,23,292,40), LANG.t("ВЕРСТАК"), 25, GOLD, true)
	_rule(_bench, Rect2(355,67,433,1), LINE)
	_limit = _label(_bench, Rect2(603,23,185,40), "", 19, MUTED)
	_limit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for i in 9:
		var pos := Vector2(365+(i%3)*142, 84+floori(i/3.0)*142)
		var b := _button(_bench, Rect2(pos,Vector2(129,129)), "", _place_card.bind(i))
		b.name = "Cell%d" % i
		b.add_theme_font_size_override("font_size", 30)
		b.add_theme_color_override("font_color", MUTED)
		_picture(b, Rect2(7,7,115,115))
		_cells.append(b)
	_guide = _label(_bench, Rect2(355,501,433,76), "", 18, MUTED)
	_guide.add_theme_constant_override("line_spacing", 0)
	if battle_mode:
		_button(_bench, Rect2(355,584,208,44), LANG.t("Новое орудие"), func(): new_tower.emit())
	else:
		_button(_bench, Rect2(355,584,208,44), LANG.t("Сменить основу"), _cycle)
	_button(_bench, Rect2(576,584,211,44), LANG.t("Очистить"), _clear)

	_panel(Rect2(834,10,557,635))
	_status = _label(_bench, Rect2(860,25,291,40), "", 18, MINT)
	_demo_button = _button(_bench, Rect2(1164,22,208,46), LANG.t("Показать атаку"), _show_attack)
	_demo_button.name = "PreviewAttack"
	UI.button(_demo_button, true, 18)
	_dial = _place(_bench, Control.new(), Rect2(860,68,505,212))
	_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial.pivot_offset.x = _dial.size.x * 0.5
	_dial.draw.connect(_draw_compass.bind(_dial))
	_result = _picture(_bench, Rect2(962,68,300,212))
	_targets = _label(_bench, Rect2(860,280,505,28), "", 17, MINT)
	_targets.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rule(_bench, Rect2(860,316,505,1), LINE)
	_heading = _label(_bench, Rect2(860,324,505,43), "", 30, INK, true)
	_role = _label(_bench, Rect2(860,366,505,28), "", 19, GOLD)
	_effect = _label(_bench, Rect2(860,401,505,104), "", 18, INK)
	_effect.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_effect.add_theme_constant_override("line_spacing", 0)
	_rule(_bench, Rect2(860,511,3,72), LINE)
	_tip = _label(_bench, Rect2(878,506,487,82), "", 17, MUTED)
	_tip.add_theme_constant_override("line_spacing", 0)
	_extras = _label(_bench, Rect2(860,590,505,46), "", 17, GOLD)
	_extras.add_theme_constant_override("line_spacing", 0)
	_modes = _label(_bench, Rect2(53,653,1330,52), "", 18, MUTED)
	_variant = _button(_bench, Rect2(1100,658,290,44), LANG.t("Другая раскладка"), _swap)
	for i in 4:
		var b := _button(_bench, Rect2(508+i*218,658,210,44), "", _choose.bind(i))
		b.add_theme_font_size_override("font_size", 16)
		_choices.append(b)

func _build_book() -> void:
	_label(_book, Rect2(49,4,511,52), LANG.t("КНИГА БАШЕН"), 29, INK, true)
	_legends = _label(_book, Rect2(544,4,500,52), "", 19, GOLD)
	_legends.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_spoilers = _button(_book, Rect2(1072,4,318,48), LANG.t("Показать все рецепты"), _toggle_reveal)
	for i in rules.catalog.size():
		var id := i+1
		var legendary := RULES.is_legend(id)
		var slot := i if id <= RULES.LAST_LEGEND else i-RULES.LEGEND_COUNT
		var rect := Rect2(48+(slot%10)*135, 62+floori(slot/10.0)*53,126,49)
		if legendary:
			rect = Rect2(48+(id-RULES.FIRST_LEGEND)*270,543,261,87)
		var b := _button(_book, rect, "", _open_recipe.bind(id))
		b.name = "Tower%d" % id
		b.add_theme_font_size_override("font_size", 28)
		if legendary:
			b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
			b.add_theme_constant_override("outline_size", 1)
			_picture(b, Rect2(165,1,87,85))
			_label(b, Rect2(14,8,145,24), LANG.t("ЛЕГЕНДА   %02d") % id, 15, GOLD, true)
			_label(b, Rect2(14,31,158,50), "", 17, INK)
		else:
			_picture(b, Rect2(37,1,62,47))
			_label(b, Rect2(8,3,35,23), "%02d" % id, 16, GOLD)
		b.mouse_entered.connect(_describe.bind(i+1))
		b.focus_entered.connect(_describe.bind(i+1))
		_tiles.append(b)
	_rule(_book, Rect2(48,644,1341,52), Color(DARK,.80))
	_rule(_book, Rect2(48,644,3,52), GOLD)
	_clue = _label(_book, Rect2(66,644,1308,52), "", 19, INK)

func _describe(id: int) -> void:
	var r: Dictionary = rules.catalog[id]
	if seen.has(id) or reveal:
		var role: String = r.alternate.role if not reveal and not learned.has(id) else r.role
		_clue.text = "%02d    %s    ·    %s" % [id, r.name, role]
	else:
		_clue.text = "%02d    %s" % [id, r.clue]

func _draw_book() -> void:
	var unlocked := 0
	for i in rules.catalog.size():
		var id := i+1
		var b := _tiles[i]
		var known := seen.has(id) or reveal
		b.get_child(0).texture = _textures[id] if known else null
		b.text = "" if known else "?"
		b.tooltip_text = rules.catalog[id].name if known else LANG.t("Загадка №%d") % id
		var legendary := RULES.is_legend(id)
		if legendary:
			if seen.has(id):
				unlocked += 1
			b.get_child(2).text = rules.catalog[id].name if known else LANG.t("Пять карт")
		b.add_theme_color_override("font_color", GOLD if legendary else LINE.lightened(0.35))
		var bg := BRASS if legendary else PAPER if known else DARK
		var edge := GOLD if active == id else Color("#d28a3e") if legendary else LINE
		b.add_theme_stylebox_override("normal", _style(bg, edge, 2 if active == id else 1))
	_legends.text = LANG.t("Легенды   %d / %d") % [unlocked, RULES.LEGEND_COUNT]
	_spoilers.text = LANG.t("Скрыть неоткрытые") if reveal else LANG.t("Показать все рецепты")
	_clue.text = LANG.t("Выбери башню для сборки. За знаком вопроса спрятана подсказка.") if not reveal else LANG.t("Просмотр схем не открывает рецепты. Собери их самостоятельно, чтобы пополнить книгу.")

func _toggle_reveal() -> void:
	reveal = not reveal
	_draw_book()

func _toggle_book() -> void:
	_book.visible = not _book.visible
	_bench.visible = not _book.visible
	_switch.text = LANG.t("К верстаку") if _book.visible else LANG.t("Книга башен")
	if _book.visible:
		_draw_book()
		_tiles[active-1].grab_focus()
	else:
		_cells[4].grab_focus()

func _open_recipe(id: int) -> void:
	var row: Dictionary = rules.catalog[id]
	var base: String = row.grid[4]
	if base == "*":
		base = board[4] if RULES.WILDCARD.contains(board[4]) else "B"
	held = ""
	alternate = false
	target = 0
	preview_id = id if reveal and (not learned.has(id) or (row.has("alternate") and not learned.has(-id))) else 0
	if not seen.has(id) and not reveal:
		target = id
		board = "...." + base + "...."
	else:
		alternate = not reveal and not learned.has(id) and learned.has(-id)
		board = row.alternate.grid if alternate else row.grid.replace("*", base)
		active = id
	_toggle_book()
	_refresh()

func _select(key: String) -> void:
	held = "" if key == held else key
	_refresh()

func _cycle() -> void:
	if battle_mode and _refitting: return
	held = RULES.WEAPONS[(RULES.WEAPONS.find(board[4])+1)%RULES.WEAPONS.length()]
	_place_card(4)

func _clear() -> void:
	board = "...." + (_battle_base if battle_mode and _refitting else board[4]) + "...."
	held = ""
	preview_id = 0
	target = 0
	_refresh()

func _place_card(i: int) -> void:
	if battle_mode and _refitting and i == 4:
		return
	if battle_mode and held != "" and held != board[i] and int(_hand.get(held, 0)) <= board.count(held):
		_guide.text = LANG.t("Все карты «%s» уже на поле.") % LANG.t(NAMES[held])
		return
	if i == 4 and held == "":
		_cycle()
		return
	if i == 4 and not RULES.WEAPONS.contains(held):
		_guide.text = LANG.t("В центр поставь орудие. Стихия подходит в любую из клеток вокруг.")
		return
	if held == "" and board[i] == ".":
		_guide.text = LANG.t("Сначала выбери карту слева.")
		return
	if board[i] == "." and 9 - board.count(".") == RULES.LIMIT:
		_guide.text = LANG.t("Уже пять карт. Замени карту на поле или сними одну нажатием.")
		return
	board[i] = held if held != "" else "."
	held = ""
	_refresh()

func _swap() -> void:
	var row: Dictionary = rules.catalog[active]
	alternate = not alternate
	board = row.alternate.grid if alternate else row.grid
	if not learned.has(-active if alternate else active):
		preview_id = active
	held = ""
	_refresh()

func _choose(index: int) -> void:
	active = _hits[index].row.id
	alternate = _hits[index].alternate
	_refresh()

static func _can_save_collection(path_to_save: String) -> bool:
	# Automated runs also use real placement and crafting. They may exercise
	# storage using a temporary path, but must never unlock the player's book.
	if path_to_save != SAVE: return true
	var args := OS.get_cmdline_args()
	if args.has("--script") or args.has("-s"): return false
	for flag in OS.get_cmdline_user_args():
		if flag.begins_with("--verify"): return false
	return true

func _unlock(id: int) -> bool:
	var key := -id if alternate else id
	if learned.has(key) or id == preview_id:
		return false
	learned[key] = true
	seen[id] = true
	var cfg := ConfigFile.new()
	cfg.set_value("collection", "version", SAVE_VERSION)
	cfg.set_value("collection", "forms", learned.keys())
	if _can_save_collection(path) and cfg.save(path) != OK:
		_progress.tooltip_text = LANG.t("Не удалось записать открытия на диск.")
		push_warning(_progress.tooltip_text)
	_chime.play()
	if _pulse:
		_pulse.kill()
	_result.pivot_offset = _result.size * 0.5
	_result.scale = Vector2.ONE * 0.87
	_pulse = create_tween()
	_pulse.tween_property(_result, "scale", Vector2.ONE, 0.29).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return true

func _refresh() -> void:
	_hits = rules.resolve(board)
	if not _hits.any(func(hit): return hit.row.id == preview_id):
		preview_id = 0
	var match_data: Dictionary = _hits[0]
	for hit in _hits:
		if hit.row.id == target:
			match_data = hit
			break
		if hit.row.id == active and hit.alternate == alternate:
			match_data = hit
	active = match_data.row.id
	alternate = match_data.alternate
	var row: Dictionary = match_data.row
	var fresh := false if battle_mode else _unlock(active)
	if active == target:
		target = 0
	_progress.text = LANG.t("Башни   %d / %d       ·       Схемы   %d / %d") % [seen.size(), rules.catalog.size(), learned.size(), rules.patterns.size()]
	_limit.text = LANG.t("Карты   %d / %d") % [9-board.count("."), RULES.LIMIT]
	var hints := rules.suggestions(board, held, target)
	for key in _cards:
		var pick: bool = key == held
		_cards[key].add_theme_stylebox_override("normal", _style(BRASS if pick else DARK, Color(HUES[key]) if pick else LINE, 2 if pick else 1))
	var spare := PackedStringArray()
	for i in 9:
		var k := board[i]
		var b := _cells[i]
		var extra: bool = k != "." and match_data.mask[i] == "."
		if extra:
			spare.append(LANG.t(BONUSES[k]))
		b.text = "+" if k == "." else ""
		b.get_child(0).texture = _textures.get(k)
		b.tooltip_text = LANG.t(NAMES.get(k, "Пустая клетка"))
		if i in hints:
			b.tooltip_text = LANG.t("Завершает новую схему")
			if active == 20 and held == "M":
				b.tooltip_text = LANG.t("Вороны перестанут ловить камни.")
			elif active == 23 and held == "Y":
				b.tooltip_text = LANG.t("Жуки больше не будут отмечать цель.")
			elif active == 35 and held == "K":
				b.tooltip_text = LANG.t("Метеориты сменятся ударом вокруг башни.")
			elif active == 34 and held == "M":
				b.tooltip_text = LANG.t("Вместо превращения в овец появится луч.")
		var edge := GOLD if i == 4 else Color(HUES.get(k, LINE))
		if extra:
			edge = LINE
		if i in hints:
			edge = GUIDE_EDGE
		var bg := BRASS if i == 4 else GUIDE_FILL if i in hints else DARK
		b.add_theme_stylebox_override("normal", _style(bg, edge, 2 if i in hints or i == 4 else 1))
	_guide.text = LANG.t("Выбери карту слева и укажи клетку. Чтобы снять карту, нажми на неё ещё раз.")
	if target > 0:
		_guide.text = LANG.t("Загадка №%d   ·   %s") % [target,rules.catalog[target].clue]
	elif held != "":
		_guide.text = LANG.t("Зелёные клетки сразу дадут новый рецепт. Другие клетки тоже доступны.") if hints else LANG.t("Выбрана карта «%s». Можно заменить карту на поле.") % LANG.t(NAMES[held])
	elif active <= 3 and not spare:
		_guide.text = LANG.t("Выбери заморозку слева. Поставь один лёд над орудием, а второй под ним.")
	_demo_button.visible = DEMO.supports(active)
	_result.texture = _textures[active]
	_status.text = "№ %02d    /    %s" % [active, LANG.t("Просмотр") if preview_id == active else LANG.t("Новое открытие!") if fresh else LANG.t("Рецепт открыт")]
	if RULES.is_legend(active):
		_status.text = "№ %02d   /   " % active + (LANG.t("Просмотр легенды") if preview_id == active else LANG.t("Новая легенда!") if fresh else LANG.t("Легенда"))
	_status.add_theme_color_override("font_color", GOLD if RULES.is_legend(active) else MINT)
	_heading.text = row.name.to_upper()
	_fit_line(_heading, 30)
	_role.text = row.role
	_fit_line(_role, 19)
	_targets.text = _range_text(active)
	_fit_line(_targets, 17)
	_effect.text = row.effect
	_tip.text = row.detail
	_fit_copy(_effect,18,104)
	_fit_copy(_tip,17,82)
	_extras.text = LANG.t("Дополнительное усиление   ·   ") + ", ".join(spare) if spare else ""
	_extras.add_theme_font_size_override("font_size", 16 if spare.size() >= 3 else 17)
	if spare.size() >= 3:
		_extras.text = " + ".join(spare)
	var switchable := reveal or (learned.has(active) and learned.has(-active))
	if spare.is_empty() and row.has("alternate") and target == 0:
		if switchable:
			_extras.text = LANG.t("Вторая форма   ·   ") + (rules.catalog[active].role if alternate else row.alternate.role)
		else:
			_extras.text = LANG.t("Есть ещё одна раскладка для тех же карт.")
			_guide.text = LANG.t("Переставь обе стихии на середины противоположных сторон.") if alternate else LANG.t("Переставь обе стихии в два угла на одной стороне поля.")
	_modes.text = LANG.t("Схемы можно вращать и отражать. Приоритет у самой длинной. Остальные карты дают бонусы.")
	_variant.visible = row.has("alternate") and spare.is_empty() and switchable
	if _variant.visible:
		_modes.text = LANG.t("Из тех же карт можно собрать второй вариант атаки.")
	if _hits.size() > 1:
		_modes.text = LANG.t("Подходит несколько схем. Выбери одну.")
	for i in _choices.size():
		var b := _choices[i]
		b.visible = i < _hits.size() and _hits.size() > 1
		if b.visible:
			var hit: Dictionary = _hits[i]
			var key: int = -hit.row.id if hit.alternate else hit.row.id
			var known := learned.has(key) or reveal
			b.text = hit.row.role if known else LANG.t("Открыть №%02d") % hit.row.id
			b.tooltip_text = hit.row.name if known else LANG.t("Испытать этот рецепт")
			b.add_theme_stylebox_override("normal", _style(BRASS if hit == match_data else RAISED, GOLD if hit == match_data else LINE))

	if battle_mode:
		_update_battle_controls()
	_fit_copy(_guide,18,76)
	_fit_line(_status,18)

func _range_text(id: int) -> String:
	var targets := LANG.t("Земля и воздух")
	var reach: float
	if id == 1: reach = _bolt_profile.get("range", UPGRADES.BALANCE.STARTERS.turret.base.range)
	elif id <= 3: reach = HEAVY.CONFIG["catapult" if id==2 else "cannon"].range
	else: reach = COMBAT.ATTACKS[id][3]
	var scale_range: float = battle_bonuses.get(board[4], {}).get("range", 1.0)
	reach = snappedf(UPGRADES.base_range(reach) * scale_range, .001)
	var minimum := ""
	if id == 2 or id == 3:
		minimum = LANG.decimal(str(HEAVY.CONFIG["catapult" if id==2 else "cannon"].min))+"–"
	var rule := LANG.t("с усилением") if scale_range > 1.0 else LANG.t("базовые параметры")
	if id == 2: rule = LANG.t("группа или летун")
	if id == 43: rule = LANG.t("от двух целей")
	if alternate and id == 22: rule = LANG.t("нужна цель на фланге")
	if alternate and id == 18: rule = LANG.t("засада по краям")
	var unit := LANG.t("метра")
	if is_equal_approx(reach, roundf(reach)):
		unit = UI.form(roundi(reach), LANG.t("метр"), LANG.t("метра"), LANG.t("метров"))
	return "%s  ·  %s%s %s  ·  %s" % [targets,minimum,LANG.decimal(str(reach).trim_suffix(".0")),unit,rule]

func configure_battle(inventory: Dictionary, offers: Array[PackedStringArray], rig_name: String, refitting: bool, bolt_profile := {}) -> void:
	# Start a new layout on a base the player actually holds. With no bases
	# the recipe stays visible but deployment remains disabled.
	if not refitting and int(inventory.get(board[4],0)) == 0:
		for key in RULES.WEAPONS:
			if int(inventory.get(key,0)) > 0:
				board = "...."+key+"...."
				break
	_bolt_profile = bolt_profile
	_rig_name = rig_name
	_refitting = refitting
	_battle_base = board[4]
	held = ""
	target = 0
	preview_id = 0
	update_battle_hand(inventory, offers)

func update_battle_hand(inventory: Dictionary, offers: Array[PackedStringArray]) -> void:
	_hand = inventory
	_offers = offers
	if not is_instance_valid(_build_button):
		return
	if _offers.is_empty() and _draft.visible:
		_leave_draft()
	_refresh()
	if _draft.visible:
		_draw_draft()

func _build_battle_controls() -> void:
	_bonus_line = _label(_bench, Rect2(852,256,521,26), "", 16, GOLD)
	_bonus_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_offer_button = _button(_root, Rect2(674,24,242,50), "", _show_draft)
	_offer_button.add_theme_font_size_override("font_size", 17)
	_progress.size.x = 354
	_progress.add_theme_font_size_override("font_size", 18)
	_build_button = _button(_bench, Rect2(1164,22,208,46), "", func(): deployed.emit(board,active,alternate))
	UI.button(_build_button, true, 19)
	_draft = _place(_root, Control.new(), Rect2(0,90,1440,710))
	var panel := Panel.new()
	_place(_draft, panel, Rect2(240,42,960,606))
	panel.add_theme_stylebox_override("panel", _style(PAPER, LINE))
	_offer_title = _label(_draft, Rect2(275,68,890,65), LANG.t("Выбери руну"), 38, GOLD, true)
	_offer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	for i in 3:
		var b := _button(_draft, Rect2(283+i*302,208,270,304), "", func(): cards_chosen.emit(i))
		b.name = "DraftCard%d" % i
		_picture(b, Rect2(35,12,200,200))
		var caption := _label(b, Rect2(8,212,254,44), "", 25, INK)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var stock := _label(b, Rect2(8,254,254,30), "", 17, MUTED)
		stock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rule(b, Rect2(30,209,210,1), LINE)
		_offer_cards.append(b)
	var tip := _label(_draft, Rect2(280,137,880,52), LANG.t("Руна попадёт на верстак. Карты орудий дают за повышение уровня."), 21, MUTED)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(_draft, Rect2(587,552,266,52), LANG.t("Отложить выбор"), _leave_draft)
	_draft.hide()

func _show_draft() -> void:
	if _offers.is_empty() or is_instance_valid(_demo):
		return
	_bench.hide()
	_book.hide()
	_offer_button.hide()
	_draft.show()
	_switch.disabled = true
	_draw_draft()
	_offer_cards[0].grab_focus()

func _draw_draft() -> void:
	_offer_title.text = LANG.t("ВЫБЕРИ РУНУ")
	for i in 3:
		var key: String = _offers[0][i]
		var b := _offer_cards[i]
		b.get_child(0).texture = _textures[key]
		b.get_child(1).text = LANG.t(NAMES[key])
		b.get_child(1).add_theme_color_override("font_color", Color(HUES[key]))
		b.get_child(2).text = LANG.t("В запасе   ×%d") % int(_hand.get(key, 0))
		b.add_theme_stylebox_override("normal", _style(DARK, Color(HUES[key])))

func _leave_draft() -> void:
	_draft.hide()
	_bench.show()
	_switch.disabled = false
	_switch.text = LANG.t("Книга башен")
	if not _offers.is_empty(): _offer_button.grab_focus()
	else: _cards[board[4]].grab_focus()

func _update_battle_controls() -> void:
	var fits := not _refitting or board[4] == _battle_base
	for key in _cards:
		var left := int(_hand.get(key, 0)) - board.count(key)
		var b: Button = _cards[key]
		b.get_child(2).text = "×%d" % maxi(0,left)
		b.disabled = int(_hand.get(key, 0)) <= 0
		b.get_child(0).modulate.a = 0.45 if b.disabled else 1.0
		b.get_child(1).add_theme_color_override("font_color", MUTED if b.disabled else Color(HUES[key]))
		b.get_child(2).add_theme_color_override("font_color", UI.DANGER if left < 0 else MUTED if left == 0 else MINT)
		if left < 0:
			fits = false
	_offer_button.text = LANG.t("Выбор руны  (%d)") % _offers.size()
	_offer_button.visible = not _offers.is_empty() and not _draft.visible and not is_instance_valid(_demo)
	_demo_button.visible = false
	_build_button.disabled = not fits
	_build_button.text = LANG.t("Улучшить") if _refitting else LANG.t("К установке")
	_progress.text = LANG.t("Орудие · %s") % _rig_name if _refitting else LANG.t("Карты и руны · верстак")
	_progress.tooltip_text = _progress.text
	_status.text = LANG.t("БОЕВАЯ КУЗНИЦА  ·  %02d") % active
	_update_level_stats()
	_guide.text = LANG.t("Выбери карту и клетку. Нажми на занятую клетку, чтобы снять карту.") if fits else LANG.t("Для этой схемы пока не хватает карт. Выбери другие карты или дождись следующего выбора.")
	if not _refitting and int(_hand.get(board[4],0)) == 0:
		_guide.text = LANG.t("Нет карты основы. Выбери доступное орудие или получи его при повышении уровня.")
	if _refitting and _hits.size() < 2:
		_modes.text = LANG.t("При улучшении можно переставить карты орудия. Снятые карты вернутся в запас.")
	_switch.disabled = _draft.visible

func _update_level_stats() -> void:
	var boosts: Dictionary = battle_bonuses.get(board[4], {})
	var labels := PackedStringArray()
	for stat in LEVEL_STATS:
		var percent := roundi((float(boosts.get(stat, 1.0))-1.0)*100.0)
		if percent > 0: labels.append("%s +%d%%" % [LANG.t(LEVEL_STATS[stat]), percent])
	_bonus_line.text = "   ·   ".join(labels)
	_fit_line(_bonus_line, 17)
	_bonus_line.visible = not labels.is_empty()
	_result.size.y = 186 if _bonus_line.visible else 212
	_dial.scale = Vector2.ONE * (_result.size.y / _dial.size.y)
	if _bonus_line.visible:
		_status.text = LANG.t("ОСНОВА  ·  %s  ·  %02d") % [LANG.t(NAMES[board[4]]).to_upper(), active]

static func record_recipe(id: int, alternate_form: bool) -> void:
	if not _can_save_collection(SAVE): return
	var cfg := ConfigFile.new()
	cfg.load(SAVE)
	var saved = cfg.get_value("collection", "forms", [])
	var entries: Array = saved if saved is Array else [1,2,3]
	if int(cfg.get_value("collection", "version", SAVE_VERSION)) == 1:
		entries.erase(19)
		entries.erase(-19)
	var key := -id if alternate_form else id
	if not entries.has(key):
		entries.append(key)
	cfg.set_value("collection", "version", SAVE_VERSION)
	cfg.set_value("collection", "forms", entries)
	if cfg.save(SAVE) != OK:
		push_warning(LANG.t("Не удалось сохранить рецепт башни."))

func _show_attack() -> void:
	if not DEMO.supports(active) or is_instance_valid(_demo):
		return
	_demo = DEMO.new()
	_root.add_child(_demo)
	_demo.start(rules.catalog[active])
	_demo.closed.connect(_close_attack, CONNECT_ONE_SHOT)
	_bench.hide()
	_switch.disabled = true

func _close_attack() -> void:
	_demo.hide()
	_demo.queue_free()
	_demo = null
	_switch.disabled = false
	_bench.show()
	_demo_button.grab_focus()

func _back() -> void:
	if battle_mode and _draft.visible:
		_leave_draft()
		return
	if is_instance_valid(_demo):
		_close_attack()
		return
	if _book.visible:
		_toggle_book()
	elif held != "":
		_select(held)
	else:
		closed.emit()

func _unhandled_key_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()
