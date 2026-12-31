extends Control
## The gauge ignores input. Only the draft owns pause, focus and mouse capture.
const LANG = preload("res://scenes/language.gd")
const CONTACT = preload("res://scenes/contact_flash.gd")
const CARD = preload("res://scenes/experience_card.gd")
const UI = preload("res://scenes/ember_ui.gd")
const GAUGE_SIZE := UI.GAUGE_SIZE
const CARD_SIZE := CARD.FACE
const CARD_OFFSET := 21.0
const WINDOW_SIZE := Vector2(3*CARD.STRIDE+CARD_SIZE.x+72,CARD_SIZE.y+166)
const PICK_SECONDS := .16
const ARM_MS := 180

var game: Node3D
var track: Node
var cards: Array[Button] = []
var fusion := preload("res://scenes/fusion_preview.gd").new()
var opened := false
var _selected := -1
var _armed_at := 0
var _old_mouse: Input.MouseMode
var _age := 0.0
var _backdrop := 0.0
var _board := UI.oak_box()
var _animating_pick := false
var _pick_time := 0.0
var _draft_scale := 1.0
var _latest_cue := -1
var _feedback_line := ""
var _explained_pages := false
var _first_reward := ""
var _next_tower := ""
var _feedback: Tween
var _last_gain := 0
var _gain_tail := 0.0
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
	add_child(fusion)
	fusion.size=fusion.DRAFT
	for i in track.CARD_COUNT:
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
	# Carry over just the unanimated portion so rapid kills cannot pull the bar back.
	_gain_tail = minf(track.xp,amount+_gain_tail*pow(_flash,6))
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
	fusion.hide()
	_animating_pick = false
	_pick_time = 0.0
	_first_reward = ""
	_next_tower=""
	if not track.path.goal() and track.level-track.pending+1>=30:
		_next_tower=preload("res://scenes/reward_advice.gd").closest_iv(track._forge,track.choices)
	# Give a hit that coincided with a level-up time to register. No
	# delayed pause and no repeat on subsequent drafts in the same batch.
	_feedback_line=""
	var cue: Dictionary=game.arcade_horde.record.cue
	if not cue.is_empty() and cue.revision!=_latest_cue and game.now-cue.time<.6:
		_latest_cue=cue.revision
		_feedback_line=CONTACT.describe(game,cue)
	_age = 0.0
	_layout()
	for i in cards.size():
		cards[i].configure(i, track)
		if i in track.picked:
			_first_reward = _reward_name(track.choices[i])
			cards[i].mark_taken()
		cards[i].show()
	_mark_goal()
	queue_redraw()

func _mark_goal() -> void:
	if not track.path.goal(): return
	_next_tower = track.path.summary(track._forge)
	var needed: int = track.path.needed(track._forge)
	for i in cards.size():
		cards[i].mark_goal(needed!=0 and i not in track.picked and track.choices[i].get("tower",0)==needed)

func _layout() -> void:
	_draft_scale = minf(1.0,minf(size.x/(WINDOW_SIZE.x+32),size.y/(WINDOW_SIZE.y+32)))
	fusion.position=(size*.5+Vector2(52.,-WINDOW_SIZE.y*.5+12.)*_draft_scale).round()
	fusion.scale=Vector2.ONE*_draft_scale
	for i in cards.size():
		var offset := Vector2((i-(cards.size()-1)*.5)*CARD.STRIDE, CARD_OFFSET)
		cards[i].scale = Vector2.ONE*_draft_scale
		cards[i].position = (size*.5+(offset-CARD_SIZE*.5)*_draft_scale).round()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and opened: _layout()

func _point(event: InputEvent, slot: int) -> void:
	if event is InputEventMouseMotion:
		_select(slot,event.position*2.0/CARD_SIZE-Vector2.ONE)

func _leave(slot: int) -> void:
	if slot == _selected: _select(-1)

func _select(slot: int, pointer := Vector2.ZERO) -> void:
	if _animating_pick or not opened: return
	if slot in track.picked: slot = -1
	if _selected!=slot:
		if slot<0: fusion.hide()
		else: fusion.present(track._forge.combat.rules.catalog,cards[slot].advice)
	_selected = slot
	for i in cards.size(): cards[i].select(i == slot,pointer if i==slot else Vector2.ZERO)

func _armed() -> bool:
	# A slow draw can outlast the wall-clock guard before a single card appears.
	return Time.get_ticks_msec() >= _armed_at and _age >= .23

