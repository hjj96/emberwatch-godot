extends Control
## The gauge ignores input. Only the draft owns pause, focus and mouse capture.
const LANG = preload("res://scenes/language.gd")
const CARD = preload("res://scenes/experience_card.gd")
const UI = preload("res://scenes/ember_ui.gd")
const GAUGE_SIZE := UI.GAUGE_SIZE
const CARD_SIZE := CARD.FACE
const CARD_OFFSET := 25.0
const GAP := 42.0
const PICK_SECONDS := .32
const ARM_MS := 180

var game: Node3D
var track: Node
var cards: Array[Button] = []
var opened := false
var _selected := -1
var _armed_at := 0
var _old_mouse: Input.MouseMode
var _age := 0.0
var _backdrop := 0.0
var _animating_pick := false
var _pick_time := 0.0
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
	set_process(false)
	for i in 3:
		var b := CARD.new()
		b.name = "Reward%d" % (i+1)
		b.size = CARD_SIZE
		b.hide()
		add_child(b)
		b.pressed.connect(_pick.bind(i))
		b.mouse_entered.connect(_select.bind(i))
		b.mouse_exited.connect(_leave.bind(i))
		b.gui_input.connect(_point.bind(i))
		cards.append(b)

func gain(amount: int) -> void:
	_last_gain = (_last_gain if _flash > .65 else 0) + amount
	# Multiple hits can land before the tween's first frame.
	_flash = 1.0
	if _feedback: _feedback.kill()
	_feedback = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_STOP)
	_feedback.tween_method(_pulse, 1.0, 0.0, .8)
	queue_redraw()

func _pulse(value: float) -> void:
	_flash = value
	queue_redraw()

func present() -> void:
	if opened or get_tree().paused or track.pending <= 0: return
	game.cancel_melee_input()
	_old_mouse = Input.mouse_mode
	if game.engineering and game.engineering.alt_cursor:
		_old_mouse = Input.MOUSE_MODE_CAPTURED
		game.engineering.alt_cursor = false
	get_viewport().gui_release_focus()
	game.prompt.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop = 0.0
	opened = true
	set_process_input(true)
	set_process(true)
	get_tree().paused = true
	_deal()

func _deal() -> void:
	_armed_at = Time.get_ticks_msec() + ARM_MS
	_selected = -1
	_animating_pick = false
	_pick_time = 0.0
	_age = 0.0
	_layout()
	for i in cards.size():
		cards[i].configure(i, track)
		cards[i].show()
	queue_redraw()

func _layout() -> void:
	for i in cards.size():
		cards[i].position = ((size-CARD_SIZE)*.5+Vector2((i-1)*(CARD_SIZE.x+GAP), CARD_OFFSET)).round()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and opened: _layout()

func _point(event: InputEvent, slot: int) -> void:
	if event is InputEventMouseMotion:
		_select(slot,event.position*2.0/CARD_SIZE-Vector2.ONE)

func _leave(slot: int) -> void:
	if slot == _selected: _select(-1)

func _select(slot: int, pointer := Vector2.ZERO) -> void:
	if _animating_pick or not opened: return
	_selected = slot
	for i in cards.size(): cards[i].select(i == slot,pointer if i==slot else Vector2.ZERO)

func _armed() -> bool:
	# A slow draw can outlast the wall-clock guard before a single card appears.
	return Time.get_ticks_msec() >= _armed_at and _age >= .23

func _pick(slot: int) -> void:
	if not opened or _animating_pick or not game.play_focused or not _armed(): return
	if slot<0 or slot>=track.choices.size(): return
	_select(slot)
	_animating_pick = true

func _process(dt: float) -> void:
	_age += dt
	_backdrop = minf(1.0,_backdrop+dt*7.0)
	if _animating_pick:
		_pick_time += dt
		if _pick_time >= PICK_SECONDS:
			# Resolving the card can immediately deal the next queued level.
			if not track.choose(_selected): _deal()
			return
	for card in cards: card.animate(dt,_selected,_pick_time/PICK_SECONDS)
	queue_redraw()

func after_choice(item: Dictionary) -> void:
	if not opened: return
	if track.pending:
		_deal()
		return
	_animating_pick = false
	for card in cards: card.hide()
	opened = false
	set_process_input(false)
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.cancel_melee_input()
	game.prompt.show()
	if item.stat == "base":
		var id: int = item.get("tower", game.battle_forge.CHASSIS[item.kind])
		var title: String = game.battle_forge.combat.rules.catalog[id].name
		game._say(LANG.t("В запасе   ·   %s") % title)
	else:
		game._say(LANG.t("В запасе   ·   %s +%d%%") % [LANG.t(CARD.TRAIT[item.stat]), item.percent])
	Input.mouse_mode = _old_mouse
	get_tree().paused = false
	queue_redraw()

func _exit_tree() -> void:
	if opened:
		Input.mouse_mode = _old_mouse
		get_tree().paused = false

