extends Control
## Quick selection only: selecting a sector never creates a blueprint or spends resources.
## Inner band recalls a branch's last piece; the outer band chooses a specific piece.
const GROUPS := [
	{"name":"СТЕНЫ","color":"deb583","kits":["fence","wall","edge_wall"]},
	{"name":"ЯРУСЫ","color":"98c7bd","kits":["frame","deck","stairs","watchtower"]},
	{"name":"ОРУДИЯ","color":"e6aa77","kits":["turret","catapult","cannon"]},
	{"name":"ЛОВУШКИ","color":"b9b0d1","kits":["spikes","gustplate","rollstone","stoneBasket"]},
]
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

# Input and paint have independent lifetimes: releasing F arms a blueprint NOW.
# Only the ornament remains for a few frames; it is not an input control.
const REVEAL := .19
const SETTLE := .16
const RELEASE := .14
var reveal_time := 0.0
var focus_time := SETTLE
var tail_time := RELEASE
var tail_commit := false
var focus_start := 0.0
var focus_end := 0.0
var draw_origin := Vector2.ZERO
var draw_zoom := 1.0
var wedge_meshes := {}
var icon_meshes := {}
var rim_mesh := PackedVector2Array()
var rim_facets: Array[PackedVector2Array] = []
var joiner := PackedVector2Array([Vector2(0,-6),Vector2(4.5,0),Vector2(0,6),Vector2(-4.5,0)])
var hub_mark := PackedVector2Array([Vector2(-14,-18),Vector2(0,-32),Vector2(14,-18),Vector2(0,-4),Vector2(-14,-18)])

func setup(session: Node3D) -> void:
	game=session
	name="BuildWheel"
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	focus_mode=Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index=50
	font=ThemeDB.fallback_font
	_bake_ornaments()
	hide()
	set_process(false)

func _scale_factor() -> float:
	return maxf(.12,minf(1.19 if _compact() else 1.05,minf(size.x/640.0,size.y/650.0)))

func _compact() -> bool:
	return get_window().size.y<490 or get_window().size.x<780
func _center_point() -> Vector2:
	return (size*.5).round()

func _can_open() -> bool:
	if not game or not game.updating or not game.play_focused or game.hp<=0 or get_tree().paused: return false
	var focus:=get_viewport().gui_get_focus_owner()
	return not (focus and focus.is_visible_in_tree() and not is_ancestor_of(focus))

func _open(device := -1) -> void:
	if not _can_open(): return
	opened=true
	reveal_time=0.0
	focus_time=SETTLE
	tail_time=RELEASE
	tail_commit=false
	pad=device
	branch=-1
	piece=-1
	cursor=Vector2.ZERO
	stick=Vector2.ZERO
	visible_pointer=Input.mouse_mode==Input.MOUSE_MODE_VISIBLE and device<0 and DisplayServer.get_name()!="headless"
	if visible_pointer:
		original_mouse=get_viewport().get_mouse_position()
		get_viewport().warp_mouse(_center_point())
	show()
	set_process(true)
	queue_redraw()

func close_wheel(commit := false, restore_cursor := true) -> void:
	if not opened: return
	var choice:=selected_piece()
	var on_pad:=pad>=0
	var note:=restriction(choice) if choice!="" and commit else ""
	opened=false
	tail_commit=commit and choice!="" and note==""
	# Nothing to animate after an unseen tap or loss of focus.
	if not restore_cursor or not _can_open() or reveal_time<=.01:
		_finish_tail()
	else:
		tail_time=0.0
		queue_redraw()
	if visible_pointer and restore_cursor: get_viewport().warp_mouse(original_mouse)
	visible_pointer=false
	pad=-1
	if not commit or choice=="": return
	if note!="":
		game._say(note)
		return
	history[branch]=piece
	pad_blueprint=on_pad
	game.build.choose(choice)
	# Intentionally no placement here. Existing snap, payment, history and co-op path owns it.

