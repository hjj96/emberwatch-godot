extends Control
## Quick selection only: selecting a sector never creates a blueprint or spends resources.
## Inner band recalls a branch's last piece; the outer band chooses a specific piece.
const GROUPS := [
	{"name":"СТЕНЫ","color":"deb583","kits":["fence","wall","edge_wall"]},
	{"name":"ЯРУСЫ","color":"98c7bd","kits":["frame","deck","stairs","watchtower"]},
	{"name":"ОРУДИЯ","color":"e6aa77","kits":["turret","catapult","cannon"]},
	{"name":"ЛОВУШКИ","color":"b9b0d1","kits":["spikes","gustplate","rollstone","stoneBasket"]},
]
# The opening uses the same four directions, with a single choice per sector.
const QUICK := ["turret","fence","wall","all"]
const QUICK_HINTS := ["Стреляет сама","Задержит орков","Прочная преграда","Все чертежи"]
const SHORT := {"fence":"Забор","wall":"Стена","edge_wall":"Стена яруса","frame":"Опора","deck":"Помост","stairs":"Лестница","watchtower":"Башня","turret":"Баллиста","catapult":"Катапульта","cannon":"Пушка","spikes":"Шипы","gustplate":"Вихрь","rollstone":"Валун","stoneBasket":"Корзина"}
const FIRST := -3.0*PI/4.0
const QUAD := PI/2.0
const DEAD := 79.0
const SPLIT := 157.0
const OUTER := 246.0
const GOLD := Color("#ffe4ac")
const INK := Color("#231b24")
const DIM := Color("#adbbb4")
# Hand-cut silhouette, raised faces and seams in a 24 x 20 miniature.
# Timber, iron and stone are colour-coded; these are not flat line icons.
const ICONS := {
	"fence":[[[1,17,1,7,4,2,7,7,7,17],[8,17,8,6,11,0,14,6,14,17],[15,17,15,7,18,2,21,7,21,17]],[[0,11,22,10,22,13,0,14]],"bf9464","dbb986"],
	"wall":[[[0,18,0,8,5,8,5,3,10,3,10,7,15,7,15,3,20,3,20,7,23,7,23,18]],[[1,13,8,13,8,17,1,17],[9,9,16,9,16,12,9,12],[17,13,22,13,22,17,17,17]],"a6ac9c","d3d4bd"],
	"edge_wall":[[[1,16,1,7,16,1,22,4,22,14,7,19]],[[1,7,16,1,22,4,7,10],[9,11,15,9,15,15,9,17]],"9b9e8d","d7d1b3"],
	"frame":[[[2,18,2,3,21,3,21,18,17,18,17,7,6,7,6,18]],[[5,12,11,6,14,6,5,16],[13,7,16,7,19,10,19,13]],"b49270","e4c698"],
	"deck":[[[0,9,14,2,23,7,23,11,9,19,0,13]],[[1,9,5,7,14,12,9,15],[7,6,10,5,18,9,15,11],[12,4,15,2,22,7,19,8]],"9d7657","dfbf94"],
	"stairs":[[[0,17,5,17,5,12,11,12,11,7,17,7,17,2,23,2,23,7,6,19,0,19]],[[5,12,11,12,11,14,5,15],[11,7,17,7,17,9,11,10],[17,2,22,2,22,4,17,5]],"9f7959","e3bf8a"],
	"watchtower":[[[3,19,6,6,4,6,4,2,20,2,20,6,18,6,21,19,17,19,15,7,9,7,7,19]],[[5,2,19,2,19,5,5,5],[10,7,13,7,13,9,10,9],[10,11,13,11,13,13,10,13],[10,15,13,15,13,17,10,17]],"a47e55","e6c694"],
	"turret":[[[1,2,5,3,12,8,19,3,23,2,21,6,15,10,21,15,19,17,12,12,5,17,2,15,9,10,3,6]],[[10,14,11,1,13,1,14,14,16,19,8,19],[1,1,2,1,5,7,3,7],[20,6,22,1,23,1,22,7]],"b89071","d6d3bf"],
	"catapult":[[[1,13,18,13,21,17,19,19,16,18,7,18,4,20,1,18],[8,13,11,7,14,13]],[[2,2,7,4,10,2,11,4,9,7,18,14,16,16,6,8,3,7]],"b18765","e0c3a2"],
	"cannon":[[[0,10,18,2,23,8,6,16],[3,15,5,13,9,13,12,16,10,19,5,19],[12,15,19,15,23,18,15,19]],[[14,4,17,3,21,8,18,10],[3,11,7,9,10,13,6,15]],"9caaab","e5cda9"],
	"spikes":[[[0,16,4,6,8,16],[7,16,12,1,16,16],[15,16,19,5,23,16],[0,16,22,16,21,19,1,19]],[[4,6,5,15,2,15],[12,2,12,15,9,15],[19,6,19,15,16,15]],"8d9e9c","d7e4dc"],
	"gustplate":[[[0,16,13,12,23,16,11,20],[10,14,14,10,6,9,2,6,5,3,14,1,21,3,22,5,17,8,9,7,11,5,17,5,18,4,13,3,7,5,6,6,12,8,18,9,15,12]],[[0,16,11,18,22,15,12,19],[6,4,14,2,19,3,13,3,8,5]],"9f8ab3","e4cee9"],
	"rollstone":[[[2,11,2,6,7,1,15,0,21,5,20,12,14,16,7,16],[1,17,19,17,22,14,23,18,21,19,1,19]],[[3,6,7,2,14,1,16,5,9,8],[9,9,16,6,20,6,18,11,14,14]],"99a596","d4dac6"],
	"stoneBasket":[[[1,8,22,8,19,19,4,19],[3,8,6,3,10,3,14,8],[12,8,16,1,21,3,22,8]],[[3,9,21,9,21,11,3,11],[4,14,20,14,20,16,4,16],[5,7,7,4,10,4,12,7],[14,7,17,2,20,4,20,7]],"a2896c","d4ccb2"],
}
var game: Node3D
var opened := false
var quick := false
var can_go_back := false
var branch := -1
var piece := -1
var history := [0,0,0,0]
var cursor := Vector2.ZERO # HUD design coordinates, including when system mouse is captured
var original_mouse := Vector2.ZERO
var visible_pointer := false
var pad := -1
var stick := Vector2.ZERO
var pad_blueprint := false
var font: Font

