extends RefCounted
## One deterministic surface for the permanent parts of the hearth.
## The vertex alpha stores how strongly the inlays and coals respond to heat.
## Build once with a local seed, leaving the run’s random state untouched.
const SLATE := Color("#5f5e61")
const CARVING := Color("#70441a",1.0) # Only the eight rune strokes use alpha 1.
const CHAR := Color("#24191c", .0)
const RUNES := [
	[Vector2(0,1), Vector2(-1,0), Vector2(0,-1), Vector2(1,0), Vector2(0,1)],
	[Vector2(-1,-1), Vector2(0,0), Vector2(1,-1), Vector2.INF, Vector2(0,0), Vector2(0,1)],
	[Vector2(0,1), Vector2(0,-1), Vector2(.92,-.27), Vector2(0,.27)],
	[Vector2(-1,-.38), Vector2(0,-1), Vector2(1,-.38), Vector2.INF, Vector2(0,-1), Vector2(0,1)],
]
var rng := RandomNumberGenerator.new()
var vertices := PackedVector3Array()
var colors := PackedColorArray()
var indices := PackedInt32Array()

func build() -> ArrayMesh:
	rng.seed = 75139
	for i in 16:
		_flagstone(i)
	for i in 31:
		var angle := rng.randf_range(0, TAU)
		var offset := Vector3(sin(angle), 0, cos(angle))
		_chip(offset * rng.randf_range(1.83, 2.39), rng.randf_range(.028, .092), false)
	for i in 28:
		var angle := i * 2.4
		var offset := Vector3(sin(angle), 0, cos(angle))
		_chip(offset * sqrt((i+.5)/28.0) * .75 + Vector3.UP*.285, rng.randf_range(.09,.18), true)
	for i in 2:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, .54 + PI*.5*i)
		for side: int in [-1, 1]:
			var center := Vector3.UP * (.46+i*.229) + axis.cross(Vector3.UP)*(.288*side)
			var pitch := axis.rotated(axis.cross(Vector3.UP), .037*side)
			_log(center, pitch, rng.randf_range(.94,1.08), .135-i*.011)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _face(points: Array, tint: Color, heat: float = 0.0) -> void:
	var start := vertices.size()
	tint.a = heat
	for p in points:
		vertices.append(p)
		colors.append(tint)
	for i in range(2, points.size()):
		indices.append(start)
		indices.append(start+i-1)
		indices.append(start+i)

func _flagstone(i: int) -> void:
	var angle := TAU*i/16.0
	var out := Vector3(sin(angle), 0, cos(angle))
	var right := out.cross(Vector3.DOWN)
	var half_width := rng.randf_range(.318,.352)
	var radius := rng.randf_range(1.73,1.89)
	var height := rng.randf_range(.088,.122)
	var tone := SLATE * rng.randf_range(.82,1.08)
	var edge := [
		out*1.08-right*.198, out*1.08+right*.198, out*(radius-.09)+right*half_width,
		out*radius+right*(half_width-.085), out*(radius-.025)-right*(half_width-.065),
		out*(radius-.13)-right*half_width
	]
	var top := []
	var origin := out*((1.08+radius)*.5)
	for j in edge.size():
		var a: Vector3 = edge[j]
		var b: Vector3 = edge[(j+1)%edge.size()]
		var a1 := a + Vector3.UP*(height-.047)
		var b1 := b + Vector3.UP*(height-.047)
		var a2 := a.lerp(origin,.15) + Vector3.UP*height
		var b2 := b.lerp(origin,.15) + Vector3.UP*height
		_face([a,b,b1,a1], tone*.47)
		_face([a1,b1,b2,a2], tone*.72)
		top.append(a2)
	_face(top, tone)
	if i%2 == 0:
		# Recessed gold marks echo the stitched diamond on the hero's mantle.
		var glyph: Array = RUNES[(i>>1)%RUNES.size()]
		var center := out*1.475 + Vector3.UP*height
		for j in range(1, glyph.size()):
			var p: Vector2 = glyph[j-1]
			var q: Vector2 = glyph[j]
			if p == Vector2.INF or q == Vector2.INF:
				continue
			var a := center + right*p.x*.116 + out*p.y*.167
			var b := center + right*q.x*.116 + out*q.y*.167
			var n := (b-a).normalized().cross(Vector3.UP)
			_stroke(a,b,n*.041,.003, CHAR)
			_stroke(a,b,n*.021,.006, CARVING)
	elif i%3 != 0:
		# Chips cut into the exposed rims of the older slabs.
		var edge_mid: Vector3 = top[3].lerp(top[4], .3 + .05*(i%7)) + Vector3.UP*.003
		var knee := edge_mid - out*.086 - right*.062
		_face([edge_mid-right*.027,edge_mid+right*.025,knee+right*.02,knee-right*.021], tone*.47)
		_face([knee-right*.021,knee+right*.02,knee+right*.09-out*.136], tone*.47)

