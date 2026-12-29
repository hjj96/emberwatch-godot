extends "res://scenes/orcs/raider_mesh.gd"
## Built in HeadPivot coordinates. Leave space above the captain's circlet
## for the separate Eclipse Crown, which only appears on the Warlord.

func build(profile:Array) -> ArrayMesh:
	style(profile)
	_tusks()
	panel=ClothPanel.HELM
	match role:
		Role.SCOUT:
			_headband(cloth)
			_crest(4,.292,trim)
		Role.ARCHER:
			_hood(false)
		Role.CUTTER:
			_helm(false)
		Role.BANNER:
			_headband(cloth)
			_knot(BLACK,.396)
		Role.BERSERKER:
			_crest(5,.434,BLACK)
		Role.WOLF:
			_pelt()
		Role.QUARRY:
			_helm(true)
		Role.EMBER:
			_headband(Color("66281f"))
			_knot(Color("ffae46"),.371)
		Role.SEER:
			_hood(true)
			_antlers()
		Role.WINTER:
			_frost_cap()
		Role.CAPTAIN:
			_headband(metal)
			_cheeks()
	return bake()

func _tusks() -> void:
	var boss:=role==Role.CAPTAIN
	var heavy:=role in [Role.BERSERKER,Role.QUARRY,Role.WOLF] or boss
	var size:=1.34 if boss else 1.15 if heavy else .96
	for s:float in [-1.,1.]:
		var root:=Vector3(s*.135,-.283,.468)
		var broken:=s<0 and role in [Role.BERSERKER,Role.CUTTER,Role.EMBER]
		var tip:=Vector3(s*(.19+.016*size),-.263+.165*size,.52)
		var arc:=Vector3(.034*s,.078,.062)*size
		var thick:=.047*size
		var tooth:=[root-AXIS*.034,root,root+arc,tip]
		if broken: tooth[3]=root+arc*1.29
		panel=ClothPanel.TUSK
		tube(tooth,[.51*thick,thick,.60*thick,.34*thick if broken else .001],BONE,IVORY,7)
		# A single earring is the only small piece above the collar.
		if s<0.:
			panel=ClothPanel.EARRING
			detail=1
			hoop(Vector3(-.487,.025,.073),.071,.019,BRASS,.31,TAU-.64,8,Vector3(-.49,0,.87))
			detail=0

func _headband(dye:Color) -> void:
	var finish:=PLATE if role==Role.CAPTAIN else WOOL
	loft([Vector4(.355,.109,.347,0),Vector4(.419,.153,.41,0),
		Vector4(.394,.229,.39,0),Vector4(.285,.308,.315,-.017),
		Vector4(.181,.35,.184,0),Vector4(.0,.385,.0,0)],dye,finish,14)
	if role==Role.CAPTAIN:
		loft([Vector4(.418,.141,.41,0),Vector4(.423,.192,.421,0)],BRASS,PLATE,14)
		stud(Vector3(.0,.209,.416),.099,BRASS,PLATE,FACE,4)
	else:
		var root:=Vector3(.196,.18,-.266)
		for s:float in [-1.,1.]:
			tube([root,root+Vector3(.081*s,-.068,-.207),root+Vector3(.158*s,-.26+.098*s,-.419)],
				[.094,.088,.017],dye,WOOL,5,.96,.46,AXIS)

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
		var col:=hair.lightened(.046*(i%2)).darkened(.1*t)
		tube([root,root+out*.143+finish*.19,tip],[.139,.158,.008],col,FUR,6,.45,.82)

func _knot(hair:Color,height:float) -> void:
	var p:=Vector3(0.,.295,-.085)
	tube([p,p+Vector3(0.,.13,-.023),p+Vector3(.05,height*.91,-.17),
		p+Vector3(.081,height*.63,-.397)],[.116,.101,.163,.012],hair,FUR,8,.78)
	tube([p+AXIS*.072,p+AXIS*.153],[.129,.119],GOLD,PLATE,8)

func _cheeks() -> void:
	for s:float in [-1.,1.]:
		var p:=Vector3(.316*s,.169,.207)
		var rim:=p+Vector3(.081*s,-.14,-.024)
		var tip:=p+Vector3(.019*s,-.39,.079)
		var inner:=p+Vector3(-.052*s,-.278,.139)
		var joint:=p+Vector3(.032*s,-.19,.084)
		plate([p,rim,tip,inner,p+Vector3(-.04*s,-.06,.133)],joint,metal)

