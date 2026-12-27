extends "res://scenes/orcs/raider_mesh.gd"
## Built in HeadPivot coordinates. Leave space above the captain's circlet
## for the separate Eclipse Crown, which only appears on the Warlord.

func build(profile:Array) -> ArrayMesh:
	style(profile)
	_jewels()
	match role:
		Role.SCOUT:
			_headband(LEATHER,BRASS)
			_crest(6,.335,trim)
			_braid(1.,.51,trim)
		Role.ARCHER:
			_hood(false)
			_feather(1.,.45)
		Role.CUTTER:
			_helm(false)
			_crest(5,.18,cloth)
			_cheeks(false)
		Role.BANNER:
			_headband(cloth,BRASS)
			_knot(BLACK,.41)
			for side in [-1.,1.]: _braid(side,.54,BLACK)
		Role.BERSERKER:
			_crest(7,.42,BLACK)
			_headband(Color("46211f"),trim)
		Role.WOLF:
			_pelt()
			for side in [-1.,1.]: _braid(side,.53,Color("bc844b"))
		Role.QUARRY,Role.EMBER:
			_helm(true)
			if role==Role.EMBER: _knot(trim,.29)
			else: _cheeks(false)
		Role.SEER,Role.WINTER:
			_hood(true)
			_antlers()
		Role.CAPTAIN:
			_headband(metal,BRASS)
			_cheeks(true)
			for side in [-1.,1.]: _braid(side,.55,BLACK)
	return bake()

func _jewels() -> void:
	var boss:=role==Role.CAPTAIN
	var heavy:=role in [Role.BERSERKER,Role.QUARRY,Role.WOLF] or boss
	var size:=1.52 if boss else 1.24 if heavy else .92
	for s:float in [-1.,1.]:
		var root:=Vector3(s*.135,-.283,.468)
		var broken:=s<0 and role in [Role.BERSERKER,Role.CUTTER,Role.EMBER]
		var tip:=Vector3(s*(.19+.016*size),-.263+.165*size,.52)
		var arc:=Vector3(.034*s,.078,.062)*size
		var thick:=.047*size
		var tooth:=[root-AXIS*.034,root,root+arc,tip]
		if broken: tooth[3]=root+arc*1.29
		tube(tooth,[.51*thick,thick,.60*thick,.34*thick if broken else .001],BONE,IVORY,7)
		detail=1
		if boss or (s>0 and heavy):
			tube([root+arc*.05,root+arc*.33],[thick*1.07,thick],BRASS,PLATE,8)
		var ring:=Vector3(s*.473,.012,.069)
		if s<0 or role in [Role.ARCHER,Role.CAPTAIN,Role.SEER]:
			hoop(ring,.065,.016,GOLD,.53,TAU-.95,10,Vector3(s*.49,0,.87))
			stud(ring+AXIS*.053,.024,GOLD)
		else:
			stud(ring+AXIS*.036,.027,GOLD)
		detail=0
	if role in [Role.CAPTAIN,Role.BERSERKER,Role.QUARRY,Role.EMBER]:
		detail=1
		hoop(Vector3(0.,-.157,.512),.048,.013,GOLD,.33,TAU-.66)
		detail=0

func _headband(dye:Color,piping:Color) -> void:
	var finish:=PLATE if role==Role.CAPTAIN else WOOL
	loft([Vector4(.374,.091,.369,0),Vector4(.411,.124,.402,0),
		Vector4(.394,.209,.371,0),Vector4(.294,.284,.292,-.02),Vector4(.197,.34,.197,0)],dye,finish,16)
	loft([Vector4(.407,.117,.4,0),Vector4(.414,.135,.407,0),Vector4(.404,.148,.397,0)],piping,PLATE,16)
	detail=1
	for i in range(-3,4):
		var dir:=FACE.rotated(AXIS,i*.37)
		stud(dir*.396+AXIS*.181,.033 if i!=0 else .046,piping,PLATE,dir,5)
	detail=0
	if role in [Role.SCOUT,Role.BERSERKER,Role.BANNER]:
		for s:float in [-1.,1.]:
			var p:=Vector3(.23,.18,-.266)
			tube([p,p+Vector3(.065*s,-.013,-.27),p+Vector3(.16*s,-.18+.09*s,-.55)],
				[.086,.072,.014],cloth,WOOL,5,.95,.42,AXIS)

