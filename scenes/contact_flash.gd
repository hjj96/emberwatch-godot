extends Control
## One short confirmation for the whole field. Endpoints remain fixed in
## world space even when the camera follows a running player.
const UI = preload("res://scenes/ember_ui.gd")
const LANG = preload("res://scenes/language.gd")
const COLORS := {"ice":Color("#83defa"),"fire":Color("#ff9754"),"shatter":Color("#c6eeff"),"chain":Color("#b7a8ff"),"hit":UI.GOLD}
const LABELS := {"ice":"Замедление","fire":"Уязвимость","shatter":"Раскол","chain":"Цепь","hit":"Попадание"}
var g: Node3D
var _showing:=false
var _plate:=UI.box(Color(UI.INK,.88),UI.LINE,6)

func setup(game: Node3D) -> void:
	g=game
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _process(_dt: float) -> void:
	var record: RefCounted=g.arcade_horde.record
	var active: bool=not record.cue.is_empty() and g.now-record.cue.time<record.LIFE
	if active or _showing: queue_redraw()
	_showing=active

static func describe(game: Node3D, cue: Dictionary) -> String:
	var label: String=LANG.t(LABELS[cue.effect])
	if cue.count>1: label+=" ×%d"%cue.count
	var tower: String=game.battle_forge.combat.rules.catalog[cue.tower].name
	return "%s · %s"%[tower,label]

func _project(point: Vector2, above: float) -> Vector2:
	var pos:=Vector3(point.x,g.ground(point)+above,point.y)
	if g.cam.is_position_behind(pos): return Vector2.INF
	return g.cam.unproject_position(pos)

func _draw() -> void:
	if not _showing or not is_instance_valid(g): return
	var record: RefCounted=g.arcade_horde.record
	var cue: Dictionary=record.cue
	if cue.is_empty(): return
	var age:=clampf((g.now-cue.time)/record.LIFE,0,1)
	var a:=_project(cue.origin,1.4)
	var b:=_project(cue.at,1.0)
	var safe:=Rect2(Vector2(20,110),size-Vector2(40,244))
	var visible_a:=safe.has_point(a)
	var visible_b:=safe.has_point(b)
	var badge: Rect2=g.arcade_horde.minimap.alert_box()
	if b.x>badge.position.x and b.y<badge.end.y: visible_b=false
	if a.x>badge.position.x and a.y<badge.end.y: visible_a=false
	var fade:=1.0-smoothstep(.61,1.0,age)
	var tint:=Color(COLORS[cue.effect],fade)
	if visible_a:
		var ring:=14.0+smoothstep(0.0,.46,age)*13.0
		for i in 4:
			var turn:=i*PI*.5+age*.8
			draw_arc(a,ring,turn,turn+.95,9,Color(UI.INK,fade),4,true)
			draw_arc(a,ring,turn,turn+.95,9,tint,2,true)
	if visible_a and visible_b and age<.45:
		var trace:=Color(tint,(1.0-age/.45)*.62)
		draw_dashed_line(a,b,trace,1.6,6)
	if visible_b:
		for i in 6:
			var ray:=Vector2.from_angle(TAU*i/6)
			var distance:=10+25*smoothstep(0.0,.45,age)
			draw_line(b+ray*distance,b+ray*(distance+9*(1.0-age)),tint,2,true)
	var at:=b if visible_b else a
	var caption:=describe(g,cue)
	if not visible_b:
		# The player may already be intercepting another road. Never pin
		# a world-space impact to empty ground at the edge of the screen.
		var signals: RefCounted=g.arcade_horde.signals
		caption="%s · %s"%[signals.road(signals.side(cue.at)),caption]
		if not visible_a: at=Vector2(size.x*.5,size.y-165.0)
	var width:=UI.body().get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+22
	var left:=clampf(at.x-width*.5,10,size.x-width-10)
	var corner:=Vector2(left,maxf(112,at.y-53-age*18)).round()
	_plate.bg_color=Color(UI.INK,.87*fade)
	_plate.border_color=tint
	draw_style_box(_plate,Rect2(corner,Vector2(width,25)))
	draw_string(UI.body(),corner+Vector2(0,18),caption,HORIZONTAL_ALIGNMENT_CENTER,width,15,tint)
