extends SceneTree
## Offline material bake. Run from the repository root with
## godot --headless --path . --script res://tools/bake_trail.gd
## One tile covers eight metres. R is clay pigment and contact shade,
## G is the height of embedded stones, B breaks up the verge and ash.
const SIZE := 1024
const FILE := "res://assets/meadow/packed-earth.png"
var rng := RandomNumberGenerator.new()
var soil := Image.create_empty(SIZE,SIZE,false,Image.FORMAT_RGB8)

func _noise(period: float) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 1.0 / period
	noise.fractal_octaves = 3
	return noise.get_seamless_image(SIZE,SIZE,false,false,.2)

func _initialize() -> void:
	rng.seed = 81204
	var patches := _noise(85)
	var crumbs := _noise(19)
	var grit := _noise(5)
	for y in SIZE:
		for x in SIZE:
			var a := patches.get_pixel(x,y).r - .5
			var b := crumbs.get_pixel(x,y).r - .5
			var c := grit.get_pixel(x,y).r - .5
			# Short, stepped value changes like gouache rather than evenly speckled sand.
			var hue := .5 + snappedf(.52*a+.22*b,.065) + .09*c
			soil.set_pixel(x,y,Color(hue,0,.5+.74*a+.70*b+.28*c))
	for i in 1450:
		_stamp(_point(),rng.randf_range(2,15),false)
	# Chips gather around the larger, partially buried stones.
	for i in 58:
		var at := _point()
		var radius := rng.randf_range(9,24) if i > 10 else rng.randf_range(27,43)
		_stamp(at,radius,true)
		for j in rng.randi_range(2,8):
			var offset := Vector2.from_angle(rng.randf()*TAU)*radius*rng.randf_range(1.3,2.4)
			_stamp(at+offset,rng.randf_range(2,8),true)
	for i in 420:
		_stamp(_point(),rng.randf_range(1.6,6),true)
	quit(soil.save_png(FILE))

func _point() -> Vector2:
	return Vector2(rng.randf()*SIZE,rng.randf()*SIZE)

func _stamp(at: Vector2, radius: float, stone: bool) -> void:
	var turn := rng.randf_range(-.8,.8)
	var aspect := rng.randf_range(.52,.98) if stone else rng.randf_range(.12,.42)
	var delta := rng.randf_range(-.18,.18)
	var height := clampf(.43+radius*.016,.48,1.0)
	var sides := rng.randi_range(5,8)
	var planes := PackedVector3Array()
	for i in sides:
		var n := Vector2.from_angle(TAU*(i+rng.randf_range(-.16,.16))/sides)
		planes.append(Vector3(n.x,n.y,rng.randf_range(.74,1.0)))
	var span := ceili(radius*1.6)
	for y in range(-span,span+1):
		for x in range(-span,span+1):
			var q := Vector2(x,y).rotated(turn)/radius
			q.y /= aspect
			var d := 2.0
			for plane in planes:
				d = minf(d,plane.z-plane.x*q.x-plane.y*q.y)
			if d < -.26: continue
			# Wrap at both edges so the cut faces match across repetitions.
			var p := Vector2i(posmod(roundi(at.x)+x,SIZE),posmod(roundi(at.y)+y,SIZE))
			var value := soil.get_pixelv(p)
			if value.g > 0: continue
			if stone:
				var lip := smoothstep(-.05,.17,d)
				var shade := smoothstep(-.26,0.,d)*(1.0-lip)
				value.r = clampf(value.r + lip*(delta-.065*q.x) - .30*shade,0.,1.)
				value.g = lip*height*(.96+.04*q.y)
			else:
				value.r = clampf(value.r + delta*smoothstep(-.08,.12,d),0.,1.)
			soil.set_pixelv(p,value)