func _finish_tail() -> void:
	tail_time=RELEASE
	hide()
	set_process(false)

func _sector_angle() -> float:
	return FIRST+QUAD*branch+QUAD*(piece+.5)/GROUPS[branch].kits.size()

func _focus_angle() -> float:
	return lerp_angle(focus_start,focus_end,_out(focus_time/SETTLE))

func _changed(old_group: int, old_slot: int) -> void:
	if branch<0 or (old_group==branch and old_slot==piece): return
	var wanted:=_sector_angle()
	focus_start=_focus_angle() if old_group>=0 else wanted
	focus_end=wanted
	focus_time=0.0

func _out(t: float) -> float:
	var x:=1.0-clampf(t,0.0,1.0)
	return 1.0-x*x*x

func selected_piece() -> String:
	if branch<0 or piece<0: return ""
	return str(GROUPS[branch].kits[piece])

func track_pointer(next: Vector2) -> void:
	var old_group:=branch
	var old_slot:=piece
	cursor=next.limit_length(OUTER+14.0)
	var length:=cursor.length()
	if length<DEAD:
		branch=-1
		piece=-1
	else:
		var az:=fposmod(cursor.angle()-FIRST,TAU)
		branch=clampi(floori(az/QUAD),0,3)
		var count:int=GROUPS[branch].kits.size()
		piece=clampi(floori(fposmod(az,QUAD)/QUAD*count),0,count-1) if length>=SPLIT else int(history[branch])
	_changed(old_group,old_slot)
	queue_redraw()

func _select_pair(group: int, slot: int) -> void:
	var old_group:=branch
	var old_slot:=piece
	branch=posmod(group,GROUPS.size())
	var count:int=GROUPS[branch].kits.size()
	piece=posmod(slot,count)
	var angle:=FIRST+QUAD*branch+QUAD*(piece+.5)/count
	cursor=Vector2.from_angle(angle)*201.0
	_changed(old_group,old_slot)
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

func _process(dt: float) -> void:
	if not opened:
		tail_time=minf(RELEASE,tail_time+dt)
		if tail_time>=RELEASE or not _can_open(): _finish_tail()
		else: queue_redraw()
		return
	if not _can_open() or (pad>=0 and (game.crew.local_player or pad not in Input.get_connected_joypads())):
		close_wheel(false,false)
		return
	if reveal_time<REVEAL or focus_time<SETTLE:
		reveal_time=minf(REVEAL,reveal_time+dt)
		focus_time=minf(SETTLE,focus_time+dt)
		queue_redraw()

func _input(event: InputEvent) -> void:
	if handle(event): get_viewport().set_input_as_handled()

func handle(event: InputEvent) -> bool:
	if not is_inside_tree() or not is_instance_valid(game) or not game.updating: return false
	if event is InputEventKey and event.physical_keycode==KEY_F and (not event.pressed or not (event.ctrl_pressed or event.meta_pressed or event.alt_pressed)):
		if event.echo: return opened
		if event.pressed:
			if not opened: _open()
		elif opened and pad<0:
			close_wheel(_can_open())
			return true
		return opened
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return handle_pad(event,Input.get_connected_joypads())
	if not opened: return false
	if event is InputEventMouseMotion:
		track_pointer((event.position-_center_point())/_scale_factor() if visible_pointer else cursor+event.relative/_scale_factor())
		return true
	if event is InputEventMouseButton:
		if event.pressed:
			if event.button_index==MOUSE_BUTTON_RIGHT: close_wheel()
			elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and branch>=0:
				_select_pair(branch,piece+(1 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -1))
		return true
	if event is InputEventKey:
		# Keyboard/P2 retains its own arrows, action and service keys.
		if event.physical_keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN,KEY_PERIOD,KEY_SLASH]: return false
		if event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_ESCAPE: close_wheel()
				KEY_TAB:
					var group:=posmod(branch+(-1 if event.shift_pressed else 1),GROUPS.size()) if branch>=0 else (3 if event.shift_pressed else 0)
					_select_pair(group,history[group])
				KEY_1,KEY_2,KEY_3,KEY_4:
					if branch>=0 and event.physical_keycode-KEY_1<GROUPS[branch].kits.size():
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
			close_wheel()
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