func setup(session: Node3D) -> void:
	game=session
	name="BuildWheel"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index=50
	font=ThemeDB.fallback_font
	hide()
	set_process(false)

func _scale_factor() -> float:
	return maxf(.12,minf(1.05,minf(size.x/570.0,size.y/650.0)))
func _center_point() -> Vector2:
	return (size*.5).round()

func _can_open() -> bool:
	if not game or not game.updating or not game.play_focused or game.hp<=0 or get_tree().paused: return false
	if game.journey and game.journey.blocked(): return false
	var focus:=get_viewport().gui_get_focus_owner()
	return not (focus and focus.is_visible_in_tree() and not is_ancestor_of(focus))

func _open(device := -1) -> void:
	if not _can_open(): return
	game.cancel_melee_input()
	opened=true
	pad=device
	visible_pointer=Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and device<0 and DisplayServer.get_name()!="headless"
	if visible_pointer: original_mouse=get_viewport().get_mouse_position()
	can_go_back=game.journey!=null and game.siege.wave==1
	_set_page(can_go_back)
	show()
	set_process(true)

func _set_page(simple: bool) -> void:
	quick=simple
	branch=0 if simple else -1
	piece=branch
	cursor=Vector2.ZERO
	stick=Vector2.ZERO
	if visible_pointer: get_viewport().warp_mouse(_center_point())
	queue_redraw()

func _back() -> void:
	if can_go_back and not quick: _set_page(true)
	else: close_wheel()

func close_wheel(commit := false, restore_cursor := true) -> void:
	if not opened: return
	var choice:=selected_piece()
	if commit and choice=="all":
		_set_page(false)
		return
	var on_pad:=pad>=0
	var note:=restriction(choice) if choice!="" and commit else ""
	opened=false
	hide()
	set_process(false)
	if visible_pointer and restore_cursor: get_viewport().warp_mouse(original_mouse)
	visible_pointer=false
	pad=-1
	if not commit or choice=="": return
	if note!="":
		game._say(note)
		return
	if not quick: history[branch]=piece
	pad_blueprint=on_pad
	game.build.choose(choice)
	game.build.preview()
	# Intentionally no placement here. Existing snap, payment, history and co-op path owns it.

