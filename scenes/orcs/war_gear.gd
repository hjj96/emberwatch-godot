extends "res://scenes/orcs/raider_mesh.gd"
## Keep the belt and boots of the original cast visible. Each job has one
## large shape above the belt. The weapon and hands have their own pivots.

func build(profile:Array) -> ArrayMesh:
	style(profile)
	match role:
		Role.SCOUT:
			_sling(1.)
		Role.ARCHER:
			_jerkin(cloth,WOOL)
			_sling(-1.)
			_quiver()
		Role.CUTTER:
			_jerkin(metal,PLATE)
			_guard(-1.,false)
			_cowl(cloth)
		Role.BANNER:
			_cloak()
			_cowl(cloth)
		Role.BERSERKER:
			_guard(1.,true)
			_sling(1.)
		Role.WOLF:
			_jerkin(Color("694235"),HIDE)
			_cowl(trim,FUR)
		Role.QUARRY,Role.EMBER:
			_carrier()
			if role==Role.EMBER: _cowl(cloth)
			else: _sling(-1.)
		Role.SEER,Role.WINTER:
			_jerkin(cloth,WOOL)
			_cloak()
			if role==Role.WINTER: _cowl(Color("7f99a4"),FUR)
			else: _cowl(cloth.lightened(.14))
			_gem()
		Role.CAPTAIN:
			_jerkin(metal,PLATE)
			_cloak()
			for side:float in [-1.,1.]: _guard(side,true)
			_cowl(cloth)
			_gem()
	return bake()

# Same grip, tip and one draw as the original amethyst.
func frost_staff() -> ArrayMesh:
	tube([AXIS*.012,AXIS*.281,AXIS*.82],[.145,.187,.002],Color("3b9eb6"),CRYSTAL,5)
	for s:float in [-1.,1.]:
		tube([AXIS*.066,Vector3(s*.178,.231,0.),Vector3(s*.271,.524,-.023)],
				[.118,.099,.002],Color("367fae"),CRYSTAL,5)
	return bake()

func _jerkin(shade:Color,finish:int) -> void:
	panel=ClothPanel.JERKIN
	loft([Vector4(.576,-.138,.444,0),Vector4(.627,-.114,.497,0),
		Vector4(.65,.051,.518,0),Vector4(.627,.182,.49,0),
		Vector4(.558,.305,.44,0),Vector4(.421,.425,.354,0),
		Vector4(.23,.545,.199,0)],shade,finish,14)
	panel=ClothPanel.PLAIN

# Intersect two parallel planes with the rounded body. Front and back
# meet at the shoulder and the bottom ends tuck beneath the leather belt.
func _sling(side:float) -> void:
	panel=ClothPanel.STRAP
	var size:=Vector3(.658,.545,.526)
	if role==Role.ARCHER: size=Vector3(.695,.58,.551)
	var tangent:=Vector3(.763*side,.646,0.)
	var across:=Vector3(-.646*side,.763,0.)
	var rails:=[[],[]]
	for i in 2:
		var offset:=across*(.026+.278*i)
		var radius:=sqrt(1.-offset.length_squared())
		var start:=asin((-.163/size.y-offset.y)/(radius*tangent.y))
		for j in 17:
			var a:=lerpf(start,PI-start,j/16.)
			var p:=offset+(tangent*sin(a)+FACE*cos(a))*radius
			rails[i].append(p*size+AXIS*.035)
	for j in 16:
		face(rails[0][j],rails[0][j+1],rails[1][j+1],rails[1][j],LEATHER,HIDE)
	var disk:Vector3=rails[0][4].lerp(rails[1][4],.5)
	panel=ClothPanel.PLAIN
	var normal:=(disk/size).normalized()
	detail=1
	tube([disk-normal*.032,disk+normal*.037,disk+normal*.048],[.079,.091,.0],BRASS,PLATE,8)
	detail=0

func _cowl(dye:Color,kind:=WOOL) -> void:
	panel=ClothPanel.COLLAR
	loft([Vector4(.401,.305,.347,0),Vector4(.542,.352,.44,0),
		Vector4(.469,.496,.423,0),Vector4(.298,.554,.277,0)],dye,kind,14)
	var a:=Vector3(-.442,.38,.291)
	var b:=Vector3(.405,.38,.345)
	var tip:=Vector3(-.079,.099,.563)
	plate([a,b,tip],Vector3(-.042,.334,.51),dye,kind)
	detail=1
	face(a,tip,tip+Vector3(.101,.104,.0),a+Vector3(.136,.04,.086),dye.lightened(.095),kind)
	panel=ClothPanel.PLAIN
	detail=0