func _crest(n:int,height:float,hair:Color) -> void:
	for i in n:
		var t:=float(i)/(n-1)
		var a:=.69-2.12*t
		var out:=Vector3(0.,cos(a),sin(a))
		var root:=out*.311
		var spread:=(.5+.5*sin(PI*(.03+.91*t)))*height
		var finish:=Vector3(.034*cos(i*2.7),.015,-.17)
		if role==Role.SCOUT:
			finish=Vector3(-.136+.223*t,.01,-.248)
		if role==Role.BERSERKER:
			finish.y+=.045*cos(3.08*i)
		var tip:=root+out*(spread+.073)+finish
		var col:=hair.lightened(.062*(i%3)).darkened(.13*t)
		tube([root,root+out*.143+finish*.19,tip],[.116,.138,.008],col,FUR,6,.45,.82)
		if role==Role.BERSERKER:
			detail=1
			tube([tip.lerp(root,.37),tip],[.073,.006],Color("ca5030"),FUR,6,.45)
			detail=0

func _braid(s:float,length:float,dye:Color) -> void:
	var p:=Vector3(.307*s,.083,.194)
	tube([p,p+Vector3(.038*s,-.149,.045),p+Vector3(.045*s,-.85*length,.092),
		p+Vector3(.091*s,-length,.13)],[.092,.078,.057,.003],dye,FUR,6,.32)
	detail=1
	for j in 3:
		var base:=p+Vector3(.038*s,-.123-j*length*.23,.064+.015*j)
		tube([base,base-AXIS*.043],[.082-.003*j,.082-.003*j],BRASS,PLATE,6)
	detail=0

func _knot(hair:Color,height:float) -> void:
	var p:=Vector3(0.,.295,-.085)
	tube([p,p+Vector3(0.,.13,-.023),p+Vector3(.05,height*.91,-.17),
		p+Vector3(.081,height*.63,-.397)],[.116,.101,.163,.012],hair,FUR,8,.78)
	tube([p+AXIS*.072,p+AXIS*.153],[.129,.119],GOLD,PLATE,8)

func _cheeks(chief:bool) -> void:
	for s:float in [-1.,1.]:
		var p:=Vector3(.316*s,.169,.207)
		var rim:=p+Vector3(.081*s,-.14,-.024)
		var tip:=p+Vector3(.019*s,-.39,.079)
		var inner:=p+Vector3(-.052*s,-.278,.139)
		var joint:=p+Vector3(.032*s,-.19,.084)
		plate([p,rim,tip,inner,p+Vector3(-.04*s,-.06,.133)],joint,metal)
		detail=1
		tube([inner,tip,rim],[.021,.021,.022],BRASS if chief else SILVER,PLATE,4)
		stud(joint,.036,GOLD)
		detail=0

func _helm(padded:bool) -> void:
	var dye:=LEATHER if padded else metal
	var finish:=HIDE if padded else PLATE
	loft([Vector4(.381,.119,.37,0),Vector4(.421,.20,.419,-.013),Vector4(.384,.32,.373,-.018),
		Vector4(.264,.43,.251,-.022),Vector4(.073,.49,.077,-.026),Vector4(0.,.5,0.,-.026)],dye,finish,14)
	loft([Vector4(.419,.123,.405,0),Vector4(.431,.157,.424,0),Vector4(.431,.205,.425,0),Vector4(.40,.228,.40,0)],metal.lightened(.13),PLATE,14)
	for i in (6 if padded else 4):
		var dir:=FACE.rotated(AXIS,TAU*i/(6. if padded else 4.))
		tube([dir*.425+AXIS*.151,dir*.382+AXIS*.318,dir*.263+AXIS*.437,
			AXIS*.499],[.039,.042,.034,.031],BRASS if i==0 else metal.lightened(.23),PLATE,5)
	detail=1
	for i in 12:
		var dir:=FACE.rotated(AXIS,(i+.5)*TAU/12.)
		stud(dir*.424+AXIS*.168,.026,BRASS,PLATE,dir)
	detail=0

