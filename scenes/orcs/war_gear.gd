extends "res://scenes/orcs/raider_mesh.gd"
## Shoulder, chest and carried kit form one rigid group on BodyPivot.
## Weapons, hands and the throwing stone are animated independently.

func build(profile:Array) -> ArrayMesh:
	style(profile)
	_jerkin()
	_skirt()
	_belt()
	match role:
		Role.SCOUT:
			_sling(1.)
			_fur(1.,Color("855139"))
			_medallion(1.,.092)
		Role.ARCHER:
			_sling(-1.)
			_quiver()
			_cowl()
			_medallion(-1.,.086)
		Role.CUTTER:
			_sling(-1.)
			_guard(-1.,false)
			_cowl()
		Role.BANNER:
			_cloak()
			for s:float in [-1.,1.]:
				_sling(s)
				_guard(s,false)
				_medallion(s,.114)
		Role.BERSERKER:
			_sling(1.)
			_guard(1.,true)
			_necklace()
		Role.WOLF:
			_sling(1.)
			_cloak()
			for s:float in [-1.,1.]: _fur(s,trim)
			_medallion(1.,.102)
		Role.QUARRY,Role.EMBER:
			_carrier()
			for s:float in [-1.,1.]:
				_sling(s)
				_guard(s,false)
			_cowl()
		Role.SEER,Role.WINTER:
			_cloak()
			for s:float in [-1.,1.]: _fur(s,cloth.lightened(.18))
			_necklace()
			_gem()
		Role.CAPTAIN:
			_cloak()
			for s:float in [-1.,1.]:
				_sling(s)
				_guard(s,true)
				_medallion(s,.112)
			_gem()
	return bake()

func _jerkin() -> void:
	if role==Role.BERSERKER: return
	var shade:=cloth.darkened(.21)
	var finish:=WOOL
	if role in [Role.SCOUT,Role.EMBER,Role.QUARRY,Role.WOLF]:
		shade=Color("633926")
		finish=HIDE
	if role in [Role.CAPTAIN,Role.CUTTER,Role.BANNER]:
		shade=metal
		finish=PLATE
	# Keep the cast's existing belt, buckle and shorts visible at the seam.
	loft([Vector4(.58,-.172,.457,0),Vector4(.625,-.151,.49,0),
		Vector4(.665,.018,.528,0),Vector4(.642,.154,.503,0),
		Vector4(.571,.277,.45,0),Vector4(.452,.397,.376,0),
		Vector4(.294,.525,.26,0),Vector4(.131,.535,.127,0)],shade,finish,16)
	if finish==PLATE:
		detail=1
		for i in 2:
			var h:=-.097+i*.13
			var w:=.664+i*.012
			loft([Vector4(w-.016,h-.033,w*.79-.016,0),Vector4(w,h,w*.79,0),
				Vector4(w-.013,h+.03,w*.79-.013,0)],shade.lightened(.18),PLATE,16)
		detail=0

func _belt() -> void:
	# Leave the embossed faces of the band's original fasteners exposed.
	loft([Vector4(.596,-.229,.476,0.),Vector4(.634,-.151,.501,0.)],BLACK,HIDE,16)
	var center:=Vector3(0.,-.267,.527)
	var corners:=6 if role in [Role.CAPTAIN,Role.QUARRY,Role.EMBER] else 10
	var shade:=trim if role in [Role.SEER,Role.WINTER] else BRASS
	tube([center-FACE*.073,center,center+FACE*.021,center+FACE*.028],
		[.131,.134,.119,.001],shade,PLATE,corners)
	detail=1
	stud(center+FACE*.03,.096,BLACK,PLATE,FACE,corners)
	stud(center+FACE*.077,.064,shade,PLATE,FACE,4)
	detail=0

func _skirt() -> void:
	# Splayed guard flaps stop above the moving knees.
	var long:=role in [Role.SEER,Role.WINTER,Role.CAPTAIN,Role.BANNER]
	var length:=.302 if long else .235
	for i in range(-2,3):
		var angle:=i*.59
		var forward:=FACE.rotated(AXIS,angle)
		var across:=SIDE.rotated(AXIS,angle)
		var p:=forward*Vector3(.581,0.,.442)-AXIS*.318
		var w:=across*(.167 if i==0 else .144)
		var tip:=p+forward*.078-AXIS*(length if i==0 else length*.78)
		var dye:=metal if role==Role.CAPTAIN else LEATHER.darkened(.13)
		if i==0: dye=cloth
		face(p-w,p+w,tip+w*.89,tip-w*.89,dye,WOOL)
		detail=1
		if i==0:
			var a:=tip-w*.9+forward*.006
			var b:=tip+w*.9+forward*.006
			face(a,b,b+AXIS*.036,a+AXIS*.036,trim,WOOL)
			stud(tip+AXIS*.061+forward*.009,.046,GOLD,PLATE,forward,4)
		else:
			stud(p-AXIS*.047+forward*.017,.028,BRASS,PLATE,forward,5)
		detail=0

