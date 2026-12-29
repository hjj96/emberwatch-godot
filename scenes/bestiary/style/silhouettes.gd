@tool
extends RefCounted
## Cut at the cuff, not at the grip. All distances refer to the unscaled
## source rig, in metres. Moving pivots, projectile sockets and soles stay
## in their authored positions.
const Carving = preload("res://scenes/bestiary/style/carving.gd")
const SHOES := ["Foot","Boot","Shoe","Hoof"]
const LEATHER := [
	"01-drummer","02-horn","03-sapper","04-trapper","05-cook","06-climber",
	"07-ironmaw","10-troll","26-mimic","27-reaper","33-draugr","36-vampire",
	"43-pyro","44-frost","45-necro","47-plague","48-time","51-cyclops",
	"59-flail","B01-gorr","B03-lich",
]

static func _shoe(name: String) -> bool:
	for prefix: String in SHOES:
		if name.begins_with(prefix): return true
	return false

static func _sole(cut: Carving, part: Carving.Piece) -> void:
	for i in part.indices:
		var t := (cut.points[i].y-part.box.position.y)/part.box.size.y
		cut.marks[i] = Vector2(-1.,t)

static func _foot(id: String, cut: Carving, part: Carving.Piece) -> void:
	var p := part.center()
	if id in ["18-briar","20-gargoyle","30-kiln","57-cauldron"]:
		if part.box.position.y>.055: part.cut = true
	if part.cut: return
	var y := .84
	if id in ["26-mimic","30-kiln","35-casket","37-glacier","38-magma","43-pyro"]: y = .775
	if id in ["36-vampire","44-frost","45-necro","47-plague","48-time","59-flail","B08-minotaur"]: y = .917
	cut.trim(part,Vector3(.953,y,.966),Vector3(p.x,0.,p.z))
	if id in LEATHER and part.box.position.y<.01 and part.box.size.y>.12:
		_sole(cut,part)

static func _lift(cut: Carving, part: Carving.Piece, height: float) -> void:
	cut.trim(part,Vector3(1.,height,1.),part.box.end)

