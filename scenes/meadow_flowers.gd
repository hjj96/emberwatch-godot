extends RefCounted
## Low wildflowers and rounded shrubs share one opaque surface per 32 m cell.
## Sample only the original (first half) of the validated double-density grass.
const SHADER = preload("res://scenes/meadow_flowers.gdshader")
const TILE := 32.0
const UP := Vector3.UP
const LEAF := Color("#658f39")
enum Plant { DAISY, POPPY, LUPINE, SHRUB }
static var _tiles := {}

static func species(index: int) -> int:
	return Plant.SHRUB if index%73 == 0 else index%3

static func sites(points: PackedFloat32Array, game: Node) -> PackedInt32Array:
	var occupied := {}
	for item in game.data.resources:
		occupied[Vector2i((Vector2(item.x,item.z)/1.6).round())] = true
	var selected := PackedInt32Array()
	for index in range(floori(points.size()*.1)):
		if index%23 != 1 and index%73 != 0: continue
		var i := index*5
		var p := Vector2(points[i],points[i+2])
		var key := Vector2i((p/1.6).round())
		if occupied.has(key) or absf(points[i+1]-game.ground(p))>.06: continue
		if species(index)==Plant.SHRUB and p.length()<9.0: continue
		occupied[key] = true
		selected.append(index)
	return selected

static func apply(root: Node3D, points: PackedFloat32Array) -> void:
	if _tiles.is_empty(): _bake(points,root.get_parent())
	var group := Node3D.new()
	group.name = "MeadowFlowers"
	root.add_child(group)
	for key: Vector2i in _tiles:
		var tile := MeshInstance3D.new()
		tile.mesh = _tiles[key]
		tile.name = "Flowers_%d_%d" % [key.x,key.y]
		tile.position = Vector3(key.x*TILE,0,key.y*TILE)
		tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile.extra_cull_margin = .12
		tile.visibility_range_end = 63.0
		group.add_child(tile)

static func _bake(points: PackedFloat32Array, game: Node) -> void:
	var models: Array[ArrayMesh] = []
	for kind in 4:
		var part := SurfaceTool.new()
		part.begin(Mesh.PRIMITIVE_TRIANGLES)
		if kind == Plant.SHRUB: _shrub(part)
		else: _flowers(part,kind)
		part.index()
		models.append(part.commit())
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	var batches := {}
	for index in sites(points,game):
		var i := index*5
		var p := Vector3(points[i],points[i+1],points[i+2])
		var key := Vector2i(floori(p.x/TILE),floori(p.z/TILE))
		if not batches.has(key):
			var cell := SurfaceTool.new()
			cell.begin(Mesh.PRIMITIVE_TRIANGLES)
			batches[key] = cell
		var scale := .69+.38*points[i+4]
		if species(index)==Plant.SHRUB: scale*=.81+.32*fposmod(points[i+3]*2.71,1.0)
		var basis := Basis(UP,points[i+3]*2.1).scaled(Vector3.ONE*scale)
		var origin := p-Vector3(key.x*TILE,0,key.y*TILE)
		batches[key].append_from(models[species(index)],0,Transform3D(basis,origin))
	for key in batches:
		var merged: SurfaceTool = batches[key]
		merged.set_material(mat)
		_tiles[key] = merged.commit()

static func _dir(angle: float) -> Vector3:
	return Vector3(cos(angle),0,sin(angle))

static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, front: Vector3, tint: Color) -> void:
	var normal := (b-a).cross(c-a).normalized()
	st.set_normal(normal if normal.dot(front)>=0.0 else -normal)
	st.set_color(tint)
	for point: Vector3 in [a,b,c]:
		st.set_uv(Vector2(0,point.y))
		st.add_vertex(point)

# Two sloping rings give the bush leaves, flower centres and spires distinct facets.
static func _bud(st: SurfaceTool, p: Vector3, width: float, height: float, tint: Color) -> void:
	for i in 6:
		var a := _dir(i*TAU/6.0)
		var b := _dir((i+1)*TAU/6.0)
		var l := p+a*width
		var r := p+b*width
		_face(st,l,r,p+UP*height,UP,tint)
		_face(st,l,r,p-UP*height*.9,a+b,tint.darkened(.29))

# Build low, overlapping crowns with a broad bevel and individual pairs of leaves.
static func _crown(st: SurfaceTool, p: Vector3, r: float, h: float, tint: Color) -> void:
	for i in 6:
		var a := _dir(i*TAU/6.0)
		var b := _dir((i+1)*TAU/6.0)
		var l := p+a*r
		var m := p+b*r
		var u := p+a*r*.70+UP*h*.63
		var v := p+b*r*.70+UP*h*.63
		var side := a+b
		_face(st,l,m,p-UP*h*1.17,side,tint.darkened(.22))
		_face(st,l,m,v,side,tint)
		_face(st,l,v,u,side,tint)
		_face(st,u,v,p+UP*h,UP,tint.lightened(.045))

static func _shrub(st: SurfaceTool) -> void:
	_crown(st,UP*.18,.55,.42,Color("#315d30"))
	for i in 5:
		var axis := _dir(i*TAU/5.0)
		var base := axis*.36+UP*(.21+.068*(i%3))
		_crown(st,base,.33+.034*(i%2),.29,Color("#4c7e38") if i%2 else Color("#426f39"))
		var stem := base+axis*.13+UP*.218
		var side := axis.cross(UP)
		for direction: float in [-1.0,1.0]:
			var delta := axis*.10+side*.135*direction+UP*(.14+.034*direction)
			var width := delta.cross(UP).normalized()*.068
			var mid := stem+delta*.53
			_face(st,stem,mid+width,stem+delta,UP,Color("#79a048"))
			_face(st,stem,mid-width,stem+delta,UP,Color("#669341"))
	_crown(st,UP*.49+_dir(.8)*.11,.38,.27,Color("#56833e"))

static func _flowers(st: SurfaceTool, kind: int) -> void:
	for i in 3:
		var axis := _dir(2.2*i)
		var side := axis.cross(UP)
		var base := axis*.14
		var tip := axis*(.23+.025*i)+UP*(.50-.075*i)
		for f: Vector3 in [axis,side]:
			_face(st,base-UP*.12-f*.019,base-UP*.12+f*.019,tip+UP*.025,side,LEAF)
			var leaf := base.lerp(tip,.33)
			var end := leaf+f*.18+UP*.13
			var spread := f.cross(UP)*.055
			_face(st,leaf-spread,leaf+spread,end,UP,Color("#86ab42"))
		if kind==Plant.LUPINE:
			for k in 3:
				_bud(st,tip+UP*(k*.084-.036),.098-.019*k,.09,Color("#7665df").lerp(Color("#d4a9ff"),k*.42))
		else:
			var poppy := kind==Plant.POPPY
			var color := Color("#f65b34") if poppy else Color("#fff9d8")
			var petals := 5 if poppy else 7
			for j in petals:
				var ray := _dir(j*TAU/petals+i)
				var edge := ray.cross(UP)*(.071 if poppy else .039)
				var outer := tip+ray*.121+UP*((.074 if poppy else .02)+ray.x*.05)
				var rim := outer+ray*.026+UP*.008
				_face(st,tip,outer-edge,outer+edge,UP,color)
				_face(st,rim,outer+edge,outer-edge,UP,color.lightened(.18))
			_bud(st,tip+UP*.026,.057,.032,Color("#583341") if poppy else Color("#ffb829"))