func _chest(x:float,y:float,sign_z:float) -> Vector3:
	var h:=(y-.039)*1.85
	var z:=sqrt(maxf(.02,1.-x*x*2.15-h*h))*.532
	if role==Role.BERSERKER: z*=.93
	return Vector3(x,y,(z+.022)*sign_z)

func _sling(s:float) -> void:
	var color:=Color("75412a") if role in [Role.BANNER,Role.CUTTER,Role.CAPTAIN] else Color("45252a")
	for front:float in [1.,-1.]:
		var left:=[]
		var right:=[]
		for j in 9:
			var h:=-.182+.078*j
			var x:=s*(-.365+.093*j)
			left.append(_chest(x-.088,h,front))
			right.append(_chest(x+.088,h,front))
		for j in 8:
			face(left[j],left[j+1],right[j+1],right[j],color,HIDE)
		detail=2
		for line in [left,right]:
			var seam:=[.009,.009,.009,.009,.009,.009,.009,.009,.009]
			tube(line,seam,Color("cd8a52"),HIDE,4)
		detail=1
		if front>0:
			for i in [1,3,6]:
				stud(left[i].lerp(right[i],.5)+FACE*.012,.027,BRASS)
		detail=0

func _medallion(s:float,size:float) -> void:
	var p:=Vector3(s*.245,.274,.465)
	var dir:=Vector3(s*.32,.21,.92)
	tube([p-dir*.081,p,p+dir*.028],[size*.81,size,size*.84],BRASS,PLATE,8)
	stud(p+dir*.023,size*.75,metal,PLATE,dir,8)
	detail=1
	stud(p+dir*(.022+size*.46),size*.4,GOLD,PLATE,dir,4)
	detail=0

func _cowl() -> void:
	loft([Vector4(.446,.359,.399,0),Vector4(.523,.39,.441,0),
		Vector4(.448,.505,.41,0),Vector4(.298,.554,.277,0)],cloth,WOOL,14)
	var a:=Vector3(-.386,.422,.328)
	var b:=Vector3(.339,.417,.352)
	var v:=Vector3(-.092,.157,.533)
	plate([a,b,v],Vector3(-.042,.351,.49),cloth.lightened(.06),WOOL)
	detail=1
	tube([a,v,b],[.019,.026,.016],trim,WOOL,4)
	detail=0

func _fur(s:float,dye:Color) -> void:
	for j in 9:
		var theta:=s*(.57+j*.281)
		var dir:=FACE.rotated(AXIS,theta)
		var base:=dir*Vector3(.304,0.,.277)+AXIS*.442
		var crown:=dir*Vector3(.49,0.,.425)+AXIS*(.416+.037*sin(j*4.52))
		var tail:=dir*Vector3(.735,0.,.583)+AXIS*(.129+.085*cos(j*2.16))
		var fur:=dye.darkened(.073*(j%3))
		tube([base,crown,tail],[.094,.157,.003],fur,FUR,5,.36,.78)
		if j%2==0:
			detail=1
			tube([base+AXIS*.06,crown+AXIS*.036+dir*.05,tail+AXIS*.122+dir*.018],
				[.061,.124,.003],dye.lightened(.11),FUR,5,.28,.7)
			detail=0

func _guard(s:float,spiked:bool) -> void:
	var heavy:=role==Role.CAPTAIN
	var p:=Vector3(s*(.55 if heavy else .50),.235,.0)
	var w:=.313 if heavy else .257
	var depth:=w*1.22
	var top:=.354 if heavy else .273
	loft([Vector4(.17,-.149,.206,0),Vector4(w,-.042,depth,0),
		Vector4(w*.95,.086,depth*.96,0),Vector4(w*.69,top*.77,depth*.66,0),
		Vector4(.0,top,.0,0)],metal,PLATE,10,p)
	loft([Vector4(w*.96,-.065,depth*.95,0),Vector4(w*1.026,-.036,depth*1.03,0),
		Vector4(w*1.02,.022,depth*1.027,0),Vector4(w*.91,.041,depth*.97,0)],BRASS,PLATE,10,p)
	detail=1
	for j in 4:
		var normal:=FACE.rotated(AXIS,s*(.184+.669*j))
		var q:=p+normal*Vector3(w*.925,0.,depth*.913)+AXIS*.066
		stud(q,.029,GOLD,PLATE,normal)
	detail=0
	if not spiked: return
	var n:=3 if heavy else 2
	for i in n:
		var shift:=i-(n-1.)*.5
		var root:=p+Vector3(s*.122,.17-.048*absf(shift),shift*.177)
		var tip:=root+Vector3(s*(.292-.042*absf(shift)),.32-.125*absf(shift),shift*.135)
		tube([root,root.lerp(tip,.53)+SIDE*s*.038,tip],[.104,.061,.003],BONE,IVORY,6)
		detail=1
		tube([root-AXIS*.023,root.lerp(tip,.23)],[.121,.098],BRASS,PLATE,7)
		detail=0