func _guard(side:float,spiked:bool) -> void:
	panel=ClothPanel.GUARD
	var p:=Vector3(side*.48,.278,0.)
	loft([Vector4(.139,-.132,.21,0),Vector4(.27,-.052,.326,0),
		Vector4(.259,.083,.32,0),Vector4(.191,.192,.22,0),
		Vector4(.0,.267,.0,0)],metal,PLATE,10,p)
	panel=ClothPanel.PLAIN
	if spiked:
		var root:=p+Vector3(side*.104,.122,.016)
		var tip:=root+Vector3(side*.256,.345,.034)
		tube([root,root.lerp(tip,.5)+SIDE*side*.03,tip],[.135,.083,.002],BONE,IVORY,7)
	detail=1
	loft([Vector4(.264,-.068,.319,0),Vector4(.278,-.041,.336,0),
		Vector4(.272,.006,.331,0)],SILVER if role==Role.CUTTER else BRASS,PLATE,10,p)
	detail=0

func _cloak() -> void:
	panel=ClothPanel.CLOAK
	var hem:=[]
	var collar:=[]
	var waist:=[]
	for i in 9:
		var t:=(i-4.)/4.
		collar.append(Vector3(.359*t,.441,-.356+.135*t*t))
		waist.append(Vector3(.56*t,.082,-.632+.177*t*t-.025*cos(i*PI)))
		hem.append(Vector3(.651*t,-.39+.164*t*t-.034*cos(i*PI),-.715+.158*t*t-.041*cos(i*PI)))
	for i in 8:
		face(collar[i],waist[i],waist[i+1],collar[i+1],cloth,WOOL,Vector2(.0,.28))
		face(waist[i],hem[i],hem[i+1],waist[i+1],cloth,WOOL,Vector2(.28,.92))
		detail=1
		face(waist[i].lerp(hem[i],.909)-FACE*.011,hem[i]-FACE*.009,
			hem[i+1]-FACE*.009,waist[i+1].lerp(hem[i+1],.909)-FACE*.011,trim,WOOL,Vector2(.87,.92))
		detail=0

	panel=ClothPanel.PLAIN

func _quiver() -> void:
	var p:=Vector3(.19,-.25,-.44)
	var rim:=Vector3(-.53,.61,-.441)
	var axis:=p.direction_to(rim)
	tube([p,p.lerp(rim,.36),rim,rim+axis*.054],[.151,.172,.208,.185],LEATHER,HIDE,9)
	var q:=p.lerp(rim,.91)
	tube([q,q+axis*.068],[.217,.217],BRASS,PLATE,9)
	for i in 3:
		var origin:=rim+Vector3(-.106+.093*i,-.063+.055*i,.076*cos(3.21*i))
		var tip:=origin+Vector3(-.34+.048*i,.376+.139*sin(i*2.224),-.042)
		tube([origin-axis*.106,tip],[.018,.017],BONE,HIDE,5)
		var tail:=tip.lerp(origin,.42)
		tube([tail,tail.lerp(tip,.66),tip],[.012,.075,.025],Color("de6842"),FUR,5,.41,.69)

func _carrier() -> void:
	var p:=Vector3(.0,.036,-.474)
	loft([Vector4(.327,-.36,.213,0),Vector4(.439,.43,.237,-.143),
		Vector4(.411,.465,.205,-.149)],LEATHER,HIDE,10,p)
	detail=1
	for k in 2:
		var h:=-.284+.644*k
		var w:=.352+.096*k
		loft([Vector4(w,h,.246,-.022-.118*k),Vector4(w+.011,h+.073,.257,-.041-.118*k)],metal,PLATE,10,p)
	detail=0
	for j in 3:
		var q:=p+Vector3((j%3-1.)*.328,.62+.145*absf(j-1.),-.185+.106*sin(float(j)*1.85))
		var shade:=Color("9b4a30") if role==Role.EMBER else Color("768397")
		loft([Vector4(.119,-.192,.134,0),Vector4(.221,-.026,.167,-.037),
			Vector4(.161,.136,.153,.0),Vector4(.031,.219,.026,.022)],shade,STONE,6,q)

func _gem() -> void:
	var boss:=role==Role.CAPTAIN
	var p:=Vector3(.0,.17,.562)
	var diamond:=[p+AXIS*.148,p+SIDE*.116,p-AXIS*.151,p-SIDE*.116]
	plate(diamond,p+FACE*.065,BRASS)
	var inset:=[]
	for point:Vector3 in diamond: inset.append(point.lerp(p,.29)+FACE*.035)
	plate(inset,p+FACE*.105,Color("df4022") if boss else trim,CRYSTAL)
