extends RefCounted
## Close the wedge between a square post and the stepped, rotated plinth.
## Compute the profiles once from the same geometry used in the field.
const PLATFORM = preload("res://scenes/forge_platform.gd")
static var _outlines: Array[PackedVector2Array] = []

static func _profiles() -> void:
	var courses := [PackedVector2Array(),PackedVector2Array(),PackedVector2Array()]
	var vertices: PackedVector3Array = PLATFORM.platform_mesh().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in vertices:
		# Measure the first recessed course, below the ornamental brass seal.
		if p.y>=.65 and p.y<PLATFORM.STONE_HEIGHT: continue
		var level := 0 if p.y<.34 else 1 if p.y<.65 else 2
		courses[level].append(Vector2(p.x,p.z))
	for points: PackedVector2Array in courses:
		_outlines.append(Geometry2D.convex_hull(points))
	_outlines.insert(2,PLATFORM.sill_outline)

static func add(tool: SurfaceTool,end: int,profile: Vector2,offset: float,lip: float,width: float,cap: float) -> bool:
	var filled := false
	if _outlines.is_empty(): _profiles()
	var sign_x := float(end*2-1)
	var strip := PackedVector2Array([Vector2(lip,-width),Vector2(offset,-width),
		Vector2(offset,width),Vector2(lip,width)])
	var bottom := -.04
	var heights := [.334,PLATFORM.STONE_HEIGHT,PLATFORM.MESH_HEIGHT-.156,PLATFORM.MESH_HEIGHT]
	for level in heights.size():
		var top := minf(cap,heights[level]*PLATFORM.FIELD_SCALE+profile.y)
		if top<=bottom: continue
		var hull := PackedVector2Array()
		for point in _outlines[level]:
			hull.append(Vector2(offset,0)+point.rotated(profile.x)*PLATFORM.FIELD_SCALE)
		# Clip in the section's local plane and turn the finished part
		# through 180 degrees for its left end. No shared vertex is moved.
		for polygon in Geometry2D.clip_polygons(strip,hull):
			if polygon.size()<3: continue
			var paint := Color(PLATFORM.SLATE[level]).darkened(.29) if level<2 else PLATFORM.IRON.darkened(.35)
			filled = true
			_prism(tool,polygon,sign_x,bottom,top,paint)
		bottom=top
	return filled

static func _prism(tool: SurfaceTool,outline: PackedVector2Array,direction: float,bottom: float,top: float,paint: Color) -> void:
	if Geometry2D.is_polygon_clockwise(outline): outline.reverse()
	var roof := PackedVector3Array()
	for p in outline: roof.append(Vector3(p.x*direction,top,p.y*direction))
	var down := Vector3.DOWN*(top-bottom)
	tool.set_color(paint.lightened(.10))
	for i in Geometry2D.triangulate_polygon(outline): tool.add_vertex(roof[i])
	tool.set_color(paint)
	for i in roof.size():
		var a := roof[i]
		var b := roof[(i+1)%roof.size()]
		for v: Vector3 in [a+down,b+down,b,a+down,b,a]: tool.add_vertex(v)