func _cloak() -> void:
	var hem:=[]
	var collar:=[]
	var waist:=[]
	var long:=role!=Role.WOLF
	for i in 9:
		var t:=(i-4.)/4.
		collar.append(Vector3(.359*t,.441,-.356+.135*t*t))
		waist.append(Vector3(.56*t,.082,-.632+.177*t*t-.036*cos(i*PI)))
		hem.append(Vector3(.651*t,(-.491 if long else -.304)+.164*t*t-.062*cos(i*PI),-.715+.158*t*t-.041*cos(i*PI)))
	for i in 8:
		face(collar[i],waist[i],waist[i+1],collar[i+1],cloth,WOOL,Vector2(.0,.28))
		face(waist[i],hem[i],hem[i+1],waist[i+1],cloth,WOOL,Vector2(.28,.92))
		detail=1
		face(waist[i].lerp(hem[i],.909)-FACE*.011,hem[i]-FACE*.009,
			hem[i+1]-FACE*.009,waist[i+1].lerp(hem[i+1],.909)-FACE*.011,trim,WOOL,Vector2(.87,.92))
		detail=0

func _quiver() -> void:
	var p:=Vector3(.19,-.25,-.44)
	var rim:=Vector3(-.53,.61,-.441)
	var axis:=p.direction_to(rim)
	tube([p,p.lerp(rim,.36),rim,rim+axis*.054],[.151,.172,.208,.185],LEATHER,HIDE,9)
	for t:float in [.05,.91]:
		var q:=p.lerp(rim,t)
		var w:=.217 if t>.5 else .173
		tube([q,q+axis*.063],[w,w],BRASS,PLATE,9)
	for i in 4:
		var origin:=rim+Vector3(-.106+.064*i,-.063+.055*i,.076*cos(3.21*i))
		var tip:=origin+Vector3(-.34+.048*i,.376+.139*sin(i*2.224),-.042)
		tube([origin-axis*.106,tip],[.018,.017],GOLD,HIDE,5)
		var tail:=tip.lerp(origin,.42)
		tube([tail,tail.lerp(tip,.66),tip],[.012,.075,.025],OXIDE if i%2 else Color("f5ad47"),FUR,5,.41,.69)

func _carrier() -> void:
	var p:=Vector3(.0,.036,-.474)
	loft([Vector4(.327,-.36,.213,0),Vector4(.439,.43,.237,-.143),
		Vector4(.411,.465,.205,-.149)],LEATHER,HIDE,10,p)
	for k in 2:
		var h:=-.284+.644*k
		var w:=.352+.096*k
		loft([Vector4(w,h,.246,-.022-.118*k),Vector4(w+.011,h+.073,.257,-.041-.118*k)],metal,PLATE,10,p)
	for j in 5:
		var q:=p+Vector3((j%3-1.)*.328,.51+.219*floorf(j/3.),-.185+.106*sin(float(j)*1.85))
		if j>=3: q.x=.411*(1. if j==3 else -1.)
		var shade:=Color("687285").lightened(.061*j)
		loft([Vector4(.119,-.192,.134,0),Vector4(.221,-.026,.167,-.037),
			Vector4(.161,.136,.153,.0),Vector4(.031,.219,.026,.022)],shade,STONE,6,q)
	for s:float in [-1.,1.]:
		tube([Vector3(s*.265,-.282,-.665),Vector3(s*.368,.437,-.798),
			Vector3(s*.311,.563,-.349)],[.041,.039,.037],BRASS,HIDE,5)

func _necklace() -> void:
	var path:=[]
	var width:=[]
	for i in 9:
		var x:=(i-4.)*.111
		var p:=_chest(x,.23+.642*x*x,1.)+FACE*.023
		path.append(p)
		width.append(.024)
		if i%2==1:
			tube([p,p-AXIS*.058+FACE*.044,p-AXIS*.182+FACE*.116],
				[.046,.048,.001],BONE,IVORY,6,.22)
		else: stud(p,.036,GOLD)
	tube(path,width,BLACK,HIDE,5)

func _gem() -> void:
	var boss:=role==Role.CAPTAIN
	var p:=Vector3(.0,.094,.595)
	var diamond:=[p+AXIS*.174,p+SIDE*.116,p-AXIS*.197,p-SIDE*.116]
	plate(diamond,p+FACE*.065,BRASS)
	var inset:=[]
	for point:Vector3 in diamond: inset.append(point.lerp(p,.29)+FACE*.035)
	plate(inset,p+FACE*.105,Color("df4022") if boss else trim,CRYSTAL)
