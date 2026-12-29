extends "res://scenes/forest/wood_mesh.gd"
## Beyond the palisade, the map stacks two or three different transforms
## per tree. A tier has its own flared boughs, plus a tapered top to sit
## inside the next tier. Use just the outer folds on the horizon.
const TIPS:=[
	Vector3(.18,.37,-.61),Vector3(.66,.09,-.53),Vector3(.59,.22,-.27),
	Vector3(1.,-.12,0.),Vector3(.61,.24,.21),Vector3(.77,.03,.43),Vector3(.17,.28,.59)
]

func branch_tier(bounds:Vector2) -> ArrayMesh:
	height=1.
	rng.seed=16053
	_tier(-.407,.012,1.,.2,6,Color("#367663"))
	_tier(-.173,.245,.894,1.77,5,Color("#408568"))
	_tier(.067,bounds.y,.674,2.38,5,Color("#5b9768"))
	fit_height(bounds.x,bounds.y)
	return finish()

func _tier(base:float,top:float,radius:float,offset:float,n:int,pigment:Color) -> void:
	var rise:=top-base
	for i in n:
		var a:=TAU*float(i)/n+offset
		var d:=ray(a)
		var side:=ray(a+PI*.5)
		var r:=radius*rng.randf_range(.874,1.107)
		var color:=pigment*rng.randf_range(.91,1.12)
		var y:=base+rng.randf_range(-.034,.035)
		var shade:=Vector3.UP*.49+d*.51
		var crest:=Vector3(.067,top,-.069)
		var high:=point(crest,shade,color*.84,Vector2(.007,.5),NEEDLES)
		var low:=point(Vector3.UP*y,-Vector3.UP,color*.47,Vector2(.34,.48),NEEDLES,.075)
		for j in TIPS.size():
			var p:Vector3=TIPS[j]
			var edge:=d*r*p.x+side*(r*p.z)+Vector3.UP*(y+p.y*rise)
			var uv:=Vector2(p.x,.5+p.z*.8)
			var tip:=color*(.65+.54*p.x)
			if j==3:tip=tip.lerp(Color("#aad371"),.19)
			point(edge,shade+side*p.z*.85,tip,uv,NEEDLES,p.x)
			point(edge,-Vector3.UP+d*.38,tip*.53,uv,NEEDLES,p.x)
			if j==0:continue
			var k:=low+1+j*2
			tri(high,k-2,k,false)
			tri(low,k+1,k-1,false)
		# Two faces read as one branch once its notches are subpixel.
		reduced(high,low+1,low+7)
		reduced(high,low+7,low+13)
		reduced(low+2,low+14,low+8)

func log_mesh(top:float,stump:bool,silver:=false) -> ArrayMesh:
	height=1.
	var rows: Array=[[-.50,1.37],[-.385,.93],[.27,.68],[top,.24]]
	if stump:rows=[[-.5,1.21],[.23,.86],[top,.85]]
	var n:=11 if stump else 6
	var col:=Color("#ae6e43") if stump else Color("#aa714f")
	if silver:col=Color("#efdbbb")
	for j in rows.size():
		var y:float=rows[j][0]
		for i in n+1:
			var u:=float(i)/n
			var d:=ray(TAU*u)
			var r:float=rows[j][1]*(1.+.045*sin(TAU*5.*u))
			var dye:=col*(.66+.23*j+.14*cos(u*18.))
			point(Vector3.UP*y+d*r,d+Vector3.UP*.11,dye,Vector2(u,y+.5),BIRCH if silver else BARK)
			if i==0 or j==0:continue
			var k:=j*(n+1)+i
			tri(k-n-2,k-n-1,k)
			tri(k-n-2,k,k-1)
	if stump:cut(Vector3.UP*top,Vector3.UP,.85,Vector3.RIGHT,n,.045)
	return finish()
