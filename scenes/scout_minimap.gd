extends Control
## North-up view centred on the fire. Render the terrain once, then update the
## live contacts at the same cadence as the HUD and actual spawn forecast.
const UI = preload("res://scenes/ember_ui.gd")
const MEADOW = preload("res://scenes/meadow.gd")
const MID := Vector2(94,94)
const DISPLAY_SIZE := 162.0
const TOP := 14.0
const ALERT_SIZE := Vector2(284,25)
const RADIUS := 79.0
const FALL_OFF := 36.0
const SECTORS := 16
const ALERT := Color("#ff4932")
const IRON := Color("#302a26")
const BRASS := Color("#d88b31")
const NEEDLE := Color("#b5f2ff")
const HOT := Color("#ffac53")
var g: Node3D
var sketch: ImageTexture
var domain := float(preload("res://scenes/main_mode.gd").MAP_LIMIT)
var contacts := PackedVector2Array()
var markers: MultiMesh
var chiefs := PackedVector2Array()
var defense = preload("res://scenes/defense_damage.gd").new()
var fronts := {}
var urgent := false

func setup(live: Node3D) -> void:
	g = live
	g.add_child(defense)
	defense.setup(g)
	name = "ScoutMinimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -UI.EDGE
	offset_left = offset_right - MID.x*2
	offset_top = TOP
	offset_bottom = offset_top + MID.y*2
	# Scale the complete dial together with its already projected markers.
	pivot_offset = Vector2(MID.x*2,0)
	scale = Vector2.ONE*(DISPLAY_SIZE/(MID.x*2))
	domain = float(g.data.meta.limit)
	if DisplayServer.get_name() != "headless":
		_bake_map()

func alert_box() -> Rect2:
	return Rect2(Vector2(get_parent_control().size.x-UI.EDGE-ALERT_SIZE.x,TOP+DISPLAY_SIZE+6),ALERT_SIZE)

# Bottom-left limit of the upper-right corner occupied by the dial and
# the active alert, in the HUD coordinate system (before dial scaling).
func rim_limit() -> Vector2:
	if g.arcade_horde.signals.priority.is_empty():
		return Vector2(get_parent_control().size.x-UI.EDGE-DISPLAY_SIZE,TOP+DISPLAY_SIZE)
	var box:=alert_box()
	return Vector2(box.position.x,box.end.y)

# The inner defence needs more space than the distant forest. Use the same
# radial projection for players, mobs and terrain, preserving every bearing.
func to_map(world: Vector2) -> Vector2:
	var d := world.length()
	var r := minf(1.0,d*(1.0+FALL_OFF/domain)/(d+FALL_OFF))
	return MID + world.normalized()*r*RADIUS

func _coverage_at(uv: Vector2, dimensions: Vector2i) -> Vector2i:
	var world := uv*FALL_OFF/(1.0+FALL_OFF/domain-uv.length())
	return MEADOW.coverage_pixel(world,dimensions)

func _bake_map() -> void:
	var mask: Image = MEADOW.FRONTIER.get_image()
	if mask.is_compressed(): mask.decompress()
	var pixels := int(RADIUS)*2
	var image := Image.create_empty(pixels,pixels,false,Image.FORMAT_RGBA8)
	for y in pixels:
		for x in pixels:
			var uv := (Vector2(x,y)+Vector2(.5,.5))/RADIUS-Vector2.ONE
			if uv.length_squared()>1.0: continue
			var coord := _coverage_at(uv,mask.get_size())
			var land := mask.get_pixelv(coord)
			var color := Color("#32472d").lerp(Color("#6d863c"),land.r*.82)
			color = color.lerp(Color("#e4ac59"),.89*(1.0-smoothstep(.15,.31,land.g)))
			color = color.lerp(Color("#447e8f"),smoothstep(.05,.46,land.b))
			image.set_pixel(x,y,color)
	sketch = ImageTexture.create_from_image(image)
	# All enemies use the same outlined disc. Upload one batch and keep
	# the player and boss pins above it, including on crowded objectives.
	var vertices:=PackedVector2Array()
	var colors:=PackedColorArray()
	var indices:=PackedInt32Array()
	const SIDES:=48
	for radius: float in [3.1,2.1]:
		var start:=vertices.size()
		vertices.append(Vector2.ZERO)
		var color:=UI.INK if start==0 else ALERT
		colors.append(color)
		for i in SIDES:
			vertices.append(Vector2.from_angle(i*TAU/SIDES)*radius)
			colors.append(color)
			indices.append_array(PackedInt32Array([start,start+1+i,start+1+(i+1)%SIDES]))
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_INDEX]=indices
	var disc:=ArrayMesh.new()
	disc.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	markers=MultiMesh.new()
	markers.transform_format=MultiMesh.TRANSFORM_2D
	markers.mesh=disc

