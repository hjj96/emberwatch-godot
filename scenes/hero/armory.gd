extends Control
## Player-driven pause, separate from the tower draft and construction keys.
## All actions use real buttons, including inside the animated cards.
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const KIT = preload("res://scenes/hero/arsenal.gd")
const I = preload("res://scenes/hero/insignia.gd")
const T = preload("res://scenes/hero/techniques.gd")
const STAGE = preload("res://scenes/hero/showcase.gd")
const BOARD:=Vector2(1030,660)
const WELL:=Rect2(34,74,425,280)
const LEFT:=34.
const RIGHT:=495.
const SKILL_W:=501.
const MEASURES:=["Урон оружия","Скорость атак","Макс. здоровье","До нового рывка","Лечение за серию"]
var g:Node3D
var kit:RefCounted
var opened:=false
var _mouse:Input.MouseMode
var panel:=Control.new()
var stage:SubViewport
var _model:=TextureRect.new()
var weapons:Array[Button]=[]
var skills:Array[Button]=[]
var _camera:Button
var _back:Button
var _replay:Button
var _socket:=UI.box(Color("081525"),Color("856338"),10)
var _cell:=UI.box(Color("111e2ce8"),Color("4b4c49"),8)
var _highlight:=UI.box(Color("233648"),UI.GOLD,9,0,0,2)
var _spend:=UI.face(true)
var _selected:=-1
var _pointer_selection:=false
var _weapon:=0
var _clock:=0.
var _spent:=-10.
var _last:=-1
var _hover:=PackedFloat32Array()
var _light:=GradientTexture2D.new()
var _dragging:=false
var _travel:=0.

func setup(live:Node3D) -> void:
	g=live
	kit=g.hero_kit
	name="Armory"
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	set_process(false)
	set_process_input(false)
	add_child(panel)
	panel.size=BOARD
	panel.pivot_offset=BOARD*.5
	panel.draw.connect(_board)
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	resized.connect(_resize)
	_resize()
	_light.width=256
	_light.height=256
	_light.fill=GradientTexture2D.FILL_RADIAL
	_light.fill_from=Vector2(.5,.5)
	_light.fill_to=Vector2(1.,.5)
	_light.gradient=Gradient.new()
	_light.gradient.colors=PackedColorArray([Color.WHITE,Color(Color.WHITE,0.)])
	_hover.resize(T.NAMES.size()+KIT.NAMES.size())
	panel.add_child(_model)
	_model.position=WELL.position
	_model.size=WELL.size
	_model.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_model.mouse_default_cursor_shape=Control.CURSOR_DRAG
	_model.gui_input.connect(_spin)
	for i in T.NAMES.size():
		var b:=_button(Rect2(LEFT+i*108.,424,101,96))
		I.plain(b)
		b.draw.connect(_card.bind(b,i))
		b.pressed.connect(_equip.bind(i))
		weapons.append(b)
	for i in KIT.NAMES.size():
		var b:=_button(Rect2(RIGHT,104+i*84.,SKILL_W,77))
		I.plain(b)
		b.draw.connect(_row.bind(b,i))
		b.pressed.connect(_train.bind(i))
		b.gui_input.connect(_point_by_mouse.bind(i))
		b.mouse_exited.connect(_leave_skill.bind(i))
		skills.append(b)
	_camera=_button(Rect2(LEFT,595,330,41))
	_camera.pressed.connect(_toggle_camera)
	_back=_button(Rect2(725,595,271,41),true)
	_back.pressed.connect(close)
	_replay=_button(Rect2(226,25,233,38))
	_replay.pressed.connect(_demo)

func _resize() -> void:
	panel.position=((size-BOARD)*.5).round()
	panel.scale=Vector2.ONE*minf(1.,minf((size.x-28.)/BOARD.x,(size.y-24.)/BOARD.y))

func _button(rect:Rect2,primary:=false) -> Button:
	var b:=Button.new()
	panel.add_child(b)
	UI.button(b,primary,17,true)
	b.focus_mode=Control.FOCUS_NONE
	b.position=rect.position
	b.size=rect.size
	return b