func selected_piece() -> String:
	if branch<0 or piece<0: return ""
	if quick: return QUICK[branch]
	return str(GROUPS[branch].kits[piece])

func track_pointer(next: Vector2) -> void:
	cursor=next.limit_length(OUTER+14.0)
	var length:=cursor.length()
	if length<DEAD:
		branch=0 if quick else -1
		piece=branch
	else:
		var az:=fposmod(cursor.angle()-FIRST,TAU)
		branch=clampi(floori(az/QUAD),0,3)
		var count:int=GROUPS[branch].kits.size()
		if quick: piece=0
		else: piece=clampi(floori(fposmod(az,QUAD)/QUAD*count),0,count-1) if length>=SPLIT else int(history[branch])
	queue_redraw()

func _select_pair(group: int, slot: int) -> void:
	branch=posmod(group,GROUPS.size())
	var count:int=1 if quick else GROUPS[branch].kits.size()
	piece=posmod(slot,count)
	var angle:=FIRST+QUAD*branch+QUAD*(piece+.5)/count
	cursor=Vector2.from_angle(angle)*201.0
	queue_redraw()

func restriction(id: String) -> String:
	# Dynamic rules shared with placement. Do not copy mode lists or basket caps here.
	if id=="": return ""
	var b:Node3D=game.build
	if game.creator and game.siege.phase!="prep": return "Строй между испытаниями"
	if id=="watchtower": return game.watchtower.gate(b.storeys.story)
	if id=="stoneBasket": return b.basket_reason()
	if id=="rollstone": return b.boulder_reason()
	var lvl:=1
	if b.storeys.KITS.has(id):
		if game.siege.phase!="prep": return "Форт строится между волнами"
		lvl=int(b.storeys.story)+1
	elif b.traps.has(id):
		if game.siege.phase!="prep": return "Ловушки ставятся между волнами"
		lvl=int(b.traps[id].camp)
	elif id in b.mounts.RIGS:
		lvl=b.mounts.level(id)
	return "Нужен костёр уровня %d (P)"%lvl if game.progress.camp_level<lvl else ""

func _process(_dt: float) -> void:
	if not _can_open(): close_wheel()
	elif pad>=0 and (game.crew.local_player or pad not in Input.get_connected_joypads()): close_wheel()

func _input(event: InputEvent) -> void:
	if handle(event): get_viewport().set_input_as_handled()

func handle(event: InputEvent) -> bool:
	if not is_inside_tree() or not is_instance_valid(game) or not game.updating: return false
	if game.journey and game.journey.blocked():
		close_wheel()
		return false
	if event is InputEventKey and event.physical_keycode==KEY_E and (not event.pressed or not (event.ctrl_pressed or event.meta_pressed or event.alt_pressed)):
		if event.echo: return opened
		if event.pressed:
			if not opened: _open()
		return opened
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return handle_pad(event,Input.get_connected_joypads())
	if not opened: return false
	if event is InputEventMouseMotion:
		track_pointer((event.position-_center_point())/_scale_factor() if visible_pointer else cursor+event.relative/_scale_factor())
		return true
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index==MOUSE_BUTTON_RIGHT: _back()
			elif event.button_index==MOUSE_BUTTON_LEFT:
				if branch<0: _select_pair(0,history[0])
				close_wheel(_can_open())
			elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
				var down: bool=event.button_index==MOUSE_BUTTON_WHEEL_DOWN
				if quick:
					_select_pair(branch+(1 if down else -1),0)
					return true
				if branch<0: _select_pair(0,history[0])
				if down and piece+1==GROUPS[branch].kits.size(): _select_pair(branch+1,0)
				elif not down and piece==0: _select_pair(branch-1,-1)
				else: _select_pair(branch,piece+(1 if down else -1))
		return true
	if event is InputEventKey:
		# Keyboard/P2 retains its own arrows, action and service keys.
		if event.physical_keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_PERIOD,KEY_SLASH]: return false
		if event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_ESCAPE: _back()
				KEY_ENTER,KEY_KP_ENTER:
					if game.journey: close_wheel(_can_open())
				KEY_TAB:
					var group:=posmod(branch+(-1 if event.shift_pressed else 1),GROUPS.size()) if branch>=0 else (3 if event.shift_pressed else 0)
					_select_pair(group,history[group])
				KEY_1,KEY_2,KEY_3,KEY_4:
					if quick: _select_pair(event.physical_keycode-KEY_1,0)
					elif branch>=0 and event.physical_keycode-KEY_1<GROUPS[branch].kits.size():
						_select_pair(branch,event.physical_keycode-KEY_1)
		return true
	return false

