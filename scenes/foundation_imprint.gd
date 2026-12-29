extends RefCounted
## One distance field shared by the earth and all grass tiles. Nothing is
## projected over the road, the garrison or floors above the ground.
const MAIN = preload("res://scenes/main_mode.gd")
const PLATFORM = preload("res://scenes/forge_platform.gd")
const WALL = preload("res://scenes/barrier_joint.gd")
const SIZE := 512
const SPAN := MAIN.MAP_LIMIT*2.
const PITCH := SPAN/SIZE
const FALLOFF := .95

var field := Image.create(SIZE,SIZE,false,Image.FORMAT_R8)
var map: ImageTexture
var _bounds := {}
var _sequence := 1

func bind(soil: ShaderMaterial, tips: ShaderMaterial, flowers: ShaderMaterial) -> void:
	map=ImageTexture.create_from_image(field)
	for mat in [soil,tips,flowers]:
		if not mat: continue
		mat.set_shader_parameter("footprints",map)
		mat.set_shader_parameter("footprint_span",SPAN)

func refresh(build: Node3D) -> void:
	var count: int=build.records.size()
	# Retain the imprint while the wreck falls. The normal scrap pass then
	# erases the record. The sequence also catches a replacement on that tick.
	if _bounds.size()==count and _sequence==build.sequence: return
	# Clear only retired foundations. A small band around a wall can share
	# texels with a neighbouring tower, so re-stamp intersecting rectangles.
	var dirty: Array[Rect2i]=[]
	for key in _bounds.keys():
		if build.records.has(key): continue
		var rect: Rect2i=_bounds[key]
		if rect.has_area():
			field.fill_rect(rect,Color.BLACK)
			dirty.append(rect)
		_bounds.erase(key)
	for key in build.records:
		if not _bounds.has(key):
			_bounds[key]=_stamp(build.records[key])
			continue
		var rect: Rect2i=_bounds[key]
		for area in dirty:
			if rect.intersects(area):
				_stamp(build.records[key])
				break
	_sequence=build.sequence
	if map: map.update(field)

func _stamp(row: Dictionary) -> Rect2i:
	if row.has("mount"): return Rect2i()
	var half: Vector2
	match row.type:
		"wall": half=Vector2(1.,WALL.WALL_FACE)
		"turret","cannon","catapult": half=Vector2.ONE*(.98*PLATFORM.FIELD_SCALE)
		"watchtower": half=Vector2.ONE
		_: return Rect2i()
	var center:=Vector2(row.x,row.z)
	var extent:=Vector2.ONE*(half.length()+FALLOFF)
	var lo:=Vector2i(((center-extent)/PITCH+Vector2.ONE*(SIZE*.5)).floor()).max(Vector2i.ZERO)
	var hi:=Vector2i(((center+extent)/PITCH+Vector2.ONE*(SIZE*.5)).ceil()).min(Vector2i.ONE*SIZE)
	var axis:=Vector2.from_angle(-float(row.yaw))
	for y in range(lo.y,hi.y):
		var v:=(y+.5-SIZE*.5)*PITCH-center.y
		for x in range(lo.x,hi.x):
			var u:=(x+.5-SIZE*.5)*PITCH-center.x
			var delta:=Vector2(absf(axis.x*u-axis.y*v),absf(axis.y*u+axis.x*v))-half
			var gap:=delta.max(Vector2.ZERO).length()
			if gap>=FALLOFF: continue
			var weight:=1.-gap/FALLOFF
			if weight>field.get_pixel(x,y).r: field.set_pixel(x,y,Color(weight,0,0))
	return Rect2i(lo,hi-lo)
