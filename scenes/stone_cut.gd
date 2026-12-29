extends RefCounted
## Closed, bevelled solids. A fracture divides the outline into two polygons
## with matching teeth, then separates the halves in all three axes. Both
## exposed cut faces, including the rear of a wall, receive light and shadows.
enum Cut { WHOLE, NOTCHED, SPLIT, STUMP, GONE }

static func _vertex(tool: SurfaceTool, v: Vector3, n: Vector3, color: Color) -> void:
	tool.set_normal(n)
	tool.set_color(color)
	tool.add_vertex(v)

static func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	for p: Vector3 in [a,b,c,a,c,d]: _vertex(tool,p,n,ink)

# The broad planes are slightly inset from the rim. The dark break runs
# through the block, with a paler, newly exposed arris on either side.
static func _rock(tool: SurfaceTool, pose: Transform3D, outline: PackedVector2Array, depth: float, ink: Color, cut: int, seam: int) -> void:
	var bevel := .018 if cut>=Cut.SPLIT else .027
	var face := PackedVector2Array()
	var count := outline.size()
	for i in count:
		var p := outline[i]
		var incoming := (p-outline[(i+count-1)%count])
		var outgoing := (outline[(i+1)%count]-p)
		var inset := minf(bevel,.32*minf(incoming.length(),outgoing.length()))
		face.append(p-(incoming.normalized()+outgoing.normalized()).orthogonal().normalized()*inset)
	var tris := Geometry2D.triangulate_polygon(face)
	assert(tris.size()==3*(count-2))
	var axis := pose.basis.z
	# Identical boundary vertices for the end planes, chamfers and flanks.
	var front := PackedVector3Array()
	var rim := PackedVector3Array()
	for i in count:
		front.append(pose*Vector3(face[i].x,face[i].y,depth))
		rim.append(pose*Vector3(outline[i].x,outline[i].y,depth-bevel))
	# A shear through the block exposes a sloping break in plan view.
	var shift := pose.basis.x*(.053*sin(pose.origin.y*23.+pose.origin.x*6.)) if cut>=Cut.SPLIT else Vector3.ZERO
	var back := -axis*depth*2.+shift
	var heel := -axis*(depth-bevel)*2.+shift
	for i in range(0,tris.size(),3):
		for j in [2,1,0]: _vertex(tool,front[tris[i+j]],axis,ink)
		for j in 3: _vertex(tool,front[tris[i+j]]+back,-axis,ink)
	for i in count:
		var j := (i+1)%count
		var up := (outline[j]-outline[i]).orthogonal().normalized().y
		var fresh := seam>=0 and i>=seam and i<seam+3
		var edge := ink.lightened(.26 if fresh else (.19 if up>.1 else .045))
		var flank := ink.darkened(.43 if fresh else .15).lightened(maxf(0.,up)*.19)
		_face(tool,rim[i],rim[j],rim[j]+heel,rim[i]+heel,flank)
		_face(tool,front[i],front[j],rim[j],rim[i],edge)
		_face(tool,rim[i]+heel,rim[j]+heel,front[j]+back,front[i]+back,edge)

static func carve(tool: SurfaceTool, block: Dictionary, cut: int) -> void:
	if cut==Cut.GONE: return
	var h: Vector3 = block.half
	var p: Vector3 = block.center
	var x := h.x
	var y := h.y
	var seed: int = block.seed
	var ink: Color = block.color
	var pose := Transform3D(Basis.IDENTITY,p)
	# Treat the second pair of faces of the tower in their own frame.
	if block.normal.x!=0.:
		pose.basis=Basis(Vector3.UP,PI*.5)
		h=Vector3(h.z,h.y,h.x)
		x=h.x
	var handed := 1. if seed%2==0 else -1.
	if cut>=Cut.NOTCHED:
		pose.basis*=Basis(Vector3.UP,PI if handed<0. else 0.)
		pose.basis*=Basis(Vector3.BACK,(.012+.013*sin(seed*1.34))*cut*handed)
		pose.basis*=Basis(Vector3.UP,.019*cut*cos(seed*1.49))
		pose.origin.y-=.007*cut
		pose.origin+=block.normal*(.007*cut)
	var lip := minf(.034,y*.28)
	var size := lip if cut==Cut.WHOLE else minf(x*(.34 if cut==Cut.SPLIT else .67),y*(.56+.17*(seed%4)))
	var left := PackedVector2Array([Vector2(-x+lip,-y),Vector2(-x,-y+lip),Vector2(-x,y-lip),Vector2(-x+lip,y)])
	var right := PackedVector2Array([Vector2(x-lip,-y),Vector2(x,-y+lip),Vector2(x,y-size),Vector2(x-size*.98,y)])
	if cut<Cut.SPLIT:
		left.reverse()
		right.append_array(left)
		_rock(tool,pose,right,h.z,ink,cut,-1)
		return
	# A sawtooth fault with nonparallel end cuts. Leave one matching
	# half behind when the outer voussoir gives way.
	var tilt := .335*sin(seed*1.47)
	var shift := ((seed%7)-3)*.039
	var bend := .11*sin(seed*1.63)
	var ridge := .065+.12*absf(cos(seed*.79))
	var middle := .18*sin(seed*.74)
	var tooth := PackedVector2Array([Vector2(x*(shift-tilt),-y),Vector2(x*(shift+ridge+bend),y*(middle-.24)),
		Vector2(x*(shift-ridge+bend),y*(middle+.23)),Vector2(x*(shift+tilt),y)])
	var gap := .013+.004*(seed%3)
	left.reverse()
	for v in tooth: left.append(v-Vector2(gap,0))
	_rock(tool,pose,left,h.z,ink.darkened(.065),cut,4)
	if cut==Cut.STUMP: return
	pose.origin+=pose.basis*Vector3(.004,-.018,.037*handed)
	pose.basis*=Basis(Vector3.BACK,-.055)
	tooth.reverse()
	for v in tooth: right.append(v+Vector2(gap,0))
	_rock(tool,pose,right,h.z,ink.darkened(.18),cut,4)