func handle_pad(event: InputEvent, ids: PackedInt32Array) -> bool:
	# A connected second Viking owns the pad. Never consume their controls.
	if game.crew.local_player: return false
	if ids.is_empty() or event.device!=ids[0]: return false
	if event is InputEventJoypadButton:
		if event.button_index==JOY_BUTTON_LEFT_SHOULDER:
			if event.pressed and not opened: _open(event.device)
			elif not event.pressed and opened and pad==event.device:
				close_wheel(_can_open())
				return true
			return opened and pad==event.device
		if opened and pad==event.device and event.button_index==JOY_BUTTON_B and event.pressed:
			_back()
			return true
		if opened and game.journey and pad==event.device and event.button_index==JOY_BUTTON_A and event.pressed:
			close_wheel(_can_open())
			return true
		if not opened and pad_blueprint and game.build.selected!="" and event.button_index==JOY_BUTTON_RIGHT_SHOULDER and _can_open():
			if event.pressed: game.confirm_build_selection()
			return true
	if opened and event.device==pad and event is InputEventJoypadMotion:
		if event.axis==JOY_AXIS_RIGHT_X: stick.x=event.axis_value
		elif event.axis==JOY_AXIS_RIGHT_Y: stick.y=event.axis_value
		else: return false
		track_pointer(stick*OUTER)
		return true
	return false

func _arc_points(radius: float, start: float, stop: float, samples: int) -> PackedVector2Array:
	var pts:=PackedVector2Array()
	for i in range(samples+1): pts.append(Vector2.from_angle(lerpf(start,stop,float(i)/float(samples)))*radius)
	return pts

func _band(inner: float, outer: float, a: float, z: float, fill: Color, rim: Color) -> void:
	var steps:=maxi(5,ceili(24*(z-a)))
	var border:=_arc_points(outer,a,z,steps)
	var poly:=border.duplicate()
	poly.append_array(_arc_points(inner,z,a,steps))
	draw_colored_polygon(poly,fill)
	draw_polyline(border,rim,1.3,true)

func _text(value: String, at: Vector2, width: float, point: int, color: Color) -> void:
	var origin:=at+Vector2(-width*.5,0)
	# Keep lettering crisp over bright terrain rather than darkening the whole arena.
	draw_string_outline(font,origin,value,HORIZONTAL_ALIGNMENT_CENTER,width,point,3,Color("#100c16de"))
	draw_string(font,origin,value,HORIZONTAL_ALIGNMENT_CENTER,width,point,color)

func _shape(path: Array, center: Vector2, zoom: float) -> PackedVector2Array:
	var pts:=PackedVector2Array()
	for n in range(0,path.size(),2):
		pts.append(center+(Vector2(path[n],path[n+1])-Vector2(12,10))*zoom)
	return pts

func _icon(id: String, center: Vector2, zoom: float, color: Color) -> void:
	var shape:Array=ICONS[id]
	var shade:=Color(str(shape[2])).lerp(color,.20)
	var lit:=Color(str(shape[3])).lerp(color,.15)
	var shadow:=Color("#1b1916")
	if color==Color("#9a9f99"):
		shade=shade.lerp(Color("#73746a"),.55)
		lit=lit.lerp(Color("#8c8d7f"),.6)
	for outline:Array in shape[0]:
		var shadow_shape:=_shape(outline,center+Vector2(1.45,2.1)*zoom,zoom)
		draw_colored_polygon(shadow_shape,shadow)
		var pts:=_shape(outline,center,zoom)
		draw_colored_polygon(pts,shade)
		pts.append(pts[0])
		draw_polyline(pts,shadow,1.30,true)
	for highlight:Array in shape[1]:
		var pts:=_shape(highlight,center,zoom)
		draw_colored_polygon(pts,lit)
		pts.append(pts[0])
		draw_polyline(pts,shade.darkened(.28),1.0,true)

