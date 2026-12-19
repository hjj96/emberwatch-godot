extends "res://scenes/valhalla_salute_art.gd"
## Varnished skids, pegged cheeks, a bent sling and a straw hive. All shapes
## are vertex-coloured; a finished engine still costs only three drawables.
const DARK_OAK:=Color("#513a31")
const HEART:=Color("#9c6544")
const HONEY:=Color("#b18652")
const PALE:=Color("#ccb180")
const IRON_DARK:=Color("#48575a")
const PAINTED:=Color("#647f79")
const WAX:=Color("#d5aa62")
const HIVE_CENTER:=Vector3(0,1.93,-.62)
func plank(root:PackedVector2Array,x:float,half:float,face:Color,edge:Color)->void:
	var ctr:=Vector2.ZERO
	for p in root:ctr+=p
	ctr/=float(root.size())
	# Thicker darker outside extrusion, a shallow bevel and recessed broad face.
	carving(root,half*.89,edge,edge.darkened(.13),x)
	var inset:=PackedVector2Array()
	for p in root:inset.append(ctr+(p-ctr)*.91)
	for side in [-1,1]:
		var innerx:float=x+side*half*.89;var outerx:float=x+side*half
		for i in root.size():
			var a:=root[i];var b:=root[(i+1)%root.size()]
			var ia:=inset[i];var ib:=inset[(i+1)%root.size()]
			var p0:=Vector3(innerx,a.y,a.x);var p1:=Vector3(innerx,b.y,b.x)
			var p2:=Vector3(outerx,ib.y,ib.x);var p3:=Vector3(outerx,ia.y,ia.x)
			if side==1:_face(p0,p1,p2,edge);_face(p0,p2,p3,edge)
			else:_face(p2,p1,p0,edge);_face(p3,p2,p0,edge)
		carving(inset,.003,face,edge,x+float(side)*half)
func hub(x:float,y:float,z:float,r:float)->void:
	var s:=signf(x)
	tube(Vector3(x,y,z),Vector3(x+s*.045,y,z),r,r*.94,10,IRON_DARK)
	tube(Vector3(x+s*.046,y,z),Vector3(x+s*.085,y,z),r*.57,r*.45,6,HONEY,PI/6)