func _input(event: InputEvent) -> void:
	if not opened: return
	if _animating_pick:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventScreenDrag:
		# Normal buttons require a fresh press and release on the same card.
		if event is InputEventMouseButton and event.pressed and not _armed():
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
	if not font: font = UI.body()
	while px > 13 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
		px -= 1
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
	UI.plank(self, frame, 9.0)
	var middle := frame.get_center().y
	_text(LANG.t("УРОВЕНЬ  %d") % track.level, Vector2(corner.x+86, middle), 132, 18, UI.TEXT, UI.heading())
	# A recessed amber gauge with a bright lip on the advancing edge.
	var bar := Rect2(corner+Vector2(158,5), GAUGE_SIZE-Vector2(176,10))
	draw_style_box(UI.box(Color("#190f0b"), UI.LINE.lerp(UI.GOLD, _flash), 7), bar)
	var required: int = track.required()
	var fill := bar.grow(-2)
	fill.size.x *= clampf(float(track.xp)/required, 0, 1)
	if fill.size.x > 0:
		var amber := Color("#d37216").lerp(UI.GOLD, _flash*.8)
		draw_style_box(UI.box(amber, Color.TRANSPARENT, 5, 0, 0, 0), fill)
		if fill.size.x > 8:
			draw_line(fill.position+Vector2(4,2), Vector2(fill.end.x-3,fill.position.y+2), UI.MINT, 1.5, true)
			draw_line(Vector2(fill.end.x-1,fill.position.y+4), fill.end-Vector2(1,4), UI.MINT, 2, true)
	_text(LANG.t("ОПЫТ    %d / %d") % [track.xp,required], bar.get_center(), bar.size.x-192, 17, UI.TEXT, UI.heading())
	if _flash > 0:
		_text("+%d" % _last_gain, Vector2(bar.end.x-50,middle), 88, 16, Color(UI.MINT,minf(1,_flash*3)), UI.heading())

func _draw_draft() -> void:
	var mid := size * .5
	var earning: int = track.level - track.pending + 1
	var progress := _pick_time/PICK_SECONDS
	var alpha := smoothstep(0,.15,_age)*(1.0-smoothstep(.45,1.0,progress))
	var veil := _backdrop if track.pending>1 else _backdrop*(1.0-smoothstep(.57,1.0,progress))
	draw_rect(Rect2(Vector2.ZERO,size),Color(Color("#100d19"),.82*veil))
	var shine := Color("#ffe2a0")
	var gold := Color("#ffb444")
	var top := mid+Vector2(0,-318.0-16.0*(1.0-alpha))
	var tint: Color = cards[_selected].tone if _selected>=0 else gold
	CARD.glow(self,top,Vector2(805,300),Color(Color("#f38a27"),.16*alpha))
	for i in 45:
		var cycle := fposmod(_age*(.095+.019*(i%4))+.81*i,1.0)
		var point := Vector2(fposmod(i*558.6+sin(_age+i)*15,size.x),size.y*(1.0-cycle))
		var strength := sin(cycle*PI)*alpha
		draw_circle(point,1.5+(i%3)*.65,Color(gold,strength*.83),true,-1,true)
		if i%4==0: CARD.star(self,point,6*strength,Color(shine,strength))
	for side in [-1,1]:
		var axis := Vector2(side,0)
		for j in 3:
			var start := top+axis*(170+j*22)
			draw_polyline(PackedVector2Array([start+Vector2(0,-11),start+axis*11,start+Vector2(0,11)]),Color(gold,alpha),3,true)
		var base := top+axis*230
		draw_colored_polygon(PackedVector2Array([base+Vector2(0,-2),base+axis*153,base+Vector2(0,2)]),Color(shine,.85*alpha))
		CARD.star(self,base+axis*165,6,Color(gold,alpha))
	_text(LANG.t("УРОВЕНЬ  %d") % earning,top+Vector2.DOWN*4,327,52,Color(Color("#6d2e16"),alpha),UI.heading())
	_text(LANG.t("УРОВЕНЬ  %d") % earning,top,327,52,Color(shine,alpha),UI.heading())
	_text(LANG.t("Выбери награду"),top+Vector2(0,51),480,26,Color(UI.TEXT,alpha))
	_text(LANG.t("Нажми на карту или используй клавиши 1–3"),mid+Vector2(0,310),755,21,Color(UI.TEXT,alpha))
	if _animating_pick:
		var hit := cards[_selected].get_rect().get_center()
		var wave := 1.0-pow(1.0-progress,3.0)
		CARD.glow(self,hit,Vector2(750,750),Color(tint,sin(PI*progress)))
		for i in 32:
			var point := hit+Vector2.from_angle(i*TAU/32)*(159.0+wave*(133+(i%5)*16))
			CARD.star(self,point,(6+i%7)*sin(PI*progress),tint.lightened(.55))
