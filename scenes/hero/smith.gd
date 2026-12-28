extends "res://scenes/orcs/raider_mesh.gd"
## A common grip in HandR coordinates. Weapons point along local +Z.
## The tip coordinates are used both by the edge trail and by the tests.
const T = preload("res://scenes/hero/techniques.gd")
const TIPS := [Vector3.ZERO,Vector3(0,0,1.99),Vector3(0,0,3.54),Vector3(0,-.495,1.43)]
const STEEL := Color("778ca4")
const EDGE := Color("eaf4f5")
const DEEP := Color("263447")
const COPPER := Color("ac6328")
const OAK := Color("703515")
const RAW := Color("c38a50")
const BLUE := Color("205781")
const ROPE := Color("dbb168")

func make(id:int) -> ArrayMesh:
	match id:
		T.SWORD: _sword()
		T.SPEAR: _spear()
		T.MAUL: _maul()
	return bake()

func _shaft(a:float,b:float,r:float,hue:Color,kind:=PLATE) -> void:
	tube([FACE*a,FACE*b],[r,r],hue,kind,10)

func _ferrule(z:float,r:float,h:float,metal_color:=BRASS) -> void:
	tube([FACE*(z-h),FACE*(z-.65*h),FACE*(z+.65*h),FACE*(z+h)],
		[r*.72,r,r,r*.72],metal_color,PLATE,10)

func _wraps(start:float,count:int,r:float,step:float) -> void:
	for i in count:
		var z:=start+i*step
		var path:=[]
		var radii:=[]
		for j in 10:
			var a:=TAU*j/9.
			path.append(Vector3(cos(a)*r,sin(a)*r,z+j*step/9.))
			radii.append(.018)
		tube(path,radii,RAW if i%2 else LEATHER,HIDE,4)

func _sword() -> void:
	_shaft(-.36,.40,.085,LEATHER,HIDE)
	_wraps(-.31,6,.086,.102)
	_ferrule(-.345,.142,.077)
	stud(FACE*-.441,.108,T.TINT[T.SWORD],CRYSTAL,-FACE)
	_ferrule(.292,.128,.035,GOLD)
	# A broad diamond section, separate bevels and recessed fuller.
	var course:=[Vector3(.34,.149,.062),Vector3(.52,.173,.083),Vector3(1.63,.118,.049),Vector3(1.78,.11,.041),Vector3(1.99,0.,.002)]
	for i in course.size()-1:
		var a:Vector3=course[i]
		var b:Vector3=course[i+1]
		for s:float in [-1.,1.]:
			for n:float in [-1.,1.]:
				var p:=Vector3(0.,n*a.z,a.x)
				var q:=Vector3(0.,n*b.z,b.x)
				var x:=Vector3(s*a.y*.73,n*a.z*.49,a.x)
				var y:=Vector3(s*b.y*.73,n*b.z*.49,b.x)
				face(p,q,y,x,STEEL if n*s>0. else SILVER,PLATE)
				face(x,y,Vector3(s*b.y,0,b.x),Vector3(s*a.y,0,a.x),EDGE,PLATE)
	for s:float in [-1.,1.]:
		tube([FACE*.34,Vector3(s*.23,0,.36),Vector3(s*.36,0,.415),Vector3(s*.414,0,.534)],
			[.105,.085,.064,.016],BRASS,PLATE,7)
		tube([Vector3(0,s*.081,.49),Vector3(0,s*.088,.63),Vector3(0,s*.056,1.45)],
			[.045,.036,.004],BLUE,PLATE,5)
		tube([Vector3(.0,s*.099,.55),Vector3(0,s*.089,.86),Vector3(0,s*.068,1.40)],
			[.019,.016,.001],T.TINT[T.SWORD],CRYSTAL,5)
		stud(Vector3(0,s*.072,.38),.127,DEEP,PLATE,AXIS*s,8)
		stud(Vector3(0,s*.138,.38),.076,T.TINT[T.SWORD],CRYSTAL,AXIS*s,4)