func make()->Node3D:
	var root:=Node3D.new();root.name="WaspJarl"
	paint=StandardMaterial3D.new();paint.vertex_color_use_as_albedo=true;paint.vertex_color_is_srgb=true
	paint.roughness=.91
	_begin()
	var hull:=PackedVector2Array([Vector2(-1.33,.75),Vector2(-1.22,.68),Vector2(-.86,.47),Vector2(.73,.47),Vector2(1.05,.63),Vector2(1.16,.83),Vector2(1.24,.79),Vector2(1.15,.42),Vector2(.81,.18),Vector2(-.77,.16),Vector2(-1.09,.32),Vector2(-1.32,.56)])
	var cheek:=PackedVector2Array([Vector2(-.87,.42),Vector2(-.60,.36),Vector2(.08,.98),Vector2(.53,.44),Vector2(.81,.46),Vector2(.30,1.06),Vector2(.21,1.31),Vector2(-.04,1.31),Vector2(-.15,1.09)])
	for z in [-.63,.02,.56]:
		tube(Vector3(-.57,.28,z),Vector3(.57,.28,z),.14,.14,4,DARK_OAK,PI/4)
	for side in [-1,1]:
		var x:=float(side)*.53
		# Two continuous longboat runners keep the frame planted, unlike bare poles.
		plank(hull,x,.116,HEART,DARK_OAK)
		plank(cheek,x,.099,Color("#b58055"),DARK_OAK)
		tube(Vector3(x,.23,-.76),Vector3(x,.23,.74),.125,.125,6,DARK_OAK)
		# Flush iron boot and double flax binding, where the diagonal meets the hull.
		for foot in [-.66,.61]:
			var pos:=Vector3(x,.48,foot)
			var toward:=Vector3(0,.64,-foot).normalized()
			tube(pos-toward*.08,pos+toward*.11,.15,.15,6,IRON_DARK)
			for k in 2:
				var p:=pos+toward*(.11+.045*k)
				tube(p,p+toward*.028,.145,.145,7,HONEY)
		hub(x+side*.116,1.12,.10,.196)
		# One small canvas-coloured shield balances the blackened boat, not blue fins.
		var sx:float=x+side*.123
		tube(Vector3(sx,.49,-.40),Vector3(sx+side*.036,.49,-.40),.24,.234,8,DARK_OAK,PI/8)
		tube(Vector3(sx+side*.036,.49,-.40),Vector3(sx+side*.056,.49,-.40),.207,.207,8,PAINTED,PI/8)
		tube(Vector3(sx+side*.056,.49,-.40),Vector3(sx+side*.087,.49,-.40),.077,.058,7,IRON)
		hub(x+side*.120,.33,.41,.057)
	tube(Vector3(-.68,1.12,.10),Vector3(.68,1.12,.10),.121,.121,8,IRON_DARK)
	_piece(root,"Runners")
	_begin()
	var beam:=PackedVector2Array([Vector2(.99,.74),Vector2(.86,.61),Vector2(.09,.99),Vector2(-.47,1.37),Vector2(-.68,1.50),Vector2(-.65,1.64),Vector2(-.38,1.58),Vector2(.18,1.25)])
	plank(beam,0,.131,HEART,DARK_OAK)
	tube(Vector3(0,.76,.73),Vector3(0,.83,.66),.235,.235,6,IRON_DARK)
	tube(Vector3(0,.74,.80),Vector3(0,.84,.64),.19,.17,6,IRON)
	# Curved split cradle: a genuine open sling, so the nest reads as cargo.
	for sg in [-1,1]:
		var s:=float(sg)
		var prev:=Vector3(0,1.50,-.52)
		for p:Vector3 in [Vector3(s*.23,1.43,-.65),Vector3(s*.41,1.53,-.68),Vector3(s*.48,1.74,-.70),Vector3(s*.45,1.91,-.70)]:
			tube(prev,p,.085,.075,6,Color("#77533f"))
			prev=p
		tube(Vector3(s*.43,1.66,-.69),Vector3(s*.47,1.78,-.70),.096,.088,7,HONEY)
		for z in [-.83,-.47]:
			tube(Vector3(s*.44,1.77,-.70),Vector3(s*.27,1.43,z),.030,.035,6,DARK_OAK)
	_piece(root,"Horns")
	_begin()
	# Narrow lid, broad belly, uneven courses around a dark inner straw core.
	var cy:=1.42;var z:=-.63
	var radii:=[.17,.29,.39,.45,.46,.43,.345,.24,.135]
	var shades:=[Color("#a57a47"),Color("#bd9059"),Color("#c49b67"),Color("#b78b54"),Color("#d0a469"),Color("#bf9860"),Color("#ad8050"),Color("#c69f69")]
	for i in 8:
		var y:=cy+i*.128
		var r0:float=radii[i];var r1:float=radii[i+1];var face:Color=shades[i]
		var mid:=lerpf(r0,r1,.6)
		tube(Vector3(0,y,z),Vector3(0,y+.031,z),r0,r0+.012,12,face.darkened(.21),PI/12)
		tube(Vector3(0,y+.031,z),Vector3(0,y+.082,z),r0+.012,mid+.014,12,face.lightened(.025),PI/12)
		tube(Vector3(0,y+.082,z),Vector3(0,y+.125,z),mid+.014,r1,12,face,PI/12)
	# Four interrupted binding reeds: a handful of broad, warm marks breaks a
	# perfect lathed surface without replacing the shape with texture noise.
	for k in 6:
		var theta:=TAU*k/6+.19
		for j in [2,4,6]:
			var y:=cy+float(j)*.128
			var a:=theta-.067 if j%4 else theta+.068
			var b:=theta+.068 if j%4 else theta-.065
			var radius:float=radii[j]+.013
			var upper:float=radii[j+1]+.014
			tube(Vector3(cos(a)*radius,y+.019,z+sin(a)*radius),Vector3(cos(b)*upper,y+.106,z+sin(b)*upper),.019,.016,5,Color("#987648"))
	tube(Vector3(0,2.438,z),Vector3(0,2.48,z),.15,.095,9,HONEY,PI/9)
	# An entrance, dark inside a thick lip. A single wax seal sits above it.
	var v:=Vector3(0,1.94,-1.066)
	tube(v,v+Vector3(0,0,-.045),.146,.135,7,DARK_OAK,PI/7)
	tube(v+Vector3(0,0,-.046),v+Vector3(0,0,-.058),.099,.089,7,Color("#382e2c"),PI/7)
	tube(v+Vector3(0,.204,.014),v+Vector3(0,.204,-.025),.081,.067,6,WAX,PI/6)
	# Low, integrated looping handle in place of ornamental spikes.
	var last:=Vector3(-.105,2.41,z)
	for p:Vector3 in [Vector3(-.13,2.54,z),Vector3(-.08,2.63,z),Vector3(.075,2.63,z),Vector3(.13,2.54,z),Vector3(.105,2.41,z)]:
		tube(last,p,.041,.045,5,DARK_OAK)
		last=p
	_piece(root,"Loaded")
	return root