func _pick(slot: int) -> void:
	if not opened or _animating_pick or not game.play_focused or not _armed(): return
	if slot<0 or slot>=track.choices.size() or slot in track.picked: return
	_select(slot)
	# The first seal animates independently. A different card is usable
	# immediately, while repeated keys and the sealed button are ignored.
	if track.picked.is_empty():
		track.choose(slot)
		return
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
	for card in cards: card.animate(dt,_selected,_pick_time/PICK_SECONDS,not track.picked.is_empty())
	queue_redraw()

func _reward_name(item: Dictionary) -> String:
	if item.stat == "walls": return LANG.t("Секции  ×%s") % str(item.count)
	if item.stat == "base": return game.battle_forge.combat.rules.catalog[item.tower].name
	return "%s +%d%%" % [LANG.t(CARD.TRAIT[item.stat]), item.percent]

func after_choice(item: Dictionary) -> void:
	if not opened: return
	_animating_pick = false
	_pick_time = 0.0
	if not track.picked.is_empty():
		# Leave the other three targets in place, including their hover animations.
		_first_reward = _reward_name(item)
		cards[track.picked.front()].mark_taken()
		_mark_goal()
		_select(-1)
		queue_redraw()
		return
	if track.pending:
		_deal()
		return
	fusion.hide()
	for card in cards: card.hide()
	opened = false
	set_process_input(false)
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	game.cancel_melee_input()
	game.prompt.show()
	var message:=LANG.t("В запасе   ·   %s") % (_first_reward + "   ·   " + _reward_name(item))
	if not _explained_pages and game.battle_forge.page_count()>1:
		_explained_pages=true
		message+="   ·   "+LANG.t("Shift + колесо   Страницы карт")
	game._say(message)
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
			KEY_1, KEY_2, KEY_3, KEY_4: _pick(key - KEY_1)
			KEY_LEFT: step = -1
			KEY_RIGHT: step = 1
			KEY_ENTER, KEY_KP_ENTER: _pick(_selected)
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT: step = -1
			JOY_BUTTON_DPAD_RIGHT: step = 1
			JOY_BUTTON_A: _pick(_selected)
	if step:
		var slot := _selected
		if slot < 0: slot = track.picked.front() if not track.picked.is_empty() else (-1 if step>0 else 0)
		for i in cards.size():
			slot = posmod(slot+step,cards.size())
			if slot not in track.picked:
				_select(slot)
				break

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
	UI.plank(self, frame, 9.0, true, _flash<.05)
	var middle := frame.get_center().y
	# The same ascending gold chevrons mark both the level and the leading spark.
	var crest := corner+Vector2(31,17)
	for offset in [-2,4]:
		var apex := crest+Vector2(0,offset-4)
		draw_polyline(PackedVector2Array([apex+Vector2(-7,5),apex,apex+Vector2(7,5)]),UI.GOLD.lerp(UI.TEXT,_flash),2.6,true)
	_text(LANG.t("УРОВЕНЬ  %d") % track.level, Vector2(corner.x+98, middle), 112, 18, UI.TEXT, UI.heading())
	# The number is authoritative immediately. The gold edge catches up to it.
	var bar := Rect2(corner+Vector2(158,5), GAUGE_SIZE-Vector2(176,10))
	draw_style_box(UI.box(Color("#091422"), UI.LINE.lerp(UI.GOLD, _flash), 7), bar)
	var required: int = track.required()
	var fill := bar.grow(-2)
	var pending := _gain_tail * pow(_flash,6)
	fill.size.x *= clampf((track.xp-pending)/required, 0, 1)
	if fill.size.x > 0:
		var amber := Color("#be5712").lerp(UI.GOLD, _flash*.6)
		draw_style_box(UI.box(amber, Color.TRANSPARENT, 5, 0, 0, 0), fill)
		if fill.size.x > 8:
			var start := fill.position+Vector2(4,3)
			var tip := Vector2(fill.end.x-2,middle)
			draw_line(start+Vector2(0,1.5),tip-Vector2(1,5.5),Color(UI.GOLD,.52),6)
			draw_line(start,tip-Vector2(1,7),UI.MINT,1.6,true)
			draw_line(tip-Vector2(0,7),tip+Vector2(0,7),UI.MINT,2)
			if _flash > 0:
				draw_circle(tip,8,Color(UI.MINT,.38*_flash),true,-1,true)
				for i in 5:
					var progress := 1-_flash
					var drift := Vector2(i*5-10,(-10-4*(i%3))) * progress
					var point := tip + drift - Vector2(0,3)
					draw_line(point,point+Vector2(0,3),Color(UI.TEXT,_flash),1.6,true)
	_text(LANG.t("ОПЫТ    %d / %d") % [track.xp,required], bar.get_center(), bar.size.x-192, 17, UI.TEXT, UI.heading())
	if _flash > 0:
		_text("+%d" % _last_gain, Vector2(bar.end.x-50,middle), 88, 16, Color(UI.MINT,minf(1,_flash*3)), UI.heading())

