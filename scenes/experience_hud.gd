extends Control
## The gauge ignores input. Only the draft owns pause, focus and mouse capture.
const CARD = preload("res://scenes/experience_card.gd")
const UI = preload("res://scenes/ember_ui.gd")
const GAUGE_SIZE := UI.GAUGE_SIZE
const CARD_SIZE := Vector2(296, 408)
const GAP := 26.0
const ARM_MS := 180

var game: Node3D
var track: Node
var cards: Array[Button] = []
var opened := false
var _selected := -1
var _armed_at := 0
var _old_mouse: Input.MouseMode
var _intro: Tween
var _feedback: Tween
var _last_gain := 0
var _flash := 0.0

func setup(live: Node3D, experience: Node) -> void:
	name = "ExperienceHUD"
	game = live
	track = experience
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process_input(false)
	for i in 3:
		var b := CARD.new()
		b.name = "Reward%d" % (i+1)
		b.size = CARD_SIZE
		b.hide()
		add_child(b)
		b.pressed.connect(_pick.bind(i))
		b.mouse_entered.connect(_select.bind(i))
		cards.append(b)

func gain() -> void:
	_last_gain = (_last_gain if _flash > .65 else 0) + track.XP_PER_KILL
	if _feedback: _feedback.kill()
	_feedback = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_feedback.tween_method(_pulse, 1.0, 0.0, .8)
	queue_redraw()

func _pulse(value: float) -> void:
	_flash = value
	queue_redraw()

func present() -> void:
	if opened or get_tree().paused or track.pending <= 0: return
	if is_instance_valid(game.build_wheel): game.build_wheel.close_wheel(false, false)
	game.cancel_melee_input()
	_old_mouse = Input.mouse_mode
	if game.engineering and game.engineering.alt_cursor:
		_old_mouse = Input.MOUSE_MODE_CAPTURED
		game.engineering.alt_cursor = false
	get_viewport().gui_release_focus()
	game.prompt.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mouse_filter = Control.MOUSE_FILTER_STOP
	opened = true
	set_process_input(true)
	get_tree().paused = true
	_deal()

