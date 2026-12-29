extends RefCounted
## A single opaque surface in the local space of an existing body joint.
## UV.x selects the finish and UV.y is the free end of a braid, plume or hem.
## Detail 0 is the silhouette, 1 the trim, 2 small metalwork seen up close.
enum Finish { HIDE, PLATE, FUR, IVORY, WOOL, CRYSTAL, STONE }
const HIDE := Finish.HIDE
const PLATE := Finish.PLATE
const FUR := Finish.FUR
const IVORY := Finish.IVORY
const WOOL := Finish.WOOL
const CRYSTAL := Finish.CRYSTAL
const STONE := Finish.STONE
const IRON := Color("364454")
const BLACK := Color("241e27")
const BRASS := Color("d9954e")
const GOLD := Color("ffce79")
const SILVER := Color("9cb5bf")
const BONE := Color("ffe4ac")
const LEATHER := Color("663827")
const OXIDE := Color("942e26")
const AXIS := Vector3.UP
const FACE := Vector3.BACK
const SIDE := Vector3.RIGHT
const Print = preload("res://scenes/bestiary/style/print.gd").Plate
enum ClothPanel { PLAIN, JERKIN, STRAP, COLLAR, CLOAK, HELM, GUARD, TUSK, EARRING }
var panel := ClothPanel.PLAIN

var detail:=0
var _vertices:=PackedVector3Array()
var _normals:=PackedVector3Array()
var _paint:=PackedColorArray()
var _uv:=PackedVector2Array()
var _panel:=PackedVector2Array()
var _full:=PackedInt32Array()
var _mid:=PackedInt32Array()
var _far:=PackedInt32Array()

func bake() -> ArrayMesh:
	var data:=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=_vertices
	data[Mesh.ARRAY_NORMAL]=_normals
	data[Mesh.ARRAY_COLOR]=_paint
	data[Mesh.ARRAY_TEX_UV]=_uv
	data[Mesh.ARRAY_TEX_UV2]=_panel
	data[Mesh.ARRAY_INDEX]=_full
	var lods:={}
	if _mid.size()<_full.size(): lods[.017]=_mid
	if _far.size()<_mid.size(): lods[.046]=_far
	var out:=ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],lods)
	return out

func _vertex(pos:Vector3,n:Vector3,dye:Color,kind:int,swing:float) -> void:
	_vertices.append(pos)
	_normals.append(n)
	_paint.append(dye)
	_uv.append(Vector2(kind,swing))
	_panel.append(Vector2(panel,Print.SCOUT+int(role)))

func _triangle(a:int,b:int,c:int) -> void:
	_full.append(a)
	_full.append(b)
	_full.append(c)
	if detail<2:
		_mid.append(a)
		_mid.append(b)
		_mid.append(c)
	if detail==0:
		_far.append(a)
		_far.append(b)
		_far.append(c)

func face(a:Vector3,b:Vector3,c:Vector3,d:Vector3,dye:Color,kind:=HIDE,flex:=Vector2.ZERO) -> void:
	var n:=(d-b).cross(c-a).normalized()
	if n.is_zero_approx(): return
	var first:=_vertices.size()
	_vertex(a,n,dye,kind,flex.x)
	_vertex(b,n,dye,kind,flex.y)
	_vertex(c,n,dye,kind,flex.y)
	_vertex(d,n,dye,kind,flex.x)
	if not b.is_equal_approx(c): _triangle(first,first+1,first+2)
	if not d.is_equal_approx(a): _triangle(first,first+2,first+3)

# Profiles are (half width, height, half depth, forward offset). Split rings
# make it possible to leave the face or the weapon side of a garment open.
func loft(profile:Array,dye:Color,kind:int,sides:=12,origin:=Vector3.ZERO,start:=-PI,arc:=TAU,flex:=0.) -> void:
	var last:=profile.size()-1
	var before:=PackedVector3Array()
	for j in profile.size():
		var p:Vector4=profile[j]
		var row:=PackedVector3Array()
		for i in sides+1:
			var a:=start+arc*i/sides
			row.append(origin+Vector3(sin(a)*p.x,p.y,cos(a)*p.z+p.w))
		if j>0:
			var weight:=Vector2(j-1,j)*flex/last
			for i in sides:
				face(before[i],row[i],row[i+1],before[i+1],dye,kind,weight)
		before=row

# Parallel transport keeps a swept tusk, braid or seam from twisting over
# itself at changes of direction. squash flattens feathers and fur locks.
func tube(path:Array,radii:Array,dye:Color,kind:int,sides:=6,flex:=0.,squash:=1.,across:=FACE) -> void:
	var last:=path.size()-1
	var before:=PackedVector3Array()
	for j in path.size():
		var axis:Vector3=(path[mini(last,j+1)]-path[maxi(0,j-1)]).normalized()
		var right:=axis.cross(across)
		if right.length_squared()<.0001: right=axis.cross(SIDE if absf(axis.x)<.8 else AXIS)
		right=right.normalized()
		across=right.cross(axis).normalized()
		var row:=PackedVector3Array()
		for i in sides:
			var a:=TAU*(i+.5)/sides
			row.append(path[j]+(right*sin(a)+across*(cos(a)*squash))*radii[j])
		if j>0:
			var weight:=Vector2(j-1,j)*flex/last
			for i in sides:
				var k:=(i+1)%sides
				face(before[i],row[i],row[k],before[k],dye,kind,weight)
		before=row

func stud(p:Vector3,r:float,dye:=BRASS,kind:=PLATE,axis:=FACE,sides:=6)->void:
	tube([p-axis*r*.45,p,p+axis*r*.65],[.04*r,r,.27*r],dye,kind,sides)

func hoop(p:Vector3,r:float,width:float,dye:Color,start:=0.,arc:=TAU,n:=12,normal:=FACE)->void:
	var path:=[]
	var radii:=[]
	var x:=AXIS.cross(normal).normalized()
	for i in n+1:
		var theta:=start+arc*i/n
		path.append(p+(x*sin(theta)+AXIS*cos(theta))*r)
		radii.append(width)
	tube(path,radii,dye,PLATE,5,0.,1.,normal)

func plate(points:Array,center:Vector3,dye:Color,kind:=PLATE) -> void:
	for i in points.size():
		face(points[i],center,center,points[(i+1)%points.size()],dye,kind)

enum Role { SCOUT, ARCHER, CUTTER, BANNER, BERSERKER, WOLF, QUARRY, EMBER, SEER, WINTER, CAPTAIN }
var role:Role
var cloth:Color
var trim:Color
var metal:Color

func style(profile:Array) -> void:
	role=profile[0]
	cloth=profile[1]
	trim=profile[2]
	metal=profile[3]
