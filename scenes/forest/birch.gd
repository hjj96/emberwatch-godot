extends "res://scenes/forest/wood_mesh.gd"
## Silver birches at a few sunny breaks in the tree line. Separate clumps
## leave windows onto the pale, forked trunk, including from above.
var radius:=1.4
var shade:Color
var light:Color

func build(bounds:Vector2,key:int) -> ArrayMesh:
	rng.seed=1943+key*3721
	height=bounds.y
	soil=bounds.x
	radius=clampf(height*.316,1.08,1.51)
	var amber:=key%3==0
	shade=Color("#b66a24") if amber else Color("#536526")
	light=Color("#cf8e35") if amber else Color("#9bb854")
	var d:=ray(.66+key*2.39)
	var bend:=d*radius
	var fork:=Vector3.UP*(height*.371)+bend*.037
	var middle:=Vector3.UP*(height*.586)+bend*.19
	var upper:=Vector3.UP*(height*.776)+bend*.09
	var leader:=Vector3.UP*(height*.90)+bend*.164
	_stem([Vector3.UP*soil,Vector3.UP*.272,Vector3.UP*.87,fork,middle,upper,leader],
			[.373,.233,.195,.162,.13,.073,.028],9,true)
	_roots()
	var bearing:=rng.randf()*TAU
	for i in 8:
		var ratio:=.445+.051*i
		var r:=radius*(.785+.14*sin(i*2.82)-.042*i)
		var to:=ray(bearing)
		var side:=ray(bearing+1.57)
		var base:Vector3=fork if i<3 else middle if i<7 else upper
		var shoulder:=Vector3.UP*height*ratio+to*r*.64
		var summit:=Vector3.UP*height*(ratio+.048)+to*r
		_stem([base,shoulder,summit],[.095-.006*i,.057,.024],5,false)
		var size:=radius*(.59-.009*i)
		_cluster(summit,Vector3(size,size*.65,size*.97),ratio)
		if i<4:
			var lobe:=summit+(to*.44-side*.21-Vector3.UP*.2)*size
			_cluster(lobe,Vector3(.58,.65,.49)*size,ratio-.14)
		bearing+=2.37+rng.randf_range(-.37,.37)
	_cluster(upper+ray(bearing)*radius*.28,Vector3(.74,.67,.68)*radius,.83)
	_cluster(leader,Vector3(radius*.47,height*.10,radius*.51),.94,true)
	return finish()

func _roots() -> void:
	for i in 5:
		var arm:=ray(i*TAU/5.+.43)
		limb(arm*.15+Vector3.UP*.265,arm*.496-Vector3.UP*.042,.131,.044,Color("#746355"))
		if i%2==1:
			tuft(arm*.43+Vector3.UP*.107,Vector3(.242,.147,.206),Color("#75903a"),MOSS,7)
	var side:=ray(.71)
	limb(Vector3.UP*1.14,Vector3.UP*1.326+side*.324,.077,.035,Color("#978877"),true)

func _stem(nodes:Array,radii:Array,sides:int,main:bool) -> void:
	var along:=Vector3.RIGHT
	var pale:=Color("#e6d6ae") if main else Color("#af9b80")
	for j in nodes.size():
		var p:Vector3=nodes[j]
		var normal:Vector3=nodes[mini(nodes.size()-1,j+1)]-nodes[maxi(0,j-1)]
		var axis:=normal.normalized()
		var right:=along.cross(axis).normalized()
		along=axis.cross(right)
		var u:=float(j)/(nodes.size()-1)
		for i in sides+1:
			var v:=float(i)/sides
			var a:=TAU*v
			var d:=along*cos(a)+right*sin(a)
			var col:=pale*(.9+.105*sin(a*3.1))
			if main and j<3: col=Color("#4a423b").lerp(col,clampf(p.y*1.38,0.,1.))
			var k:=point(p+d*float(radii[j]),d,col,Vector2(v,u),BIRCH)
			if i==0 or j==0:continue
			tri(k-sides-2,k-sides-1,k)
			tri(k-sides-2,k,k-1)

func _cluster(c:Vector3,size:Vector3,u:float,crown:=false) -> void:
	var dye:=shade.lerp(light,clampf(u-.064+rng.randf_range(-.07,.06),.03,.96))
	var top:=c+Vector3.UP*size.y*.86
	top.y=height if crown else minf(top.y,height*.967)
	var hub:=point(top,Vector3.UP,dye.lerp(light,.66),Vector2(.5,.015),LEAVES,.55)
	var low:=point(c-Vector3.UP*size.y*.68,Vector3.DOWN,shade*.91,Vector2(.5,.99),LEAVES,.24)
	var start:=rng.randf()*TAU
	const N:=10
	for i in N+1:
		var j:=i%N
		var t:=float(i)/N
		var d:=ray(start+TAU*t)
		var cycle:=cos(start+j*3.)
		var p:=c+size*(d*(.66-.107*cycle)+Vector3.UP*(.546+.115*cycle))
		p.y=minf(p.y,height*.969)
		point(p,d*.74+Vector3.UP,dye*(1.12+.128*cycle),Vector2(t,.31),LEAVES,.61)
		p=c+size*(d*(.91+.109*cycle)-Vector3.UP*(.14+.27*cycle))
		point(p,d-Vector3.UP*.03,dye.lerp(light,.18)*(.985+.125*cycle),Vector2(t,.726),LEAVES,.78)
		p=c+size*(d*(.494+.108*cycle)-Vector3.UP*(.553+.212*cycle))
		point(p,d*.53-Vector3.UP,shade.lerp(dye,.54),Vector2(t,.938),LEAVES,.41)
		if i==0:continue
		var a:=low+1+(i-1)*3
		var b:=a+3
		tri(hub,a,b,false)
		tri(a,a+1,b+1,false)
		tri(a,b+1,b,false)
		tri(a+1,a+2,b+2,false)
		tri(a+1,b+2,b+1,false)
		tri(low,b+2,a+2,false)
		reduced(hub,a+1,b+1)
		reduced(low,b+1,a+1)

	# Narrow hanging stems around the rim, taller leaf fans at the crown.
	for i in 8:
		var a:=start+TAU*i/8.
		var d:=ray(a)
		var along:=ray(a+PI*.5)
		var q:=cos(float(i)*2.8+start)
		var hook:=c+size*(d*.57+Vector3.UP*(.33+.36*q))
		var reach:Vector3=size*(d*(.61-.20*q)-Vector3.UP*(1.26+.175*q))
		var width:=along*size.x*(.994+.23*q)
		spray(hook,reach,width,d+Vector3.UP*.28,dye.lerp(light,.23),FROND,.93)
		if i%3!=0 or crown: continue
		var h:=c+size*(d*.23+Vector3.UP*.62)
		spray(h,size*(d*1.04-Vector3.UP*.48),width*.91,d*.55+Vector3.UP,light,FROND,.84)