func _deal() -> void:
	_armed_at = Time.get_ticks_msec() + ARM_MS
	_select(-1)
	if _intro: _intro.kill()
	_intro = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	for i in cards.size():
		var card := cards[i]
		var at := (size - CARD_SIZE) * .5 + Vector2((i-1)*(CARD_SIZE.x+GAP), 18)
		card.configure(i, track)
		card.position = at + Vector2(0, 26)
		card.modulate.a = 0
		card.show()
		_intro.tween_property(card, "position", at, .17).set_delay(.032*i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_intro.tween_property(card, "modulate:a", 1.0, .13).set_delay(.032*i)
	queue_redraw()

func _select(slot: int) -> void:
	_selected = slot
	for i in cards.size(): cards[i].select(i == slot)

func _pick(slot: int) -> void:
	if not opened or not game.play_focused or Time.get_ticks_msec() < _armed_at: return
	track.choose(slot)

func after_choice(item: Dictionary) -> void:
	if not opened: return
	if track.pending:
		_deal()
		return
	if _intro: _intro.kill()
	for card in cards: card.hide()
	opened = false
	set_process_input(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.cancel_melee_input()
	game.prompt.show()
	if item.stat == "base":
		var id: int = item.get("tower", game.battle_forge.CHASSIS[item.kind])
		var title: String = game.battle_forge.combat.rules.catalog[id].name
		game._say("%s   ·   F — установка или улучшение   ·   Tab — книга рецептов" % title)
	elif track.HERO_CAPS.has(item.stat):
		game._say("%s +%d%%   ·   Всего +%d%%" % [CARD.TRAIT[item.stat],item.percent,track.hero_bonuses[item.stat]])
	else:
		game._say("%s +%d%% в запасе   ·   Наведи прицел на башню и нажми F" % [CARD.TRAIT[item.stat], item.percent])
	Input.mouse_mode = _old_mouse
	get_tree().paused = false
	queue_redraw()

func _exit_tree() -> void:
	if opened:
		Input.mouse_mode = _old_mouse
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if not opened: return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		# Normal buttons require a fresh press and release on the same card.
		if event is InputEventMouseButton and event.pressed and Time.get_ticks_msec() < _armed_at:
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	var step := 0
	if event is InputEventKey and event.pressed and not event.echo:
		var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
		match key:
			KEY_1, KEY_2, KEY_3: _pick(key - KEY_1)
			KEY_LEFT: step = -1
			KEY_RIGHT: step = 1
			KEY_ENTER, KEY_KP_ENTER: _pick(_selected)
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: step = -1
			JOY_BUTTON_DPAD_RIGHT: step = 1
			JOY_BUTTON_A: _pick(_selected)
	if step: _select(posmod(_selected+step,3) if _selected >= 0 else (0 if step>0 else 2))

func _text(label: String, center: Vector2, width: float, px: int, ink: Color, font: Font = null) -> void:
	if not font: font = ThemeDB.fallback_font
	var start := (center + Vector2(-width*.5, (font.get_ascent(px) - font.get_descent(px))*.5)).round()
	draw_string_outline(font, start, label, HORIZONTAL_ALIGNMENT_CENTER, width, px, 4, Color(UI.INK, ink.a * .82))
	draw_string(font, start, label, HORIZONTAL_ALIGNMENT_CENTER, width, px, ink)

func _draw() -> void:
	if not track: return
	if opened: _draw_draft()
	else: _draw_gauge()

func _draw_gauge() -> void:
	var corner := Vector2((size.x-GAUGE_SIZE.x)*.5, size.y-UI.GAUGE_BOTTOM-GAUGE_SIZE.y)
	var frame := Rect2(corner, GAUGE_SIZE)
	draw_style_box(UI.box(Color(UI.INK,.97), UI.LINE.lerp(UI.GOLD,.35), 8), frame)
	draw_style_box(UI.box(UI.PANEL, UI.LINE, 5), Rect2(corner+Vector2(4,4), Vector2(136,26)))
	_text("УРОВЕНЬ", corner+Vector2(48,17), 86, 15, UI.GOLD, UI.DISPLAY)
	_text(str(track.level), corner+Vector2(113,17), 52, 21, UI.TEXT, UI.DISPLAY)
	var bar := Rect2(corner+Vector2(146,4), Vector2(GAUGE_SIZE.x-151,26))
	draw_style_box(UI.box(UI.PANEL.darkened(.42), UI.LINE.lerp(UI.MINT, _flash*.8), 6), bar)
	var fill := bar.grow(-3)
	var required: int = track.required()
	fill.size.x *= clampf(float(track.xp)/required, 0, 1)
	if fill.size.x > 0:
		draw_style_box(UI.box(UI.MINT.darkened(.39-_flash*.18), Color.TRANSPARENT, 4), fill)
		draw_line(fill.position+Vector2(0,2), fill.position+Vector2(fill.size.x,2), UI.MINT, 2)
		draw_line(Vector2(fill.end.x,fill.position.y),fill.end,UI.MINT,2)
	for segment in range(1,10):
		var x := roundf(bar.position.x+3+(bar.size.x-6)*segment/10.0)
		draw_line(Vector2(x,bar.position.y+3),Vector2(x,bar.end.y-3), Color(UI.MUTED,.19), 1)
	_text("ОПЫТ    %d / %d" % [track.xp,required],bar.get_center(),330,17,UI.TEXT,UI.DISPLAY)
	if _flash > 0:
		_text("+%d" % _last_gain, bar.end-Vector2(52,13),96,16,Color(UI.MINT,minf(1,_flash*3)),UI.DISPLAY)

func _draw_draft() -> void:
	var mid := size * .5
	var earning: int = track.level - track.pending + 1
	draw_rect(Rect2(Vector2.ZERO, size),Color("#050d16d9"))
	_text("УРОВЕНЬ  %d" % earning, mid-Vector2(0,272), 384, 44, UI.GOLD, UI.DISPLAY)
	for side in [-1,1]:
		var origin := mid + Vector2(side*193,-272)
		draw_line(origin,origin+Vector2(side*163,0),Color(UI.GOLD,.62),1.6,true)
		draw_colored_polygon(PackedVector2Array([origin+Vector2.UP*6, origin+Vector2.RIGHT*6, origin+Vector2.DOWN*6, origin+Vector2.LEFT*6]),UI.GOLD)
	var hint := "Выбери одну из трёх карт"
	if track.pending > 1:
		hint += "   ·   Осталось выбрать %d %s" % [track.pending, UI.form(track.pending, "награду", "награды", "наград")]
	_text(hint, mid-Vector2(0,222), 850, 22, UI.TEXT)
	_text("Герой усиливается сразу. Карты башен и их усилений попадут в запас  ·  F", mid+Vector2(0,258), 1000, 18, UI.TEXT)
	_text("Игра на паузе   ·   Выбери карту мышью или клавишами 1, 2, 3", mid+Vector2(0,292), 800, 17, UI.GOLD)