func open() -> void:
	if opened or get_tree().paused or not g.play_focused or not g.updating: return
	if g.hp<=0 or g.siege.phase not in ["wave","prep"] or g.experience.pending>0: return
	g.cancel_melee_input()
	g.build.cancel_wall()
	g.build.cancel_dismantle()
	g.build.cancel_repair()
	g.build.crew_repair.stop(g)
	g.jump_buffer=0.
	_mouse=Input.mouse_mode
	if g.engineering and g.engineering.alt_cursor:
		_mouse=Input.MOUSE_MODE_CAPTURED
		g.engineering.alt_cursor=false
	get_viewport().gui_release_focus()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	opened=true
	_point(-1)
	_clock=0.
	_spent=-10.
	_hover.fill(0.)
	_weapon=kit.pending if kit.pending>=0 else kit.weapon
	get_tree().paused=true
	if DisplayServer.get_name()!="headless":
		if not stage:
			stage=STAGE.new()
			add_child(stage)
			stage.setup()
			_model.texture=stage.get_texture()
		stage.target_angle=0.
		stage.angle=0.
		stage.select(_weapon,kit.tempo(),false)
	show()
	_resize()
	set_process(true)
	set_process_input(true)
	_update()
	_process(0.)

func close() -> void:
	if not opened: return
	opened=false
	_dragging=false
	if stage: stage.render_target_update_mode=SubViewport.UPDATE_DISABLED
	hide()
	set_process(false)
	set_process_input(false)
	g.cancel_melee_input()
	Input.mouse_mode=_mouse
	get_tree().paused=false
	g._update_hud()

func _exit_tree() -> void:
	if opened:
		Input.mouse_mode=_mouse
		get_tree().paused=false

func _spin(e:InputEvent) -> void:
	if not stage: return
	if e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		if _dragging and not e.pressed and _travel<6.: _demo()
		_dragging=e.pressed
		_travel=0.
	elif _dragging and e is InputEventMouseMotion:
		stage.target_angle-=e.relative.x*.014
		_travel+=e.relative.length()

func _point_by_mouse(e:InputEvent,id:int) -> void:
	# A stationary cursor under a moving panel must not steal keyboard focus.
	if e is InputEventMouseMotion and e.relative.length_squared()>0.: _point(id,true)

func _leave_skill(id:int) -> void:
	if _pointer_selection and _selected==id: _point(-1)

func _point(id:int,pointer:=false) -> void:
	_selected=id
	_pointer_selection=pointer

func _demo() -> void:
	if stage: stage.select(_weapon,kit.tempo(),true)

func _equip(id:int) -> void:
	if not kit.equip(id): return
	_weapon=id
	if stage: stage.target_angle=0.
	_demo()
	_update()

func _train(id:int) -> void:
	if not kit.spend(id): return
	_point(id,skills[id].is_hovered())
	_last=id
	_spent=_clock
	if stage: stage.tempo=kit.tempo()
	if kit.ranks[id]==KIT.RUNE_RANK: _demo()
	_update()

func _toggle_camera() -> void:
	kit.dynamic_camera=not kit.dynamic_camera
	g.pause_menu.settings.save_camera_motion(kit.dynamic_camera)
	_update()

func _update() -> void:
	_camera.text=(LANG.t("Камера в движении") if kit.dynamic_camera else LANG.t("Спокойная камера"))+"  ·  C"
	_replay.text=LANG.t("Серия ударов  ·  Пробел")
	_back.text=LANG.t("Вернуться в бой  ·  Esc")
	_model.accessibility_name=LANG.t("Потяни, чтобы повернуть героя")
	for i in weapons.size():
		weapons[i].accessibility_name=LANG.t(T.NAMES[i])+"  ·  "+LANG.t(T.NOTES[i])
		weapons[i].queue_redraw()
	for i in skills.size():
		var b:=skills[i]
		var rank:int=kit.ranks[i]
		b.disabled=kit.points<=0 or rank>=KIT.MAX_RANK
		b.mouse_default_cursor_shape=Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
		b.accessibility_name="%s  %d / %d  ·  %s"%[LANG.t(KIT.NAMES[i]),rank,KIT.MAX_RANK,LANG.t(KIT.NOTES[i])]
		if rank<KIT.MAX_RANK:
			b.accessibility_name+=". "+_comparison(i,rank)
			if rank+1==KIT.RUNE_RANK:
				b.accessibility_name+=". "+LANG.t("Откроется руна")+" "+LANG.t(KIT.RUNES[i])+". "+LANG.t(KIT.DETAILS[i])
		b.queue_redraw()
	panel.queue_redraw()