func _stroke(a: Vector3, b: Vector3, n: Vector3, lift: float, tint: Color) -> void:
	var extend := (a-b).normalized()*n.length()*.75
	a += Vector3.UP*lift + extend
	b += Vector3.UP*lift - extend
	_face([a-n,b-n,b+n,a+n], tint, tint.a)

func _chip(center: Vector3, size: float, hot: bool) -> void:
	var tone := CHAR if hot else SLATE*rng.randf_range(.81,1.37)
	var height := size*(1.15 if hot else .47)
	var heat := rng.randf_range(.56,.88) if hot else .0
	var top := []
	var base := []
	for i in 5:
		var a := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/5.0)*size
		var b := a.rotated(Vector3.UP,TAU/5.0)
		var c := center + a*.6 + Vector3.UP*height
		var d := center + b*.6 + Vector3.UP*height
		_face([center+a,center+b,d,c],tone*.61,heat)
		top.append(c)
		base.append(center + Vector3.UP*.009 + a*1.12)
	_face(top,tone,heat*rng.randf_range(.15,1.0))
	if not hot:
		_face(base,Color("#684835"))

func _log(center: Vector3, axis: Vector3, length: float, radius: float) -> void:
	# Two courses of split oak. Dark bark, charred waist, beveled cuts and heartwood.
	var phase := rng.randf_range(0, TAU)
	for s: int in [-1,1]:
		var end := center + axis*(length*s)
		var cut := []
		for i in 8:
			var a := Vector3.UP.rotated(axis,phase+i*TAU/8.0)*radius
			var b := a.rotated(axis,TAU/8.0)
			var bark := Color("#63361f")*rng.randf_range(.56,1.18)
			var split := center + axis*(s*rng.randf_range(.46,.69))
			var lip := end - axis*(.035*s)
			_face([center+a,center+b,split+b,split+a],CHAR,.33)
			var crack := a.lerp(b, .46)*1.03
			_face([center+crack,split+crack+(a-b)*.12,split+crack-(a-b)*.12], CHAR,.85)
			var bark_crack := lip + a.lerp(b, .52)*1.03
			_face([bark_crack,split+crack+(a-b)*.16,split+crack-(a-b)*.16], CHAR)
			_face([split+a,split+b,lip+b,lip+a],bark)
			_face([lip+a,lip+b,end+b*.86,end+a*.86],bark*1.23)
			_face([end+a*.86,end+b*.86,end+b*.59,end+a*.59],Color("#e4a25a"))
			_face([end+a*.59,end+b*.59,end+b*.42,end+a*.42],Color("#96512a"))
			cut.append(end+a*.42)
		_face(cut, Color("#cf8643"))
		var wedge := end+axis*(s*.003)
		var up := Vector3.UP.rotated(axis, phase) * radius
		var right := up.cross(axis)
		_face([wedge+up*.84, wedge+up*.81+right*.16, wedge+right*.18+up*.19], CHAR)