func _mark(at: Vector2, level: int) -> void:
	var sector := posmod(roundi(at.angle()*SECTORS/TAU),SECTORS)
	if not fronts.has(sector) or fronts[sector].level < level:
		fronts[sector] = {"dir":at.normalized(),"level":level}

func sample(cues: Array) -> void:
	defense.sample()
	contacts.clear()
	chiefs.clear()
	fronts.clear()
	urgent = false
	if g.siege.phase not in ["lose","win"]:
		for cue: Dictionary in cues: _mark(cue.at,2)
		for foe: Dictionary in g.siege.enemies:
			if foe.hp <= 0: continue
			var at: Vector2 = foe.at
			var chief: bool = foe.get("warlord",false) or foe.get("threat",1)==6
			if chief: chiefs.append(to_map(at))
			else: contacts.append(to_map(at))
			var close := at.length_squared()<18.0*18.0
			urgent = urgent or close
			_mark(at,3 if close else 1)
	if markers:
		if markers.instance_count<contacts.size():
			markers.instance_count=maxi(32,contacts.size()*2)
		for i in contacts.size():
			markers.set_instance_transform_2d(i,Transform2D(0.0,contacts[i]))
		markers.visible_instance_count=contacts.size()
	queue_redraw()

# A steel dial inside the oak rim. Compass studs stay on the rim so they
# never displace a contact or change the bearing of an incoming front.
func _dial() -> void:
	draw_circle(MID+Vector2.DOWN*2,93,Color("#1a0c09d8"),true,-1,true)
	draw_circle(MID,92,UI.INK,true,-1,true)
	draw_circle(MID,90,UI.RAISED,true,-1,true)
	draw_circle(MID,87,IRON,true,-1,true)
	draw_circle(MID,90,BRASS,false,2.0,true)
	draw_arc(MID,91,PI,TAU-.35,64,UI.MINT,1.3,true)
	draw_circle(MID,87,UI.LINE,false,1.2,true)
	if sketch:
		draw_texture_rect(sketch,Rect2(MID-Vector2.ONE*RADIUS,Vector2.ONE*RADIUS*2.0),false)
	draw_circle(MID,RADIUS,Color("#e5b46d"),false,1.4,true)
	draw_circle(MID,to_map(Vector2(18,0)).distance_to(MID),Color("#fff0b64a"),false,1.0,true)
	for i in 32:
		var ray := Vector2.from_angle(TAU*i/32)
		if i%8 == 0:
			if i != 24: _stud(ray)
		else:
			draw_line(MID+ray*82,MID+ray*(86 if i%4==0 else 84),UI.MUTED if i%4==0 else UI.LINE,1.35,true)
	# Keep north legible above the marker for a northern attack.
	var cap := MID+Vector2.UP*95
	draw_circle(cap,10,UI.INK,true,-1,true)
	draw_circle(cap,8.5,BRASS,false,1.5,true)
	draw_string(UI.heading(),cap+Vector2(-9,5),"N",HORIZONTAL_ALIGNMENT_CENTER,18,14,UI.MINT)

func _stud(ray: Vector2) -> void:
	var p := MID+ray*88
	var side := ray.orthogonal()*5
	var front := p-ray*6
	var end_point := p+ray*6
	var facet := PackedVector2Array([front,p+side,end_point,p-side])
	draw_polyline(PackedVector2Array([front,p+side,end_point,p-side,front]),UI.INK,3.0,true)
	draw_colored_polygon(facet,BRASS)
	draw_colored_polygon(PackedVector2Array([front,p+side,end_point]),UI.GOLD)
	draw_line(front,p,UI.MINT,1.5,true)