func _input(e:InputEvent) -> void:
	if not opened: return
	if e is InputEventMouse or e is InputEventScreenTouch or e is InputEventScreenDrag: return
	get_viewport().set_input_as_handled()
	if not e is InputEventKey or not e.pressed or e.echo: return
	var code:Key=e.physical_keycode if e.physical_keycode else e.keycode
	match code:
		KEY_H,KEY_ESCAPE: close()
		KEY_1,KEY_2,KEY_3,KEY_4: _equip(code-KEY_1)
		KEY_RIGHT,KEY_F: _equip((_weapon+1)%weapons.size())
		KEY_LEFT: _equip(posmod(_weapon-1,weapons.size()))
		KEY_DOWN: _point((_selected+1)%skills.size())
		KEY_UP: _point(posmod(_selected-1,skills.size()) if _selected>=0 else skills.size()-1)
		KEY_ENTER,KEY_KP_ENTER:
			if _selected>=0: _train(_selected)
		KEY_SPACE: _demo()
		KEY_C: _toggle_camera()

func _process(dt:float) -> void:
	_clock+=dt
	var opening:=smoothstep(0.,.20,_clock)
	if _clock<=.2+dt:
		panel.modulate.a=.26+.74*opening
		panel.position.y=roundf((size.y-BOARD.y)*.5)+17.*(1.-opening)
		queue_redraw()
	if stage: stage.pose(dt)
	for i in _hover.size():
		var card:=i<weapons.size()
		var index:=i if card else i-weapons.size()
		var b:=weapons[index] if card else skills[index]
		var old:=_hover[i]
		var lit:=b.is_hovered() if card else _selected==index
		_hover[i]=move_toward(old,1. if lit else 0.,dt*7.)
		if is_equal_approx(old,_hover[i]) and (card or _last!=index or _clock-_spent>.46+dt): continue
		if card: b.position.y=424.-_hover[i]*4.
		b.queue_redraw()
	panel.queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color(.014,.028,.052,.77*smoothstep(-.06,.20,_clock)))

func _board() -> void:
	UI.plank(panel,Rect2(Vector2.ZERO,BOARD),10.)
	panel.draw_texture_rect(UI.HELM,Rect2(LEFT,28,47,30),false)
	I.fill(panel,Vector2(91,53),LANG.t("Оружие"),29,UI.GOLD,133,HORIZONTAL_ALIGNMENT_LEFT,true)
	I.fill(panel,Vector2(RIGHT,53),LANG.t("Мастерство"),29,UI.GOLD,241,HORIZONTAL_ALIGNMENT_LEFT,true)
	var caption:=LANG.t("Одно очко за волну. На третьем ранге открывается руна.")
	if kit.awarded==kit.capacity():
		caption=LANG.t("Все очки получены. Распредели оставшиеся.") if kit.points else LANG.t("Все навыки развиты до предела.")
	I.fill(panel,Vector2(RIGHT,84),caption,16,UI.MUTED,SKILL_W)
	var spot:=Rect2(791,24,205,41)
	panel.draw_style_box(_socket,spot)
	I.mark(panel,5,Vector2(816,44.5),33.)
	I.fill(panel,Vector2(841,51),LANG.t("Очки героя"),17,UI.TEXT,108)
	I.string_at(panel,947,53,40,str(kit.points),25,UI.GOLD,true)
	panel.draw_line(Vector2(477,39),Vector2(477,568),Color(UI.LINE,.58))
	_medallion()
	_stats()
	I.string_at(panel,LEFT,553,425,LANG.t(T.NOTES[_weapon]),16,UI.TEXT)
	var heading:=LANG.t("Рывок  ·  ПКМ")
	var detail:=LANG.t("Первый удар за 0,66 с после рывка получает +%d%% урона.")%roundi(100.*(kit.dash_bonus()-1.))
	var ink:=UI.MINT
	var indent:=0.
	if _selected>=0:
		var status:=LANG.t("Руна активна") if kit.rune(_selected) else LANG.t("Ранг 3")
		ink=I.TINT[_selected]
		if kit.ranks[_selected]+1==KIT.RUNE_RANK:
			status=LANG.t("Откроется руна")
			ink=UI.GOLD
		elif _selected==_last and kit.ranks[_last]==KIT.RUNE_RANK and _clock-_spent<1.5:
			status=LANG.t("Новая руна")
			ink=UI.GOLD
		if ink==UI.GOLD:
			I.mark(panel,5,Vector2(RIGHT+12,541),25.)
			indent=29.
		heading=LANG.t(KIT.RUNES[_selected])+"  ·  "+status
		detail=LANG.t(KIT.DETAILS[_selected])
	I.fill(panel,Vector2(RIGHT+indent,548),heading,19,ink,SKILL_W-indent,HORIZONTAL_ALIGNMENT_LEFT,true)
	I.fill(panel,Vector2(RIGHT,570),detail,16,UI.TEXT,SKILL_W)
	UI.divider(panel,Vector2(515,584),469,Color(UI.LINE,.85))
	I.string_at(panel,378,621,334,LANG.t("Удерживай ЛКМ для серии ударов"),16,UI.TEXT)