static func shape(id: String, cut: Carving) -> void:
	for part in cut.pieces:
		if part.cut: continue
		var joint := String(part.joint)
		var p := part.center()
		var size := part.box.size
		if _shoe(joint):
			_foot(id,cut,part)
			continue
		match id:
			"01-drummer","02-horn","03-sapper","04-trapper","05-cook","06-climber","07-ironmaw","10-troll":
				if joint=="Body" and p.y<.6 and size.y>.42: _lift(cut,part,.931)
				if joint.begins_with("Gauntlet"):
					cut.grip(part,Vector3(.815,.88,.93))
			"08-reaver","11-stinger","B02-matriarch":
				if joint.begins_with("Coxa"): part.cut = true
				if joint.begins_with("Pincer") and p.z>-.6: part.cut = true
			"09-abyss":
				if joint.begins_with("Claw") and not joint.ends_with("Hook"):
					cut.trim(part,Vector3(.724,.963,.944),Vector3(signf(p.x)*.971,1.,-.24))
			"13-stump":
				if joint.begins_with("Roots"):
					if size.y>.39: part.cut = true
					else: cut.trim(part,Vector3(.94,.755,.92),Vector3(p.x,0.,p.z))
				if joint=="Trunk" and size.y>.9:
					_lift(cut,part,.958)
					cut.fit(part,Vector3(.917,1.,1.))
				if joint.begins_with("Fist"):
					cut.grip(part,Vector3(1.,.877,.835))
			"14-toad":
				if joint.begins_with("Arm") or joint.begins_with("Haunch"): part.cut = true
				if joint.contains("Paw"):
					cut.trim(part,Vector3(.91,.825,.923),Vector3(signf(p.x)*1.21,0.,p.z))
			"15-cap":
				if joint=="Stem" and p.y<.68: _lift(cut,part,.743)
			"18-briar":
				if joint.begins_with("Vine"): part.cut = true
			"19-hornet":
				if joint=="Thorax" and p.y<1.1: cut.fit(part,Vector3(.874,.78,.85))
				if joint.begins_with("Scythe"):
					if p.y>1.2: part.cut = true
					else: cut.trim(part,Vector3(.807,.846,.96),Vector3(signf(p.x)*.798,1.063,-.258))
			"20-gargoyle":
				if joint=="Block" and size.y>1.: _lift(cut,part,.925)
				if joint.begins_with("Claw"):
					if p.y>.76 and p.y<.96: part.cut = true
					elif p.y>=.96: cut.trim(part,Vector3(.78,.76,.9),Vector3(.4*signf(p.x),1.25,0.))
					else: cut.grip(part,Vector3(.846,.861,.9))
			"21-wyvern":
				if joint.begins_with("Hock"):
					if p.y>.677: part.cut = true
					else: cut.fit(part,Vector3(.96,.866,.93),Vector3(0.,-.022,0.))
			"25-wraith","27-reaper":
				if joint.begins_with("Hand") and size.x>.317: part.cut = true
				if joint=="Spine" and p.y<.52: part.cut = true
				elif joint=="Spine" and part.box.position.y<.38: _lift(cut,part,.881)
			"28-bell":
				if joint.begins_with("Gauntlet"):
					cut.grip(part,Vector3(.762,.88,.898))
			"31-mummy","32-banshee","33-draugr","36-vampire","40-sand":
				if joint.begins_with("Hand") and size.y<.46 and size.x<.427:
					if id=="33-draugr":
						cut.trim(part,Vector3(.853,.95,.94),Vector3(signf(p.x)*.785,p.y,p.z))
					else: cut.grip(part,Vector3(.797,.949,.894))
			"35-casket":
				if joint=="Body" and size.y>1.4: _lift(cut,part,.952)
			"37-glacier":
				if joint=="Body" and p.y<1.:
					_lift(cut,part,.924)
					cut.fit(part,Vector3(.923,1.,1.))
				if joint=="IceHook":
					cut.grip(part,Vector3(.574,.626,.708))
				if joint=="Body" and absf(p.x)>.44:
					cut.fit(part,Vector3(.814,.75,.9),Vector3(0.,.068,0.))
			"38-magma":
				if joint=="Body" and p.y<.45: _lift(cut,part,.852)
				if joint.begins_with("Shoulder"):
					if p.y<.9: part.cut = true
					else: cut.fit(part,Vector3(.89,.82,.96),Vector3(0.,.068,0.))
				if joint.begins_with("Hand"):
					cut.grip(part,Vector3(1.,.927,.957))
			"39-oak":
				if joint=="Body" and size.y>.9: _lift(cut,part,.94)
				if joint=="LogHammer":
					cut.grip(part,Vector3(.792,.836,.934))
				if joint=="HandR":
					cut.trim(part,Vector3(.791,.839,.948),Vector3(-.993,.794,-.17))
				if joint.begins_with("Timber"):
					cut.trim(part,Vector3(.82,.704,.85),Vector3(signf(p.x)*.33,1.42,0.))
			"41-copper":
				if joint.begins_with("Spring"):
					cut.trim(part,Vector3(.468,.844,.88),Vector3(signf(p.x)*.36,.89,-.03))
				if joint.begins_with("Glove"):
					cut.grip(part,Vector3(.886,.943,.918))
			"42-church":
				if joint.begins_with("Hand"): cut.grip(part,Vector3(.69,.94,1.))
				if joint=="Body" and absf(p.x)>.367:
					cut.trim(part,Vector3(.857,1.,1.),Vector3(0.,p.y,p.z))
			"43-pyro","44-frost","45-necro","47-plague","48-time":
				if joint=="HandL" or joint=="HandR":
					var dx := .293 if id=="45-necro" and joint=="HandL" else .161 if id=="43-pyro" and joint=="HandL" else 0.
					cut.trim(part,Vector3(.798,.93,.946),Vector3(signf(p.x)*(.83+dx),p.y,p.z))
				if joint.begins_with("Vial"):
					cut.grip(part,Vector3(.804,1.,.924))
				if id=="43-pyro" and joint=="Body" and size.y>.82: _lift(cut,part,.956)
			"49-hydra":
				if joint=="Belly": _lift(cut,part,.785)
				if joint.begins_with("Paw"):
					if p.y>.24: part.cut = true
					else: cut.trim(part,Vector3(.961,.851,.954),Vector3(p.x,0.,p.z))
			"51-cyclops":
				if joint=="Warden" and part.box.position.y<.35:
					_lift(cut,part,.939)
					if size.x>1.: cut.fit(part,Vector3(.885,1.,1.))
				if joint.begins_with("Bangle"):
					cut.trim(part,Vector3(.856,.85,.904),Vector3(1.186*signf(p.x),.967,-.13))
			"53-imp":
				if joint=="Imp" and size.y>.86:
					_lift(cut,part,.94)
					cut.fit(part,Vector3(.88,1.,1.))
				if joint.begins_with("Claw"):
					cut.trim(part,Vector3(.825,.924,.974),Vector3(.748*signf(p.x),.74,-.248))
			"54-gorgon":
				if joint.begins_with("Fist"):
					cut.trim(part,Vector3(.846,.949,.942),Vector3(.703*signf(p.x),.827,-.175))
			"56-ballista":
				if joint.begins_with("Strut") and size.x>.31:
					cut.trim(part,Vector3(.77,.77,.77),Vector3(signf(p.x)*.503,.728,p.z*.788))
			"57-cauldron":
				if joint=="Brew" and size.y>.92: _lift(cut,part,.88)
			"60-throne":
				if joint.begins_with("Armrest"):
					if p.y<.23: cut.trim(part,Vector3(.885,.703,.913),Vector3(signf(p.x)*.65,0.,-.23))
					if size.y>.52: _lift(cut,part,.67)
				elif joint=="Seat" and p.y<.44: _lift(cut,part,.681)
			"B01-gorr":
				if joint=="Body" and p.y<2.31 and size.x>2.: _lift(cut,part,.87)
				if joint=="Body" and p.y>4.5 and absf(p.x)>1.78:
					cut.trim(part,Vector3(.731,.795,.885),Vector3(signf(p.x)*1.52,5.08,0.))
			"B04-crab":
				if joint.begins_with("Hip") and size.x>1.5: part.cut = true
				if joint.begins_with("Forearm") and size.x>1.9: part.cut = true
			"B05-elder":
				if joint.begins_with("Shoulder"): part.cut = true
				if joint.begins_with("Roots"):
					if p.y>1.45: part.cut = true
					else: cut.trim(part,Vector3(.893,.84,.937),Vector3(p.x,0.,p.z))
			"B10-dragon":
				if joint=="Drake" and size.y>3.: _lift(cut,part,.854)
				if joint.begins_with("Talon"):
					if size.x>1.9: part.cut = true
					else: cut.trim(part,Vector3(.933,1.,1.),Vector3(4.09*signf(p.x),3.,-.6))
				if joint.begins_with("Hock"):
					if p.y>1.: part.cut = true
					else: cut.trim(part,Vector3(.95,.83,.94),Vector3(signf(p.x)*1.52,0.,-.59))