func _draw() -> void:
	if not opened: return
	var scale_ui:=_scale_factor()
	draw_rect(Rect2(Vector2.ZERO,size),Color("#15121a2e"))
	draw_set_transform(_center_point(),0.0,Vector2.ONE*scale_ui)
	# Only the narrow cut edge is opaque wood. No disc under the wedges:
	# the arena is visible through each sector, including the center seams.
	const BEVEL := 32
	var rim:=_arc_points(OUTER+4.0,FIRST,FIRST+TAU,BEVEL)
	for k in range(BEVEL):
		var angle:=FIRST+k*TAU/BEVEL
		var next:=angle+TAU/BEVEL
		var facet:=PackedVector2Array([Vector2.from_angle(angle)*(OUTER-.4),rim[k],rim[k+1],Vector2.from_angle(next)*(OUTER-.4)])
		draw_colored_polygon(facet,Color("#bd9a68cc") if k%4==0 else (Color("#99774ebf") if k%2==0 else Color("#7d5a40cc")))
	draw_polyline(rim,Color("#3a2831cc"),1.25,true)
	if quick:
		_draw_quick()
		_draw_cursor()
		return
	for n in range(4):
		var accent:=Color(GROUPS[n].color)
		var a:=FIRST+QUAD*n
		var b:=a+QUAD
		var dir:=Vector2.from_angle((a+b)*.5)
		var active:=branch==n
		var well:=INK.lerp(accent,.27 if active else .08)
		well.a=.79 if active else .64
		_band(92,151,a+.017,b-.017,well,accent if active else Color(accent.darkened(.42),.72))
		_text(GROUPS[n].name,dir*121.0+Vector2(0,4),144,14,accent.lightened(.18) if active else accent)
		var kits:Array=GROUPS[n].kits
		for i in range(kits.size()):
			var id:String=kits[i]
			var inner_a:=a+QUAD*i/kits.size()
			var inner_b:=a+QUAD*(i+1)/kits.size()
			var lit:=active and piece==i
			var blocked:=restriction(id)!=""
			var fg:=GOLD if lit else (Color("#9a9f99") if blocked else Color("#d0d6ca"))
			var cell_fill:=Color("#211b24")
			if active: cell_fill=cell_fill.lerp(accent,.10)
			if lit: cell_fill=cell_fill.lerp(accent,.26)
			cell_fill.a=.88 if lit else (.68 if active else .60)
			_band(156,OUTER,inner_a+.008,inner_b-.008,cell_fill,accent if lit else Color("#a181667b"))
			var point:=Vector2.from_angle((inner_a+inner_b)*.5)*202.0
			_icon(id,point+Vector2(0,-6),1.65 if lit else 1.48,fg)
			_text(SHORT[id],point+Vector2(0,26),105,13,fg)
			if blocked:
				# Compact locked marker; actual reason (including camp level) is underneath the wheel.
				var lock:=Vector2.from_angle((inner_a+inner_b)*.5)*236.0
				draw_line(lock+Vector2(-3,0),lock+Vector2(3,0),Color("#979b8e"),1.8,true)
	draw_circle(Vector2.ZERO,86,Color("#18131cce"),true,-1.0,true)
	draw_circle(Vector2.ZERO,86,Color("#9c7a61cc"),false,1.2,true)
	var chosen:=selected_piece()
	var active_color:=Color(GROUPS[branch].color) if branch>=0 else GOLD
	if chosen!="":
		_icon(chosen,Vector2(0,-25),2.18,active_color)
		_text(SHORT[chosen],Vector2(0,22),164,21,GOLD)
		_text("ЧЕРТЁЖ %02d / %02d"%[piece+1,GROUPS[branch].kits.size()],Vector2(0,43),160,11,DIM)
	else:
		# A joiner's mark, not a cursor or a weapon reticle.
		draw_polyline(PackedVector2Array([Vector2(-14,-18),Vector2(0,-32),Vector2(14,-18),Vector2(0,-4),Vector2(-14,-18)]),GOLD,2.0,true)
		draw_line(Vector2(-6,-18),Vector2(6,-18),GOLD,1.5,true)
		_text("Что строим?" if pad>=0 else SHORT[GROUPS[0].kits[history[0]]],Vector2(0,23),162,20,GOLD)
		_text("ВЫБЕРИ ВЕТКУ" if pad>=0 else "ЛКМ ВЫБРАТЬ",Vector2(0,44),160,11,DIM)
	_plate_line(-278,105)
	_text("ЧЕРТЕЖИ ФОРТА",Vector2(0,-273),260,19,GOLD)
	_draw_cursor()
	var tip:="Веди к детали на внешнем кольце"
	if chosen!="":
		var lock_reason:=restriction(chosen)
		if lock_reason!="": tip=lock_reason
		elif game.creator: tip="Без затрат · Мгновенная постройка"
		else: tip=game.build.blueprint_bill_label(game.build.blueprint_bill(chosen)).capitalize()
	_text(tip,Vector2(0,277),510,18,GOLD)
	var controls:="LB выбрать  ·  RB поставить  ·  B отмена" if pad>=0 else "Колесо мыши  ·  ЛКМ выбрать  ·  ПКМ отмена"
	if can_go_back: controls="A выбрать  ·  B назад" if pad>=0 else "Колесо мыши  ·  ЛКМ выбрать  ·  ПКМ назад"
	_text(controls,Vector2(0,302),535,15,Color("#eaeadf"))