func _bake_band(inner: float, outer: float, a: float, z: float, key: String) -> void:
	var steps:=maxi(5,ceili(24*(z-a)))
	var border:=_arc_points(outer,a,z,steps)
	var poly:=border.duplicate()
	poly.append_array(_arc_points(inner,z,a,steps))
	wedge_meshes[key]=[poly,border]

func _bake_ornaments() -> void:
	const BEVEL := 32
	rim_mesh=_arc_points(OUTER+4.0,FIRST,FIRST+TAU,BEVEL)
	for k in range(BEVEL):
		var start:=FIRST+k*TAU/BEVEL
		rim_facets.append(PackedVector2Array([Vector2.from_angle(start)*(OUTER-.4),rim_mesh[k],rim_mesh[k+1],Vector2.from_angle(start+TAU/BEVEL)*(OUTER-.4)]))
	for n in GROUPS.size():
		var group:Dictionary=GROUPS[n]
		var a:=FIRST+QUAD*n
		_bake_band(92,151,a+.017,a+QUAD-.017,group.name)
		for i in group.kits.size():
			var id:String=group.kits[i]
			_bake_band(156,OUTER,a+QUAD*i/group.kits.size()+.008,a+QUAD*(i+1)/group.kits.size()-.008,id)
			var layers: Array=[[],[]]
			for j in 2:
				for coords:Array in ICONS[id][j]:
					var points:=PackedVector2Array()
					for k in range(0,coords.size(),2):
						points.append(Vector2(coords[k]-12,coords[k+1]-10))
					var outline:=points.duplicate()
					outline.append(points[0])
					layers[j].append([points,outline])
			icon_meshes[id]=layers

func _band(key: String, fill: Color, rim: Color) -> void:
	var geometry:Array=wedge_meshes[key]
	draw_colored_polygon(geometry[0],fill)
	draw_polyline(geometry[1],rim,1.4,true)

func _pose(offset:=Vector2.ZERO, relative_scale:=1.0, angle:=0.0) -> void:
	draw_set_transform(draw_origin+offset*draw_zoom,angle,Vector2.ONE*draw_zoom*relative_scale)

func _text(value: String, at: Vector2, width: float, point: int, color: Color) -> void:
	var origin:=at+Vector2(-width*.5,0)
	# Keep lettering crisp over bright terrain rather than darkening the whole arena.
	draw_string_outline(font,origin,value,HORIZONTAL_ALIGNMENT_CENTER,width,point,3,Color("#100c16de"))
	draw_string(font,origin,value,HORIZONTAL_ALIGNMENT_CENTER,width,point,color)

func _icon(id: String, center: Vector2, zoom: float, color: Color) -> void:
	var shape:Array=ICONS[id]
	var layers:Array=icon_meshes[id]
	var shade:=Color(str(shape[2])).lerp(color,.20)
	var lit:=Color(str(shape[3])).lerp(color,.15)
	var shadow:=Color("#1b1916")
	if color==Color("#9a9f99"):
		shade=shade.lerp(Color("#73746a"),.55)
		lit=lit.lerp(Color("#8c8d7f"),.6)
	_pose(center+Vector2(1.45,2.1)*zoom,zoom)
	for path:Array in layers[0]: draw_colored_polygon(path[0],shadow)
	_pose(center,zoom)
	for path:Array in layers[0]:
		draw_colored_polygon(path[0],shade)
		draw_polyline(path[1],shadow,1.30/zoom,true)
	for path:Array in layers[1]:
		draw_colored_polygon(path[0],lit)
		draw_polyline(path[1],shade.darkened(.28),1.0/zoom,true)
	_pose()