func _medallion() -> void:
	panel.draw_style_box(_socket,WELL)
	var color:Color=T.TINT[_weapon]
	var center:=WELL.get_center()
	panel.draw_texture_rect(_light,WELL.grow(-5.),false,Color(color,.38))
	for r in [101.,108.,121.]:
		panel.draw_arc(center,r,0.,TAU,104,Color(color,.26),1.2,true)
	if _last>=0 and _clock-_spent<.82:
		_kindling(center,_clock-_spent,kit.ranks[_last]==KIT.RUNE_RANK)
	for j in 28:
		var v:=Vector2.RIGHT.rotated(TAU*j/28.+_clock*.034)
		panel.draw_line(center+v*109.,center+v*(120. if j%2==0 else 115.),Color(color,.49),1.8,true)
	for i in 12:
		var age:=fposmod(_clock*.28+i*.268,1.)
		var p:=Vector2(center.x+175.*sin(i*4.12+.32*_clock),WELL.end.y-16.-age*241.)
		panel.draw_circle(p,1.+float(i%3)*.51,Color(color,.63*sin(PI*age)),true,-1.,true)
	panel.draw_set_transform(center+Vector2(0,109),0,Vector2(1.,.21))
	panel.draw_circle(Vector2.ZERO,85.,Color("#060d1b9c"),true,-1.,true)
	panel.draw_set_transform(Vector2.ZERO)

func _kindling(center:Vector2,age:float,unlocked:bool) -> void:
	var accent:Color=I.TINT[_last]
	var t:=clampf(age/(.82 if unlocked else .48),0.,1.)
	if t==1.: return
	var fade:=1.-smoothstep(.1,1.,t)
	var reach:=1.-pow(1.-t,3.)
	panel.draw_arc(center,68.+61.*reach,0.,TAU,96,Color(accent,fade*.9),4.-3.*t,true)
	for j in (20 if unlocked else 10):
		var ray:=Vector2.RIGHT.rotated(j*2.4+.12*t)
		var p:=center+ray*(61.+reach*(47.+float(j%4)*7.))
		panel.draw_line(p-ray*(3.+11.*fade),p,Color(accent,fade),2.,true)
		panel.draw_circle(p,1.9*fade,Color(UI.TEXT,fade),true,-1.,true)
	if unlocked:
		var ring:=90.+29.*reach
		for i in 8:
			I.mark(panel,5,center+Vector2.RIGHT.rotated((i+.5)*PI/4.+.31*reach)*ring,19.*fade)

func _stats() -> void:
	var chain:Array=T.STEPS[_weapon]
	var damage:=PackedStringArray()
	for index in chain.size():
		var final_hit:=index==chain.size()-1
		damage.append(str(roundi(chain[index].damage[0]*kit.power(final_hit))))
	var reach:=LANG.decimal(str(chain.back().reach))
	var summary:=LANG.t("Урон")+"   "+"  ›  ".join(damage)+"      ·      "+LANG.t("Дальность")+"   "+LANG.t("%s м")%reach
	var caption:=LANG.t(T.TITLES[_weapon])
	if kit.pending>=0: caption+="  ·  "+LANG.t("после приёма")
	I.string_at(panel,LEFT,383,425,caption,24,T.TINT[_weapon],true)
	I.string_at(panel,LEFT,406,425,summary,16,UI.MUTED)

