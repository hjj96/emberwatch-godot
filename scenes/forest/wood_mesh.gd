extends RefCounted
## Indexed volumes with a shared crease along each bough.
## UV is brush space, UV2 is the surface type and height in the crown.
## Vertex alpha controls flexibility. All surfaces are opaque.
enum { BARK, NEEDLES, MOSS, CUT, CONE, NEW_GROWTH, BIRCH, LEAVES, FROND, SPRIG }

var rng := RandomNumberGenerator.new()
var height := 5.15
var soil := -.14697893
var shape := Vector3.ONE
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _paint := PackedVector2Array()
var _traits := PackedVector2Array()
var _indices := PackedInt32Array()
var _coarse := PackedInt32Array()

func point(p: Vector3, n: Vector3, dye: Color, uv: Vector2, part: int, bend := 0.) -> int:
	_points.append(p*shape)
	_normals.append((n/shape).normalized())
	dye.a = clampf(bend,0.,1.)
	_colors.append(dye)
	_paint.append(uv)
	_traits.append(Vector2(part,clampf(p.y/height,0.,1.)))
	return _points.size()-1

func tri(a: int,b: int,c: int, far := true) -> void:
	_indices.append(a)
	_indices.append(b)
	_indices.append(c)
	if far: reduced(a,b,c)

func reduced(a: int,b: int,c: int) -> void:
	_coarse.append(a)
	_coarse.append(b)
	_coarse.append(c)

func finish() -> ArrayMesh:
	var out:=ArrayMesh.new()
	var a:=[]
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX]=_points
	a[Mesh.ARRAY_NORMAL]=_normals
	a[Mesh.ARRAY_COLOR]=_colors
	a[Mesh.ARRAY_TEX_UV]=_paint
	a[Mesh.ARRAY_TEX_UV2]=_traits
	a[Mesh.ARRAY_INDEX]=_indices
	var lod:={}
	if _coarse.size()>0 and _coarse.size()<_indices.size()*.8:
		lod[.018]=_coarse
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lod)
	return out

static func ray(angle:float) -> Vector3:
	return Vector3(cos(angle),0.,sin(angle))

# Flush grain at the cut and an uneven rim of bark around it.
func cut(end:Vector3, up:Vector3, radius:float, spoke:Vector3, sides:int, uneven:=0.) -> void:
	var right:=spoke.cross(up).normalized()
	var hub:=point(end,up,Color("#c8854f"),Vector2(.5,.5),CUT)
	for i in sides:
		var a:=TAU*float(i)/sides
		var d:=spoke*cos(a)+right*sin(a)
		var r:=1.+uneven*sin(5.*a+.1)
		point(end+d*radius*r,up,Color("#ffcc7c"),Vector2(.5,.5)+Vector2(cos(a),sin(a))*.49,CUT)
	for i in sides: tri(hub,hub+1+i,hub+1+(i+1)%sides)

# Tapered broken limbs, sapwood and surface roots. End caps on visible cuts only.
func limb(a: Vector3,b: Vector3,base:float,tip:float,tone:Color,show_cut:=false) -> void:
	var axis:=(b-a).normalized()
	var along:=axis.cross(Vector3.UP).normalized()
	if along.is_zero_approx(): along=Vector3.RIGHT
	var right:=along.cross(axis)
	var first:=_points.size()
	const N:=5
	for i in N+1:
		var t:=TAU*float(i)/N
		var n:=along*cos(t)+right*sin(t)
		var side:=tone*(.84+.16*absf(sin(t))+.21*n.y)
		point(a+n*base,n,side*.73,Vector2(float(i)/N,.1),BARK)
		point(b+n*tip,n,side*1.12,Vector2(float(i)/N,.83),BARK)
		if i==0: continue
		var j:=first+2*i
		tri(j-2,j,j+1,false)
		tri(j-2,j+1,j-1,false)
	if show_cut: cut(b,axis,tip,along,N)

func tuft(at:Vector3,spread:Vector3,color:Color,kind:int,sides:=5,bend:=0.) -> void:
	var top:=point(at+Vector3.UP*spread.y,Vector3.UP,color*1.13,Vector2(.5,0),kind,bend)
	var low:=point(at-Vector3.UP*spread.y,Vector3.DOWN,color*.5,Vector2(.5,1),kind,bend)
	for i in sides:
		var angle:=TAU*float(i)/sides
		var d:=ray(angle)
		var rim:=at+(d+Vector3.UP*(.27*sin(angle*2.)))*spread
		point(rim,d+Vector3.UP*.18,color*(.92+.12*sin(angle)),Vector2(.5+.48*cos(angle),.5),kind,bend)
	for i in sides:
		var j:=low+1+i
		var k:=low+1+(i+1)%sides
		tri(top,j,k,false)
		tri(low,k,j,false)

# Bent sprays break the silhouette. The opaque core remains when these
# small details drop out at distance. Keep both sides for an overhead view.
func spray(hook:Vector3,reach:Vector3,width:Vector3,normal:Vector3,color:Color,
		kind:int,flex:float) -> void:
	var start:=_points.size()
	for i in 3:
		var t:=float(i)*.5
		var bow:=.177*reach.length()*sin(t*PI)
		var p:=hook+reach*t+normal*bow
		var n:=normal+Vector3.UP*(.27-.18*t)
		var dye:=color*(.86+.25*t)
		point(p-width*.5,n,dye,Vector2(.01,t),kind,flex*(.49+.51*t))
		point(p+width*.5,n,dye,Vector2(.99,t),kind,flex*(.49+.51*t))
	for i in 2:
		var k:=start+i*2
		tri(k,k+1,k+3,false)
		tri(k,k+3,k+2,false)
		tri(k,k+3,k+1,false)
		tri(k,k+2,k+3,false)

# Split canopies have their own vertical scale. Fit both endpoints before
# upload, since the playable projectile ceiling comes from this same AABB.
func fit_height(lo:float,hi:float) -> void:
	var bottom:=INF
	var top:=-INF
	for p in _points:
		bottom=minf(bottom,p.y)
		top=maxf(top,p.y)
	var scale:=(hi-lo)/(top-bottom)
	for i in _points.size():
		var p:=_points[i]
		p.y=lo+(p.y-bottom)*scale
		_points[i]=p
		var n:=_normals[i]
		n.y/=scale
		_normals[i]=n.normalized()