func _spear() -> void:
	_shaft(-.64,2.77,.066,OAK,HIDE)
	_ferrule(-.62,.105,.12)
	tube([-.66*FACE,-.886*FACE],[.089,.005],STEEL,PLATE)
	_shaft(.0,1.02,.079,LEATHER,HIDE)
	_wraps(-.15,10,.076,.114)
	for h:float in [-.275,1.07,1.21,2.29,2.48,2.70]: _ferrule(h,.096,.045)
	_shaft(2.31,2.69,.105,DEEP)
	for s:float in [-1.,1.]:
		tube([FACE*2.52,Vector3(s*.174,0,2.58),Vector3(s*.27,0,2.835)],
			[.107,.075,.002],BRASS,PLATE,6)
		var base:=FACE*2.64
		var outside:=Vector3(.186*s,0.,2.85)
		var tip:Vector3=TIPS[T.SPEAR]
		for n:float in [-1.,1.]:
			var mid:=Vector3(.122*s,n*.042,2.88)
			face(base,mid,tip,outside,EDGE,PLATE)
			face(base,Vector3(0.,n*.096,2.93),tip,mid,SILVER if s*n<0. else STEEL,PLATE)
		tube([Vector3(0,.068*s,2.65),Vector3(0,.097*s,2.93),Vector3(0,.058*s,3.25)],
			[.039,.044,.002],T.TINT[T.SPEAR],CRYSTAL,5)
		# Two short pennants below the winged socket.
		var a:=Vector3(s*.09,-.02,2.45)
		var b:=Vector3(s*.183,-.14,2.26)
		var c:=Vector3(s*.273,-.182,1.94+.09*s)
		face(a,a+FACE*.105,b+AXIS*.09,b,Color("3b9676"),WOOL)
		face(b,b+AXIS*.09,c+AXIS*.109-FACE*.04,c,Color("2b6452"),WOOL)
	_ferrule(2.46,.136,.045,GOLD)

func _maul() -> void:
	_shaft(-.32,1.45,.099,OAK,HIDE)
	_wraps(-.27,8,.101,.108)
	_ferrule(-.33,.145,.07)
	stud(FACE*-.39,.12,STEEL,PLATE,-FACE,8)
	for h:float in [.58,.77,.94,1.08]: _ferrule(h,.137,.05)
	var center:=FACE*1.43
	loft([Vector4(.274,-.43,.27,0),Vector4(.385,-.29,.34,0),Vector4(.373,.29,.34,0),Vector4(.274,.43,.27,0)],DEEP,PLATE,8,center)
	for s:float in [-1.,1.]:
		tube([center+AXIS*.304*s,center+AXIS*.37*s,center+AXIS*.47*s,center+AXIS*.512*s,center+AXIS*.513*s],
			[.341,.424,.419,.377,.001],STEEL,PLATE,8,0.,.89)
		tube([center+AXIS*.23*s,center+AXIS*.285*s,center+AXIS*.341*s],
			[.375,.412,.398],GOLD,PLATE,8,0.,.89)
		tube([center+AXIS*.407*s,center+AXIS*.439*s],[.431,.43],SILVER,PLATE,8,0.,.89)
		for axis:Vector3 in [SIDE*s,FACE*s]:
			stud(center+axis*.327,.239,BRASS,PLATE,axis,4)
			stud(center+axis*.365,.182,DEEP,PLATE,axis,4)
			stud(center+axis*.415,.127,T.TINT[T.MAUL],CRYSTAL,axis,4)
		for n:float in [-1.,1.]:
			var x:=Vector3(s*.293,.018,n*.192)
			tube([center+x-AXIS*.21,center+x+AXIS*.21],[.04,.04],T.TINT[T.MAUL],CRYSTAL,5)

# The cuff is centred on the fist, so its leather and rivets always follow
# the glTF wrist. It leaves space at the palm for the old axe and the stone.
func cuff() -> ArrayMesh:
	_shaft(-.221,-.08,.199,LEATHER,HIDE)
	_ferrule(-.184,.207,.039,BRASS)
	_ferrule(-.099,.203,.029,STEEL)
	stud(Vector3(0,.19,-.137),.063,GOLD,PLATE,AXIS,5)
	return bake()