func _card(b:Button,id:int) -> void:
	var tint:Color=T.TINT[id]
	var selected:=id==_weapon
	var h:=_hover[id]
	var r:=Rect2(Vector2.ZERO,b.size)
	b.draw_style_box(_highlight if selected else _cell,r)
	if selected or h>0.:
		b.draw_texture_rect(_light,r.grow(-2.),false,Color(tint,.21+.23*h))
	I.fill(b,Vector2(9,20),str(id+1),14,UI.GOLD,17)
	I.weapon(b,id,Vector2(53,37),60.+5.*h,-.14*h)
	I.string_at(b,5,84,91,LANG.t(T.NAMES[id]),18,tint if selected else UI.TEXT,true)

func _bonus(id:int,rank:int) -> String:
	match id:
		KIT.Skill.POWER: return "+%d%%"%roundi((kit.power(false,rank)-1.)*100.)
		KIT.Skill.TEMPO: return "+%d%%"%roundi((kit.tempo(rank)-1.)*100.)
		KIT.Skill.VITALITY: return str(kit.max_health(rank))
		KIT.Skill.DASH: return LANG.decimal(LANG.t("%.2f с")%kit.dash_period(rank))
		_: return "+%d"%kit.blood_heal(rank)

func _comparison(id:int,rank:int) -> String:
	var text:=LANG.t(MEASURES[id])+"    "+_bonus(id,rank)
	if rank<KIT.MAX_RANK: text+="  →  "+_bonus(id,rank+1)
	return text

func _row(b:Button,id:int) -> void:
	var rank:int=kit.ranks[id]
	var maxed:=rank==KIT.MAX_RANK
	var hue:Color=I.TINT[id]
	var h:=_hover[weapons.size()+id]
	var r:=Rect2(Vector2.ZERO,b.size)
	b.draw_style_box(_highlight if id==_selected and not b.disabled else _cell,r)
	var glow:=1.-smoothstep(.0,.46,_clock-_spent) if id==_last else 0.
	I.mark(b,id,Vector2(34,38),44.+4*h+glow*9.)
	I.fill(b,Vector2(67,30),LANG.t(KIT.NAMES[id]),21,hue,151,HORIZONTAL_ALIGNMENT_LEFT,true)
	var preview:=id==_selected and not maxed
	var ready:bool=rank+1==KIT.RUNE_RANK and kit.points>0
	if preview:
		I.fill(b,Vector2(67,58),_comparison(id,rank),18,UI.MINT if not b.disabled else UI.MUTED,358)
	else:
		I.fill(b,Vector2(67,58),LANG.t(KIT.NOTES[id]),16,UI.TEXT,358)
	for j in KIT.MAX_RANK:
		var x:=228.+j*21.
		var size:=8.+(glow*6. if j==rank-1 else 0.)
		var tile:=Rect2(x,24.-size*.5,17.,size)
		b.draw_rect(tile,Color("#060f19"))
		b.draw_rect(tile.grow(-1.),hue if j<rank else Color("#374757"))
		if preview and j==rank:
			b.draw_rect(tile.grow(-1.),Color(hue,.45))
			b.draw_rect(tile,hue,false,1.)
		if j==KIT.RUNE_RANK-1:
			var p:=tile.get_center()
			if ready: b.draw_texture_rect(_light,Rect2(p-Vector2(19,19),Vector2(38,38)),false,Color(UI.GOLD,.8))
			b.draw_set_transform(p,PI*.25,Vector2.ONE*(1.26 if ready else 1.))
			b.draw_rect(Rect2(-5,-5,10,10),UI.GOLD if rank>j or ready else UI.LINE)
			b.draw_rect(Rect2(-3,-3,6,6),UI.TEXT if rank>j else UI.INK)
			b.draw_set_transform(Vector2.ZERO)
	var label:="%d → %d"%[rank,rank+1] if preview else _bonus(id,rank)
	I.string_at(b,357,30,72,label,18,UI.GOLD if ready else hue)
	var button:=Rect2(442,16,42,45)
	b.draw_style_box(_socket if b.disabled else _spend,button.grow(h*1.6))
	if maxed:
		b.draw_polyline(PackedVector2Array([Vector2(453,39),Vector2(460,47),Vector2(474,31)]),hue,3.,true)
	else:
		var ink:=Color("#748798") if b.disabled else UI.INK
		var p:=button.get_center()
		b.draw_line(p-Vector2(8,0),p+Vector2(8,0),ink,3.,true)
		b.draw_line(p-Vector2(0,8),p+Vector2(0,8),ink,3.,true)
