extends RefCounted
## Low-poly architectural miniatures. Bake separate solid sections into a single
## vertex-colour mesh per stage: a completed piece has just three drawables.
const WOOD := Color("#a56d46")
const OAK := Color("#cd9964")
const TAR := Color("#523b36")
const IRON := Color("#4c6270")
const EDGE := Color("#8da2a0")
const BRASS := Color("#e8bf70")
const CLOTH := Color("#a8464b")
const ICE := Color("#7bced3")
var brush: SurfaceTool
var paint: StandardMaterial3D

func _begin() -> void:
	brush=SurfaceTool.new()
	brush.begin(Mesh.PRIMITIVE_TRIANGLES)
	brush.set_material(paint)

func _face(a: Vector3,b: Vector3,c: Vector3,color:Color) -> void:
	var normal:Vector3=(c-a).cross(b-a).normalized()
	for pt:Vector3 in [a,b,c]:
		brush.set_normal(normal)
		brush.set_color(color)
		brush.add_vertex(pt)

func tube(a:Vector3,b:Vector3,r0:float,r1:float,sides:int,col:Color,angle:=0.0) -> void:
	var dir:Vector3=(b-a).normalized()
	var u:Vector3=dir.cross(Vector3.FORWARD if absf(dir.z)<.87 else Vector3.UP).normalized()
	var v:Vector3=dir.cross(u)
	for i in sides:
		var theta:=angle+TAU*i/sides
		var next:=angle+TAU*(i+1)/sides
		var l:=u*cos(theta)+v*sin(theta)
		var r:=u*cos(next)+v*sin(next)
		var al:=a+l*r0
		var ar:=a+r*r0
		var bl:=b+l*r1
		var br:=b+r*r1
		var tint:=col.lerp(Color.WHITE,.045) if i%3==1 else col
		_face(al,bl,br,tint)
		_face(al,br,ar,tint)
		if r0>0: _face(a,al,ar,col.darkened(.1))
		if r1>0: _face(b,br,bl,col)

# Extrude an angular silhouette drawn in the longitudinal (z,y) plane.
# Godot triangulates the concave antlers and jaw; the side faces keep
# a distinct broad wood carving even at the normal tactical camera size.
func carving(profile:PackedVector2Array,half_width:float,wood:Color,side:Color,center:=0.0) -> void:
	var tris:=Geometry2D.triangulate_polygon(profile)
	for i in range(0,tris.size(),3):
		var a:=profile[tris[i]]
		var b:=profile[tris[i+1]]
		var c:=profile[tris[i+2]]
		_face(Vector3(center+half_width,a.y,a.x),Vector3(center+half_width,b.y,b.x),Vector3(center+half_width,c.y,c.x),wood)
		_face(Vector3(center-half_width,c.y,c.x),Vector3(center-half_width,b.y,b.x),Vector3(center-half_width,a.y,a.x),wood)
	for i in profile.size():
		var a:=profile[i]
		var b:=profile[(i+1)%profile.size()]
		var pa:=Vector3(center+half_width,a.y,a.x)
		var pb:=Vector3(center+half_width,b.y,b.x)
		var qa:=Vector3(center-half_width,a.y,a.x)
		var qb:=Vector3(center-half_width,b.y,b.x)
		_face(pa,qa,qb,side)
		_face(pa,qb,pb,side)

func _piece(root:Node3D,label:String) -> void:
	var part:=MeshInstance3D.new()
	part.name=label
	part.mesh=brush.commit()
	root.add_child(part)

