extends Control
## North-up view centred on the fire. Render the terrain once, then update the
## live contacts at the same cadence as the HUD and actual spawn forecast.
const UI = preload("res://scenes/ember_ui.gd")
const COVER = preload("res://assets/meadow/frontier-coverage.png")
const MID := Vector2(94,94)
const RADIUS := 79.0
const FALL_OFF := 36.0
const SECTORS := 16
const ALERT := Color("#ff6254")
const HOT := Color("#ffac53")
var g: Node3D
var sketch: ImageTexture
var domain := 104.0
var contacts := PackedVector2Array()
var markers: MultiMesh
var chiefs := PackedVector2Array()
var fronts := {}
var urgent := false

func setup(live: Node3D) -> void:
	g = live
	name = "ScoutMinimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_right = -UI.EDGE
	offset_left = offset_right - MID.x*2
	offset_top = 14
	offset_bottom = offset_top + MID.y*2
	domain = float(g.data.meta.limit)
	if DisplayServer.get_name() != "headless":
		_bake_map()

# The inner defence needs more space than the distant forest. Use the same
# radial projection for players, mobs and terrain, preserving every bearing.
func to_map(world: Vector2) -> Vector2:
	var d := world.length()
	var r := minf(1.0,d*(1.0+FALL_OFF/domain)/(d+FALL_OFF))
	return MID + world.normalized()*r*RADIUS

func _bake_map() -> void:
	var mask: Image = COVER.get_image()
	if mask.is_compressed(): mask.decompress()
	var pixels := int(RADIUS)*2
	var image := Image.create_empty(pixels,pixels,false,Image.FORMAT_RGBA8)
	for y in pixels:
		for x in pixels:
			var uv := (Vector2(x,y)+Vector2(.5,.5))/RADIUS-Vector2.ONE
			if uv.length_squared()>1.0: continue
			var world := uv*FALL_OFF/(1.0+FALL_OFF/domain-uv.length())
			var coord := Vector2i((world/(domain*2.0)+Vector2.ONE*.5)*Vector2(mask.get_size()))
			var land := mask.get_pixelv(coord)
			var color := Color("#2a4640").lerp(Color("#526949"),land.r*.75)
			color = color.lerp(Color("#9e8058"),.86*(1.0-smoothstep(.15,.31,land.g)))
			color = color.lerp(Color("#438295"),smoothstep(.05,.46,land.b))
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
	contacts.clear()
	chiefs.clear()
	fronts.clear()
	urgent = false
	if g.siege.phase not in ["lose","win"]:
		for cue: Dictionary in cues: _mark(cue.at,2)
		for foe: Dictionary in g.siege.enemies:
			if foe.hp <= 0: continue
			var at: Vector2 = foe.at
			var chief: bool = foe.get("warlord",false)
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

func _draw() -> void:
	if not is_instance_valid(g): return
	var pulse := .5+.5*sin(g.now*6.0)
	var rim := UI.GOLD.lerp(ALERT,pulse) if urgent else UI.LINE
	draw_circle(MID,93.0,Color("#0c171ff2"),true,-1.0,true)
	draw_circle(MID,92.0,rim,false,1.8,true)
	if sketch: draw_texture_rect(sketch,Rect2(MID-Vector2.ONE*RADIUS,Vector2.ONE*RADIUS*2.0),false)
	draw_circle(MID,RADIUS,Color("#a6c1a577"),false,1.2,true)
	draw_circle(MID,to_map(Vector2(18,0)).distance_to(MID),Color("#fff0b635"),false,1.0,true)
	for i in 32:
		var ray := Vector2.from_angle(TAU*i/32)
		draw_line(MID + ray*82,MID + ray*(88 if i%8==0 else 85),UI.MUTED if i%8==0 else UI.LINE,1.4,true)
	for front: Dictionary in fronts.values():
		var ray: Vector2 = front.dir
		var axis := ray.orthogonal()
		var tint := UI.GOLD if front.level==2 else ALERT
		var tip := MID + ray*(80.0-pulse*3.0)
		var arc := ray.angle()
		draw_arc(MID,90.5,arc-.15,arc+.15,10,tint,3.0,true)
		var v := PackedVector2Array([tip+ray*7-axis*5,tip,tip+ray*7+axis*5])
		draw_polyline(v,UI.INK,5.5,true)
		draw_polyline(v,tint,3.0,true)
	var hero := to_map(g.position_xz)
	var forward := Vector2.UP.rotated(-g.yaw)
	draw_colored_polygon(PackedVector2Array([hero,hero+forward.rotated(.47)*16,hero+forward.rotated(-.47)*16]),Color("#83fff44a"))
	draw_circle(MID,6.0,UI.INK,true,-1.0,true)
	draw_colored_polygon(PackedVector2Array([MID+Vector2(-4,1),MID+Vector2(-3,-3),MID+Vector2(-1,-1),MID+Vector2(1,-6),MID+Vector2(4,1),MID+Vector2(2,4),MID+Vector2(-2,4)]),HOT)
	if markers and not contacts.is_empty(): draw_multimesh(markers,null)
	for p in chiefs:
		draw_circle(p,6.5,UI.INK)
		draw_colored_polygon(PackedVector2Array([p+Vector2.UP*6,p+Vector2.RIGHT*5,p+Vector2.DOWN*6,p+Vector2.LEFT*5]),UI.GOLD)
		draw_circle(p,2.7,ALERT)
	var pin := PackedVector2Array([hero+forward*6.5,hero-forward*4.0+forward.orthogonal()*4.6,hero-forward*2,hero-forward*4.0-forward.orthogonal()*4.6])
	draw_colored_polygon(pin,UI.MINT)
	pin.append(pin[0])
	draw_polyline(pin,UI.INK,1.4,true)
