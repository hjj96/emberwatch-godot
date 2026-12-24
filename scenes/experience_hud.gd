extends Control
## The gauge ignores input. Only the draft owns pause, focus and mouse capture.
const CARD = preload("res://scenes/experience_card.gd")
const FACE: Font = preload("res://assets/ember-hewn.ttf")
const GOLD := Color("#ffd389")
const PALE := Color("#fff2db")
const JADE := Color("#73f7d4")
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
	var title: String = CARD.NAMES[item.kind]
	if item.stat == "base":
		if track.arcade:
			game._say("%s · %s — поставить без монет   /   F4 — верстак" % [title, CARD.BUILD_KEYS[item.kind]])
		else:
			game._say("%s добавлена на верстак · F4" % title)
	else:
		game._say("%s  ·  %s +%d%%" % [title, CARD.TRAIT[item.stat], track.BONUS_PERCENT[item.stat]])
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

func _box(rect: Rect2, color: Color, radius: int, border := Color.TRANSPARENT) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	if border.a > 0:
		box.border_color = border
		box.set_border_width_all(2)
	draw_style_box(box, rect)

func _text(label: String, center: Vector2, width: float, px: int, ink: Color, font: Font = null) -> void:
	if not font: font = ThemeDB.fallback_font
	var start := center - Vector2(width*.5, 0)
	draw_string_outline(font, start, label, HORIZONTAL_ALIGNMENT_CENTER, width, px, 4, Color(Color("#0e101a"), ink.a * .8))
	draw_string(font, start, label, HORIZONTAL_ALIGNMENT_CENTER, width, px, ink)

func _draw() -> void:
	if not track: return
	if opened: _draw_draft()
	else: _draw_gauge()

func _draw_gauge() -> void:
	var corner := Vector2(size.x*.5-420, size.y-75)
	_box(Rect2(corner+Vector2(0,3), Vector2(840,58)), Color("#0b0a1077"), 12)
	_box(Rect2(corner, Vector2(840,58)), Color("#19151ef5"), 12, Color("#b78751"))
	_text("УРОВЕНЬ", corner+Vector2(64,36), 108, 19, GOLD, FACE)
	_text(str(track.level), corner+Vector2(146,40), 72, 31, PALE, FACE)
	var bar := Rect2(corner+Vector2(187,11), Vector2(637,36))
	_box(bar, Color("#0b111c"), 7, Color("#41615d").lerp(JADE, _flash*.7))
	var fill := bar.grow(-4)
	var required: int = track.required()
	var share := float(track.xp)/required
	fill.size.x *= share
	if share > 0:
		_box(fill, Color("#098f80").lerp(Color("#1fcbb0"),_flash), 4)
		draw_line(fill.position+Vector2(0,2), fill.position+Vector2(fill.size.x,2), JADE, 2)
		draw_line(Vector2(fill.end.x,fill.position.y),fill.end,JADE,3)
	for segment in range(1,10):
		var x := bar.position.x+4+(bar.size.x-8)*segment/10.0
		draw_line(Vector2(x,bar.position.y+4),Vector2(x,bar.end.y-4), Color("#ffffff24"), 1)
	_text("ОПЫТ    %d / %d" % [track.xp,required],bar.get_center()+Vector2(0,7),330,19,Color.WHITE,FACE)
	if _flash > 0:
		_text("+%d" % _last_gain, bar.end-Vector2(60,11),108,18,Color(JADE,minf(1,_flash*3)),FACE)

func _draw_draft() -> void:
	var mid := size * .5
	var earning: int = track.level - track.pending + 1
	draw_rect(Rect2(Vector2.ZERO, size),Color("#080912cf"))
	_text("УРОВЕНЬ  %d" % earning, mid-Vector2(0,245), 440, 44, GOLD, FACE)
	for side in [-1,1]:
		var origin := mid + Vector2(side*193,-260)
		draw_line(origin,origin+Vector2(side*163,0),Color(GOLD,.62),1.6,true)
		draw_colored_polygon(PackedVector2Array([origin+Vector2.UP*6, origin+Vector2.RIGHT*6, origin+Vector2.DOWN*6, origin+Vector2.LEFT*6]),GOLD)
	var hint := "Выбери одну карту"
	if track.pending > 1: hint += "   ·   Осталось выборов  %d" % track.pending
	_text(hint, mid-Vector2(0,211), 850, 22, PALE)
	_text("Усиления действуют на все башни с этой основой до конца забега.", mid+Vector2(0,263), 1000, 18, PALE)
	_text("ПАУЗА    ·    Выбор мышью или клавишами 1, 2, 3", mid+Vector2(0,295), 800, 16, GOLD)