func _helm(padded:bool) -> void:
	var dye:=LEATHER if padded else metal
	var finish:=HIDE if padded else PLATE
	loft([Vector4(.381,.136,.37,0),Vector4(.421,.20,.419,-.013),Vector4(.384,.32,.373,-.018),
		Vector4(.264,.43,.251,-.022),Vector4(.073,.49,.077,-.026),Vector4(0.,.5,0.,-.026)],dye,finish,14)
	loft([Vector4(.419,.123,.405,0),Vector4(.431,.157,.424,0),Vector4(.431,.205,.425,0),Vector4(.40,.228,.40,0)],metal if padded else SILVER,PLATE,14)
	if not padded:
		tube([Vector3(.0,.192,.41),Vector3(.0,.388,.339),Vector3(.0,.505,.096),
			Vector3(.0,.481,-.154),Vector3(.0,.31,-.39)],[.056,.065,.077,.066,.049],cloth,PLATE,6)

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
			[.072,.053,.041,.039,.037],cloth.lightened(.22),WOOL,5)
	if magic: stud(Vector3(0.,.329,.46),.101,trim,CRYSTAL,FACE,4)

func _antlers() -> void:
	for s:float in [-1.,1.]:
		var start:=Vector3(s*.277,.288,-.082)
		tube([start,start+Vector3(s*.231,.048,.036),start+Vector3(s*.312,.212,-.04),
			start+Vector3(s*.301,.433,-.19)],[.127,.106,.066,.002],BONE,IVORY,7)

func _frost_cap() -> void:
	loft([Vector4(.41,.14,.4,0),Vector4(.42,.259,.412,0),
			Vector4(.303,.429,.342,-.086),Vector4(.0,.54,.0,-.17)],cloth,WOOL,12)
	loft([Vector4(.424,.146,.414,0),Vector4(.453,.185,.446,0),
			Vector4(.44,.286,.442,-.013),Vector4(.4,.323,.391,-.018)],Color("829ca4"),FUR)
	for s:float in [-1.,1.]:
		tube([Vector3(.228*s,.231,-.101),Vector3(.463*s,.355,-.16),Vector3(.691*s,.571,-.323)],
			[.091,.139,.002],Color("27647c"),CRYSTAL,5)
	tube([Vector3(0.,.267,.32),Vector3(.0,.477,.27),Vector3(0.,.746,.078)],
		[.078,.147,.002],Color("3a9bad"),CRYSTAL,5)

func _pelt() -> void:
	loft([Vector4(.4,-.342,.395,-.03),Vector4(.453,.028,.462,-.04),Vector4(.43,.201,.456,-.019)],trim.darkened(.13),FUR,12,Vector3.ZERO,1.31,TAU-2.62)
	loft([Vector4(.443,.093,.436,0),Vector4(.44,.26,.468,.04),
		Vector4(.317,.422,.351,0),Vector4(0.,.48,0.,0.)],trim,FUR,14)
	for s:float in [-1.,1.]:
		var tip:=Vector3(.36*s,.627,-.141)
		tube([Vector3(s*.212,.318,0.),tip],[.161,.004],trim,FUR,5)
		plate([Vector3(.15*s,.371,.114),Vector3(.371*s,.297,.071),tip],
			Vector3(.286*s,.411,.077),Color("664639"),FUR)
		for j in 2:
			var p:=Vector3(.31*s,.215,.179-.274*j)
			tube([p,p+Vector3(.059*s,-.126,0.),p+Vector3(.122*s,-.43,.017)],
				[.145,.136,.003],trim.darkened(.047*j),FUR,5,.24)
	tube([Vector3(0.,.348,.303),Vector3(0.,.31,.506),Vector3(0.,.262,.586)],
		[.174,.133,.079],trim.darkened(.12),FUR,7)
	tube([Vector3(0.,.277,.545),Vector3(0.,.258,.607),Vector3(0.,.247,.622)],
		[.089,.094,.001],Color("523833"),HIDE,7,0.,.79)