func _draw_draft() -> void:
	var mid := size * .5
	var earning: int = track.level - track.pending + 1
	var progress := _pick_time/PICK_SECONDS
	var second: bool = not track.picked.is_empty()
	var exit_progress := progress if second else 0.0
	var alpha := smoothstep(0,.15,_age)*(1.0-smoothstep(.45,1.0,exit_progress))
	fusion.modulate.a=alpha
	var veil := _backdrop if track.pending>1 else _backdrop*(1.0-smoothstep(.57,1.0,exit_progress))
	draw_rect(Rect2(Vector2.ZERO,size),Color(Color("#060e1a"),.76*veil))
	draw_set_transform(mid*(1.0-_draft_scale),0.0,Vector2.ONE*_draft_scale)
	var frame := Rect2((mid-WINDOW_SIZE*.5).round(),WINDOW_SIZE)
	_board.modulate_color = Color(Color.WHITE,veil)
	draw_style_box(_board,frame)
	if _feedback_line!="" and _age<1.5 and (size.y/_draft_scale-WINDOW_SIZE.y)>72:
		var ink:=Color(UI.GOLD,alpha*(1.-smoothstep(.9,1.5,_age)))
		_text(_feedback_line,Vector2(mid.x,frame.position.y-23),WINDOW_SIZE.x-100,20,ink)
	var top := frame.position+Vector2(32,40)
	draw_texture_rect(UI.HELM,Rect2(top-Vector2(0,19),Vector2(60,36)),false,Color(Color.WHITE,alpha))
	var title := LANG.t("Выбери ещё одну") if second else LANG.t("Выбери две карты")
	_text(title.to_upper(),top+Vector2(232,0),338,31,Color(UI.GOLD,alpha),UI.heading())
	for i in track.PICK_COUNT:
		var p := Vector2(mid.x+(i*2-1)*18,top.y)
		var diamond := PackedVector2Array([p+Vector2.UP*12,p+Vector2.RIGHT*12,p+Vector2.DOWN*12,p+Vector2.LEFT*12])
		var lit: bool = i<track.picked.size() or (i==track.picked.size() and progress>.4)
		if lit: CARD.glow(self,p,Vector2(70,70),Color(UI.GOLD,alpha*.65))
		draw_colored_polygon(diamond,Color(UI.GOLD if lit else UI.INK,alpha))
		diamond.append(diamond[0])
		draw_polyline(diamond,Color(UI.MINT if lit else UI.LINE,alpha),2,true)
	_text(LANG.t("УРОВЕНЬ  %d") % earning,top+Vector2(WINDOW_SIZE.x-136,0),172,23,Color(UI.TEXT,alpha),UI.heading())
	draw_line(frame.position+Vector2(25,72),frame.position+Vector2(WINDOW_SIZE.x-25,72),Color(UI.LINE,veil),1)
	var hint:=_next_tower if not _next_tower.is_empty() else LANG.t("Нажми на карту или используй клавиши 1–4")
	if _selected>=0 and not cards[_selected].advice.is_empty():
		hint=cards[_selected].advice.note
	_text(hint,mid+Vector2(0,WINDOW_SIZE.y*.5-32),WINDOW_SIZE.x-100,18,Color(UI.MUTED,alpha))
	if _animating_pick:
		var hit := mid+(cards[_selected].get_rect().get_center()-mid)/_draft_scale
		var wave := 1.0-pow(1.0-progress,3.0)
		CARD.glow(self,hit,Vector2(650,650),Color(UI.GOLD,sin(PI*progress)*.76))
		for i in 24:
			var point := hit+Vector2.from_angle(i*TAU/24)*(125.0+wave*(112+(i%5)*13))
			CARD.star(self,point,(5+i%6)*sin(PI*progress),UI.MINT)