func make() -> Node3D:
	var root:=Node3D.new()
	root.name="ValhallaSalute"
	paint=StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo=true
	paint.vertex_color_is_srgb=true
	paint.roughness=.91
	_begin()
	for side in [-1,1]:
		var x:=float(side)*.49
		tube(Vector3(x,.16,.67),Vector3(x,.16,-.68),.16,.16,6,TAR)
		tube(Vector3(x,.16,-.68),Vector3(x,.37,-.91),.16,.12,6,OAK)
		tube(Vector3(x,.37,-.91),Vector3(x,.53,-.90),.12,.06,6,BRASS)
	for z in [-.42,.02,.46]:
		tube(Vector3(-.69,.32,z),Vector3(.69,.32,z),.18,.18,4,WOOD,PI/4)
	# A clinker-built hull hung with little shields, not a modern cart.
	carving(PackedVector2Array([Vector2(-1.04,.41),Vector2(-.76,.11),Vector2(.63,.12),Vector2(.92,.44),Vector2(.66,.62),Vector2(-.75,.61)]),.63,WOOD,OAK)
	for side in [-1,1]:
		var sax:=float(side)
		for j in 3:
			var z:=.43-.39*j
			var axis:=Vector3(sax,0,0)
			var pos:=Vector3(sax*.63,.42,z)
			tube(pos,pos+axis*.045,.205,.215,10,TAR)
			tube(pos+axis*.047,pos+axis*.067,.178,.178,10,CLOTH if j!=1 else IRON)
			tube(pos+axis*.070,pos+axis*.125,.079,.049,8,BRASS)
	# A carved drakkar prow with a hooked brow, forked jaw, horn and a bright eye.
	var neck:=PackedVector2Array([Vector2(-.41,.42),Vector2(-.83,.24),Vector2(-1.08,.38),Vector2(-1.17,.73),Vector2(-1.06,1.02),Vector2(-1.16,1.10),Vector2(-1.43,1.09),Vector2(-1.47,1.18),Vector2(-1.25,1.21),Vector2(-1.47,1.25),Vector2(-1.54,1.39),Vector2(-1.43,1.47),Vector2(-1.21,1.43),Vector2(-1.04,1.53),Vector2(-.81,1.49),Vector2(-.72,1.60),Vector2(-.77,1.32),Vector2(-.92,1.19),Vector2(-.81,.92),Vector2(-.90,.72),Vector2(-.80,.55)])
	carving(neck,.135,OAK,WOOD)
	for side in [-1,1]:
		var sx:=float(side)*.137
		var axis:=Vector3(signf(sx),0,0)
		tube(Vector3(sx,1.39,-1.15),Vector3(sx,1.39,-1.15)+axis*.025,.077,.077,6,TAR)
		tube(Vector3(sx,1.39,-1.15)+axis*.027,Vector3(sx,1.39,-1.15)+axis*.033,.038,.038,5,ICE)
		tube(Vector3(sx*.64,1.46,-.96),Vector3(sx*1.72,1.67,-.82),.077,.052,6,BRASS)
		tube(Vector3(sx*1.72,1.67,-.82),Vector3(sx*1.80,1.72,-.70),.052,0,6,BRASS)
		tube(Vector3(sx,.79,-.98),Vector3(sx,.94,-1.02),.043,.05,4,BRASS)
	_piece(root,"Runners")
	_begin()
	for i in 3:
		var x:float=(i-1)*.54
		var a:=Vector3(x*.65,.39,.28)
		var b:=Vector3(x,1.42+(.40 if i==1 else 0.0),-.27)
		for ring in [[0.0,.13,.17,IRON],[.13,.53,.208,CLOTH],[.53,.64,.244,BRASS],[.64,.84,.209,IRON],[.84,1.0,.260,BRASS]]:
			tube(a.lerp(b,ring[0]),a.lerp(b,ring[1]),ring[2],ring[2],8,ring[3])
		tube(b,b+(b-a).normalized()*.022,.182,.182,8,TAR)
		for k in [-1,1]:
			var plate:=a.lerp(b,.40)+Vector3(float(k)*.186,0,0)
			var out:=Vector3(float(k)*.033,0,0)
			tube(plate,plate+out,.103,.08,4,BRASS,PI/4)
	for side in [-1,1]:
		var x:=float(side)*.69
		tube(Vector3(x,.39,.46),Vector3(x,.90,-.16),.055,.084,6,OAK)
		tube(Vector3(x,.89,-.17),Vector3(x,.48,-.01),.11,.048,4,CLOTH,PI/4)
	_piece(root,"Horns")
	_begin()
	for i in 3:
		var x:float=(i-1)*.54
		var a:=Vector3(x,1.46+(.40 if i==1 else 0.0),-.28)
		var dir:=Vector3(x*.21,1,-.60).normalized()
		var tint:Color=[ICE,BRASS,Color("#eb8569")][i]
		tube(a,a+dir*.16,.10,.15,5,tint)
		tube(a+dir*.16,a+dir*.40,.15,0,5,tint)
	_piece(root,"Loaded")
	return root