func _draw_focus(angle: float, radius: float, tint: Color, strength: float, span: float) -> void:
	if strength<=.01: return
	draw_arc(Vector2.ZERO,radius,angle-span,angle+span,16,Color(INK,strength),5.2,true)
	draw_arc(Vector2.ZERO,radius,angle-span,angle+span,16,Color(tint,strength),2.6,true)
	_pose(Vector2.from_angle(angle)*radius,1.0,angle+PI*.5)
	draw_colored_polygon(joiner,Color(GOLD,strength))
	_pose()

func _draw() -> void:
	draw_origin=_center_point()
	draw_zoom=_scale_factor()
	_pose()
	if not opened:
		if tail_time>=RELEASE: return
		var t:=_out(tail_time/RELEASE)
		if tail_commit and branch>=0:
			# A small travelling seal on the chosen rim, never a modal closing overlay.
			_draw_focus(_sector_angle(),OUTER+4.0+9.0*t,Color(GROUPS[branch].color),1.0-t,.15*(1.0-t)+.025)
		else:
			draw_arc(Vector2.ZERO,86.0-8.0*t,FIRST,FIRST+TAU,48,Color(DIM,(1.0-t)*.65),1.2,true)
		return
	# The world is left uncovered; contrast comes from the wells, not a screen-sized veil.
	var open_t:=clampf(reveal_time/REVEAL,0.0,1.0)
	var compact:=_compact()
	var rim_t:=_out(open_t/.72)
	draw_zoom*=lerpf(.82,1.0,rim_t)
	_pose()
	for k in rim_facets.size():
		var tone:=Color("#bd9a68cc") if k%4==0 else (Color("#99774ebf") if k%2==0 else Color("#7d5a40cc"))
		draw_colored_polygon(rim_facets[k],Color(tone,tone.a*(.22+.78*rim_t)))
	draw_polyline(rim_mesh,Color("#3a2831cc"),1.25,true)
	for n in range(4):
		var accent:=Color(GROUPS[n].color)
		var a:=FIRST+QUAD*n
		var b:=a+QUAD
		var dir:=Vector2.from_angle((a+b)*.5)
		var active:=branch==n
		var unfold:=_out((open_t-.042*n)/.86)
		var glide:=dir*(1.0-unfold)*-19.0
		_pose(glide)
		var well:=INK.lerp(accent,.27 if active else .08)
		well.a=(.76 if active else .55)*(.30+.70*unfold)
		_band(GROUPS[n].name,well,accent if active else Color(accent.darkened(.42),.72))
		_text(GROUPS[n].name,dir*(133.0 if n%2==1 else 121.0)+Vector2(0,4),144,19 if compact else 15,accent.lightened(.18) if active else accent)
		var kits:Array=GROUPS[n].kits
		for i in range(kits.size()):
			var id:String=kits[i]
			_pose(glide)
			var inner_a:=a+QUAD*i/kits.size()
			var inner_b:=a+QUAD*(i+1)/kits.size()
			var lit:=active and piece==i
			var blocked:=restriction(id)!=""
			var fg:=GOLD if lit else (Color("#9a9f99") if blocked else Color("#d0d6ca"))
			var cell_fill:=Color("#211b24")
			if active: cell_fill=cell_fill.lerp(accent,.10)
			if lit: cell_fill=cell_fill.lerp(accent,.32)
			cell_fill.a=(.82 if lit else (.60 if active else .50))*(.25+.75*unfold)
			_band(id,cell_fill,accent if lit else Color("#a181667b"))
			if lit:
				# Carved brass corners belong to the target, while the little diamond catches up.
				for edge:float in [inner_a+.023,inner_b-.023]:
					var v:=Vector2.from_angle(edge)
					draw_line(v*233.0,v*244.0,GOLD,2.1,true)
				draw_arc(Vector2.ZERO,159.0,inner_a+.025,inner_b-.025,12,Color(accent,.86),1.6,true)
			var point:=Vector2.from_angle((inner_a+inner_b)*.5)*202.0
			# Slight weight on focus; the lettering never bounces or spins.
			var pulse:=sin(PI*clampf(focus_time/SETTLE,0.0,1.0)) if lit else 0.0
			var icon_scale:float=(1.87 if compact else 1.48)+(.16+.13*pulse if lit else 0.0)
			_icon(id,point+glide+Vector2(0,-2 if compact else -6),icon_scale*(.88+.12*unfold),fg)
			_pose(glide)
			if not compact: _text(SHORT[id],point+Vector2(0,26),105,14,fg)
			if blocked:
				# Compact locked marker; actual reason (including camp level) is underneath the wheel.
				var lock:=Vector2.from_angle((inner_a+inner_b)*.5)*236.0
				draw_line(lock+Vector2(-3,0),lock+Vector2(3,0),Color("#979b8e"),1.8,true)
	_pose()
	if branch>=0: _draw_focus(_focus_angle(),OUTER+4.5,Color(GROUPS[branch].color),1.0,.13)
	draw_circle(Vector2.ZERO,86,Color("#18131cbf"),true,-1.0,true)
	draw_circle(Vector2.ZERO,86,Color("#9c7a61cc"),false,1.2,true)
	var chosen:=selected_piece()
	var active_color:=Color(GROUPS[branch].color) if branch>=0 else GOLD
	if chosen!="":
		_icon(chosen,Vector2(0,-25),2.18,active_color)
		_text(SHORT[chosen],Vector2(0,22),164,24 if compact else 21,GOLD)
		_text("ЧЕРТЁЖ %02d / %02d"%[piece+1,GROUPS[branch].kits.size()],Vector2(0,43),160,15 if compact else 12,DIM)
	else:
		# A joiner's mark, not a cursor or a weapon reticle.
		draw_polyline(hub_mark,GOLD,2.0,true)
		draw_line(Vector2(-6,-18),Vector2(6,-18),GOLD,1.5,true)
		_text("Что строим?",Vector2(0,23),162,24 if compact else 20,GOLD)
		_text("ВЫБЕРИ ВЕТКУ",Vector2(0,44),160,15 if compact else 12,DIM)
	if not compact:
		_plate_line(-278,105)
		_text("ЧЕРТЕЖИ ФОРТА",Vector2(0,-273),260,19,GOLD)
	if not visible_pointer and not cursor.is_zero_approx():
		# Captured-mouse mode uses a virtual cursor and never releases the gameplay mouse.
		draw_circle(cursor,5,Color("#15201e"),true,-1.0,true)
		draw_circle(cursor,3,GOLD,true,-1.0,true)
	var tip:="Веди к детали на внешнем кольце"
	if chosen!="":
		var lock_reason:=restriction(chosen)
		if lock_reason!="": tip=lock_reason
		elif game.creator: tip="Без затрат · Мгновенная постройка"
		else: tip=game.build.blueprint_bill_label(game.build.blueprint_bill(chosen)).capitalize()
	_text(tip,Vector2(0,277),510,21 if compact else 18,GOLD)
	var controls:="LB: выбор  ·  RB: поставить  ·  B: отмена" if pad>=0 else "Отпусти F: выбор  ·  ЛКМ: поставить  ·  Esc: отмена"
	_text(controls,Vector2(0,303),610,19 if compact else 15,Color("#eaeadf"))

func _plate_line(y: float, gap: float) -> void:
	for signum in [-1,1]:
		var a:=Vector2(signum*gap,y)
		draw_line(a,Vector2(signum*(gap+48),y),Color("#b19570"),1.0,true)
		draw_circle(a,2.1,Color("#c5ab7d"),true,-1.0,true)