func _draw() -> void:
	if not is_instance_valid(g): return
	_dial()
	var reach: Node3D=g.build.tower_range
	if reach.visible and reach.previous_reach>0:
		_coverage(reach.center,reach.previous_reach,UI.GOLD)
		_coverage(reach.center,reach.reach,UI.MINT)
	if is_instance_valid(g.arcade_horde.scout) and g.arcade_horde.scout.visible:
		g.arcade_horde.SCOUT.fronts_on_map(self,g.arcade_horde.scout.report)
	var pulse := .5+.5*sin(g.now*6.0)
	if urgent:
		draw_arc(MID,91.0,-PI*.5+.11,PI*1.5-.11,128,UI.GOLD.lerp(ALERT,pulse),2.3,true)
	for front: Dictionary in fronts.values():
		var ray: Vector2 = front.dir
		var axis := ray.orthogonal()
		var tint := UI.GOLD if front.level==2 else ALERT
		var tip := MID + ray*(77.5-pulse*3.0)
		var arc := ray.angle()
		draw_arc(MID,84.0,arc-.15,arc+.15,10,UI.INK,5.0,true)
		draw_arc(MID,84.0,arc-.15,arc+.15,10,tint,3.0,true)
		var v := PackedVector2Array([tip+ray*7-axis*5,tip,tip+ray*7+axis*5])
		draw_polyline(v,UI.INK,5.5,true)
		draw_polyline(v,tint,3.0,true)
	var hero := to_map(g.position_xz)
	var forward := Vector2.UP.rotated(-g.yaw)
	draw_colored_polygon(PackedVector2Array([hero,hero+forward.rotated(.47)*16,hero+forward.rotated(-.47)*16]),Color(NEEDLE,.31))
	draw_circle(MID,6.0,UI.INK,true,-1.0,true)
	draw_colored_polygon(PackedVector2Array([MID+Vector2(-4,1),MID+Vector2(-3,-3),MID+Vector2(-1,-1),MID+Vector2(1,-6),MID+Vector2(4,1),MID+Vector2(2,4),MID+Vector2(-2,4)]),HOT)
	if markers and not contacts.is_empty(): draw_multimesh(markers,null)
	defense.draw_marks(self,pulse)
	for p in chiefs:
		draw_circle(p,6.5,UI.INK)
		draw_colored_polygon(PackedVector2Array([p+Vector2.UP*6,p+Vector2.RIGHT*5,p+Vector2.DOWN*6,p+Vector2.LEFT*5]),UI.GOLD)
		draw_circle(p,2.7,ALERT)
	_signals(pulse)
	var pin := PackedVector2Array([hero+forward*6.5,hero-forward*4.0+forward.orthogonal()*4.6,hero-forward*2,hero-forward*4.0-forward.orthogonal()*4.6])
	draw_colored_polygon(pin,NEEDLE)
	pin.append(pin[0])
	draw_polyline(pin,UI.INK,1.4,true)

# Project the circumference point by point. A circle translated away
# from the fire changes shape under this dial's radial projection.
func _coverage(origin: Vector2, radius: float, color: Color) -> void:
	var ring:=PackedVector2Array()
	for i in 49:
		ring.append(to_map(origin+Vector2.from_angle(i*TAU/48.0)*radius))
	draw_polyline(ring,UI.INK,3.2,true)
	draw_polyline(ring,color,1.6,true)

func _signals(phase: float) -> void:
	var signals: RefCounted=g.arcade_horde.signals
	var target: Dictionary=signals.priority
	if not target.is_empty():
		var enemy:=to_map(target.at)
		var site:=to_map(target.site)
		draw_line(enemy,site,UI.INK,4,true)
		draw_line(enemy,site,UI.GOLD,2,true)
		draw_circle(enemy,7+phase*2,UI.INK,false,4,true)
		draw_circle(enemy,7+phase*2,UI.GOLD,false,2,true)
		draw_rect(Rect2(site-Vector2.ONE*3,Vector2.ONE*6),UI.MINT)
	# A brief mark at the real impact site also works when both
	# endpoints of a new weapon's first hit are outside the camera.
	var record: RefCounted=g.arcade_horde.record
	var cue: Dictionary=record.cue
	if not cue.is_empty() and g.now-cue.time<record.LIFE:
		var age: float=(g.now-cue.time)/record.LIFE
		var ring:=to_map(cue.at)
		var radius:=6.+age*9.
		var fade:=1.-smoothstep(.45,1.,age)
		draw_circle(ring,radius,Color(UI.INK,fade),false,4,true)
		draw_circle(ring,radius,Color(UI.MINT,fade),false,2,true)
	var burst: Dictionary=signals.pulse
	if burst.is_empty(): return
	var dir: Vector2=signals.SIDES[burst.side]
	var offset:=MID+dir*45+dir.orthogonal()*26-Vector2(20,10)
	draw_style_box(UI.box(UI.INK,UI.GOLD,5),Rect2(offset,Vector2(40,20)))
	# Two crossed blades keep the kill count distinct from scouts' arrows.
	var pivot:=offset+Vector2(9,10)
	for sign_x in [-1,1]:
		var edge:=Vector2(sign_x*4,5)
		draw_line(pivot+edge,pivot-edge,UI.GOLD,1.75,true)
		draw_line(pivot+edge*.5-edge.orthogonal()*.35,pivot+edge*.5+edge.orthogonal()*.35,UI.GOLD,1.75,true)
	draw_string(UI.body(),offset+Vector2(15,15),str(burst.count),HORIZONTAL_ALIGNMENT_CENTER,23,14,UI.GOLD)