func _hood(magic:bool) -> void:
	var top:=.63 if magic else .52
	loft([Vector4(.493,-.29,.447,-.04),Vector4(.456,.015,.447,-.08),
		Vector4(.441,.227,.43,-.047)],cloth,WOOL,14,Vector3.ZERO,1.01,TAU-2.02)
	loft([Vector4(.436,.174,.494,.009),Vector4(.456,.286,.504,-.05),
		Vector4(.358,.438,.433,-.125),Vector4(.206,top,.33,-.24),
		Vector4(.013,top-.052,.061,-.62)],cloth,WOOL,14)
	for s:float in [-1.,1.]:
		tube([Vector3(.398*s,-.299,.198),Vector3(.331*s,-.028,.304),
			Vector3(.324*s,.152,.35),Vector3(.19*s,.243,.445),Vector3(0.,.267,.488)],
			[.072,.053,.041,.039,.037],trim,WOOL,5)
		var band:=[Vector3(.387*s,-.288,.246),Vector3(.354*s,.056,.335),
			Vector3(.215*s,.229,.464),Vector3(0.,.267,.513)]
		detail=1
		tube(band,[.014,.016,.016,.018],BRASS,PLATE,4)
		detail=0
	stud(Vector3(0.,.317,.458),.084,BRASS,PLATE,FACE,4)
	if magic: stud(Vector3(0.,.32,.497),.064,trim,CRYSTAL,FACE,4)

func _antlers() -> void:
	for s:float in [-1.,1.]:
		var start:=Vector3(s*.273,.277,-.046)
		var fork:=start+Vector3(s*.284,.26,-.063)
		tube([start,start+Vector3(s*.216,.037,.025),fork,
			fork+Vector3(s*.109,.231,-.224)],[.105,.082,.062,.007],BONE,IVORY,6)
		tube([fork-AXIS*.082,fork+Vector3(-s*.085,.132,.068)],[.061,.004],BONE,IVORY,5)
		tube([start+SIDE*.124*s,start+SIDE*.194*s],[.111,.107],BRASS,PLATE,7)
		if role==Role.SEER: _braid(s,.519,Color("cab6db"))

func _feather(s:float,length:float) -> void:
	var base:=Vector3(s*.325,.178,.166)
	var tip:=base+Vector3(s*.235,length,-.26)
	tube([base,base.lerp(tip,.43)+FACE*.072,tip],[.022,.114,.002],Color("cf542c"),FUR,5,.8,.36)
	tube([base,base.lerp(tip,.45)+FACE*.112,tip],[.014,.012,.001],BONE,IVORY,4,.8)

func _pelt() -> void:
	loft([Vector4(.4,-.342,.395,-.03),Vector4(.453,.028,.462,-.04),Vector4(.43,.201,.456,-.019)],trim.darkened(.13),FUR,12,Vector3.ZERO,1.31,TAU-2.62)
	loft([Vector4(.443,.093,.436,0),Vector4(.44,.26,.468,.04),
		Vector4(.317,.422,.351,0),Vector4(0.,.48,0.,0.)],trim,FUR,14)
	for s:float in [-1.,1.]:
		var tip:=Vector3(.36*s,.627,-.141)
		tube([Vector3(s*.212,.318,0.),tip],[.161,.004],trim,FUR,5)
		plate([Vector3(.15*s,.371,.114),Vector3(.371*s,.297,.071),tip],
			Vector3(.286*s,.411,.077),Color("664639"),FUR)
		for j in 4:
			var p:=Vector3(.31*s,.215,.179-.135*j)
			tube([p,p+Vector3(.059*s,-.126,0.),p+Vector3(.16*s,-.43,.017)],
				[.145,.136,.003],trim.darkened(.047*j),FUR,5,.24)
		stud(Vector3(.147*s,.272,.474),.039,BLACK,STONE)
	tube([Vector3(0.,.295,.374),Vector3(0.,.238,.557),Vector3(0.,.197,.587)],
		[.179,.122,.058],trim,FUR,7)
	stud(Vector3(0.,.232,.584),.083,BLACK,STONE)