func _draw_cursor() -> void:
	if not visible_pointer and not cursor.is_zero_approx():
		draw_circle(cursor,5,Color("#15201e"),true,-1.0,true)
		draw_circle(cursor,3,GOLD,true,-1.0,true)

func _draw_quick() -> void:
	_plate_line(-278,105)
	_text("ПЕРВАЯ ОБОРОНА",Vector2(0,-273),260,19,GOLD)
	for n in QUICK.size():
		var id:String=QUICK[n]
		var active:=branch==n
		var color:=GOLD if active else Color("#ddd2c5")
		var angle:=FIRST+QUAD*n
		var at:=Vector2.from_angle(angle+QUAD*.5)*164
		_band(92,OUTER,angle+.012,angle+QUAD-.012,Color("#75462aeb") if active else Color("#211b24d9"),color if active else Color("#a181667b"))
		if id=="all":
			for i in 4:
				draw_rect(Rect2(at+Vector2(-20+22*(i%2),-34+22*(i/2)),Vector2(17,17)),color)
		else:
			_icon(id,at+Vector2(0,-13),2.5,color)
		_text("%d · %s"%[n+1,SHORT.get(id,"Все")],at+Vector2(0,38),160,19,color)
	draw_circle(Vector2.ZERO,87,Color("#18131cf4"),true,-1.0,true)
	draw_circle(Vector2.ZERO,87,Color("#9c7a61"),false,1.2,true)
	var chosen:=selected_piece()
	_text(QUICK_HINTS[branch],Vector2(0,-4),166,16,GOLD)
	_text("A · выбрать" if pad>=0 else "ЛКМ · выбрать",Vector2(0,24),160,15,DIM)
	var tip:="Открыть полное кольцо чертежей"
	if chosen!="all":
		var cost:Dictionary=game.build.blueprint_bill(chosen)
		tip=("Цена · " if game.build._affords(cost) else "В сундуке не хватает · нужно ")+game.build.blueprint_bill_label(cost)
	_text(tip,Vector2(0,277),554,18,GOLD)
	_text("Стик · выбрать  ·  B отмена" if pad>=0 else "Колесо мыши или 1–4  ·  ПКМ отмена",Vector2(0,302),535,15,Color("#eaeadf"))

func _plate_line(y: float, gap: float) -> void:
	for signum in [-1,1]:
		var a:=Vector2(signum*gap,y)
		draw_line(a,Vector2(signum*(gap+48),y),Color("#b19570"),1.0,true)
		draw_circle(a,2.1,Color("#c5ab7d"),true,-1.0,true)
