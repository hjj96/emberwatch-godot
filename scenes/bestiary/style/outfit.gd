@tool
extends RefCounted
## Broad panels, a single fastener, clean space around the weapon. The
## original drum, drill, horn, cooking pot and rope all keep their pivots.
const Carving = preload("res://scenes/bestiary/style/carving.gd")
const BRASS := Color("da9647")
const SILVER := Color("a6c5c6")
const IRON := Color("435167")
const FROST := Color("78cee2")
const WINE := Color("832f45")
const RUSSET := Color("a93632")
const HIDE := Color("6c3926")
const PINE := Color("286154")
const BLUE := Color("315575")
const LINEN := Color("ffdca0")
const DYED := {
	"01-drummer": Color("36545d"), "02-horn": Color("7d3540"),
	"03-sapper": IRON, "04-trapper": Color("628543"),
	"05-cook": Color("7c9a9d"), "06-climber": BLUE, "07-ironmaw": Color("403451"),
	"10-troll": Color("39606b"),
}

static func _tunic(id: String, cut: Carving) -> void:
	for part in cut.pieces:
		if part.cut: continue
		var p := part.center()
		var size := part.box.size
		if part.joint==&"Body":
			if size.y>.69 and size.x>1.:
				cut.tint(part,DYED[id],.53 if id=="07-ironmaw" else 0.)
			elif p.y<.605 and size.y>.39 and size.z>.69:
				cut.tint(part,DYED[id].darkened(.32))
			elif id=="05-cook" and p.z<-.485 and size.x>.6:
				cut.tint(part,Color("824031"))
			elif id=="10-troll" and size.x>1.27:
				cut.tint(part,HIDE)
		if String(part.joint).begins_with("Gaze"):
			cut.tint(part,Color("382934"))
			if id!="10-troll":
				cut.fit(part,Vector3(1.11,1.04,1.),Vector3(0.,-.012,-.044))
		if part.joint==&"Helmet":
			if size.x>.7 or (size.y<.11 and size.x>.49): cut.tint(part,Color("4a4b67"),.68)
			elif size.z>.68: cut.tint(part,Color("856881"),.49)

static func _scarf(cut: Carving, col: Color) -> void:
	cut.panel(&"Body",[Vector3(-.351,1.228,-.347),Vector3(.357,1.225,-.332),
		Vector3(.095,.885,-.596)],Vector3(.022,1.125,-.572),col)

static func _raiders(id: String, cut: Carving) -> void:
	_tunic(id,cut)
	var chest := Vector3(0.,.801,0.)
	var jacket := Vector3(.576,.579,.576)
	match id:
		"01-drummer":
			cut.band(&"Body",Vector3(0.,1.203,0.),Vector3(.406,.065,.406),RUSSET)
		"03-sapper":
			cut.sash(&"Body",chest,jacket,Color("bd652c"))
		"04-trapper":
			cut.sash(&"Body",chest,jacket,HIDE,-1.)
			cut.band(&"HeadA",Vector3(0.,1.864,-.043),Vector3(.364,.042,.352),HIDE)
			cut.panel(&"HeadA",[Vector3(-.182,1.811,-.335),Vector3(-.429,2.14,-.202),
				Vector3(-.242,2.027,-.305)],Vector3(-.278,1.972,-.326),Color("e6a041"))
		"05-cook":
			cut.band(&"HeadA",Vector3(.044,1.743,-.053),Vector3(.316,.051,.316),RUSSET)
			cut.badge(&"Body",Vector3(0.,.911,-.604),.088,.076,LINEN,.0)
		"06-climber":
			_scarf(cut,Color("98354b"))
			cut.badge(&"Body",Vector3(-.22,1.173,-.468),.065,.086,SILVER)
		"07-ironmaw":
			cut.band(&"Body",Vector3(0.,1.165,0.),Vector3(.431,.067,.4),IRON,.65)
		"10-troll":
			cut.sash(&"Body",chest,Vector3(.719,.58,.719),HIDE,-1.)
			cut.badge(&"Body",Vector3(-.22,.975,-.643),.105,.118,BRASS)

static func apply(id: String, cut: Carving) -> void:
	if DYED.has(id): _raiders(id,cut)
	match id:
		"08-reaver":
			for part in cut.pieces:
				if String(part.joint).begins_with("Elbow") or (String(part.joint).begins_with("Shoulder") and part.box.size.x>.32): part.cut = true
				elif part.joint==&"Abdomen": cut.tint(part,PINE)
				elif part.joint==&"Head" and part.box.size.z>.48:
					cut.tint(part,Color("b1c84d"))
		"09-abyss":
			for part in cut.pieces:
				if part.joint==&"Brow":
					cut.fit(part,Vector3(1.,.85,.968),Vector3(0.,.045,.011))
					cut.tint(part,Color("ac4775"))
		"11-stinger":
			for part in cut.pieces:
				if part.joint==&"Carapace": cut.tint(part,Color("473451"))
				if part.joint==&"Amethyst": cut.tint(part,Color("b36cfa"),.36)
			cut.panel(&"Carapace",[Vector3(0.,.94,-.327),Vector3(-.27,.932,.135),
				Vector3(0.,.89,.562),Vector3(.27,.932,.135)],Vector3(0.,1.005,.147),
				Color("805998"),Vector3.UP)
		"12-hexer":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>1.5:
					cut.tint(part,Color("8750b6"),.285)
				if String(part.joint).begins_with("Dagger") and part.box.size.y>.39:
					cut.tint(part,Color("eea2ff"),.33)
		"13-stump":
			cut.band(&"Trunk",Vector3(0.,1.297,0.),Vector3(.455,.039,.494),Color("63873c"))
		"14-toad":
			for part in cut.pieces:
				if part.joint==&"Toad" and part.center().y>1.35 and part.center().z<-.5:
					cut.fit(part,Vector3(.957,.725,.701),Vector3(0.,.05,.026))
		"15-cap":
			for part in cut.pieces:
				if String(part.joint).begins_with("Shoe"): cut.tint(part,Color("dab478"))

		"16-snail":
			cut.band(&"Citadel",Vector3(0.,1.271,.17),Vector3(.457,.05,.463),BRASS,.53)
		"17-serpent":
			cut.band(&"Neck",Vector3(0.,1.158,-.085),Vector3(.257,.056,.313),BRASS,.42)
		"18-briar":
			for part in cut.pieces:
				if String(part.joint).begins_with("Petal"): cut.tint(part,Color("be385d"))
				if String(part.joint).begins_with("Thorns") and part.box.size.x>.18:
					cut.tint(part,PINE)
		"19-hornet":
			for part in cut.pieces:
				if String(part.joint).begins_with("Scythe") and part.box.size.x>.4:
					cut.tint(part,SILVER,.74)
				if String(part.joint).begins_with("Hindwing"): cut.tint(part,Color("64aebe"))
		"20-gargoyle":
			for part in cut.pieces:
				if part.joint==&"Block" and part.box.size.x<.3:
					cut.fit(part,Vector3(1.256,1.165,1.1),Vector3(0.,0.,-.022))
					cut.tint(part,Color("e24230"),.32)
		"21-wyvern":
			for part in cut.pieces:
				if part.joint==&"Neck" and part.box.size.y<.39:
					cut.tint(part,Color("8c3522"))
				if String(part.joint).begins_with("Wing") and part.box.size.z<.1:
					cut.tint(part,Color("efae5c"))
		"22-moth":
			for part in cut.pieces:
				var upper := String(part.joint).begins_with("Ocellus")
				if upper and part.box.size.x>.778 and part.box.size.x<1.:
					cut.tint(part,Color("8f4271"))
				if String(part.joint).begins_with("Train") and part.box.size.x<.37:
					cut.tint(part,Color("eeb269"))
		"23-ray":
			for part in cut.pieces:
				if part.joint==&"Bolt": cut.tint(part,Color("ffb83c"),.21)
				if String(part.joint).begins_with("Tip") and part.box.size.y>.31:
					cut.tint(part,Color("367580"))
		"24-bomber":
			for part in cut.pieces:
				if part.joint==&"Envelope" and part.box.size.x>1.:
					cut.tint(part,IRON,.61)
				if part.joint==&"Payload" and part.box.size.x>.3:
					cut.tint(part,Color("393744"),.53)
		"25-wraith":
			cut.band(&"Mantle",Vector3(0.,.99,0.),Vector3(.368,.047,.35),Color("348992"))
			for part in cut.pieces:
				if part.joint==&"Mantle" and part.center().z<-.39:
					cut.tint(part,BRASS,.42)
		"26-mimic":
			for part in cut.pieces:
				if part.joint==&"Chest" and part.box.size.x>1.4:
					cut.tint(part,HIDE)
				if part.joint==&"Arch" and part.box.size.x>1.16:
					cut.tint(part,Color("86412b"))
		"27-reaper":
			for part in cut.pieces:
				if part.joint==&"TatteredHem": cut.tint(part,Color("74344f"))
				if part.joint==&"Spine" and part.center().y>1.04 and part.box.size.x>.68:
					cut.tint(part,Color("953b41"))
		"28-bell":
			for part in cut.pieces:
				if part.joint==&"Belfry" and part.center().y>1.7: cut.tint(part,IRON,.52)
				elif part.joint==&"Belfry" and part.box.size.x<.15 and part.box.size.y<.15: part.cut = true
		"29-ram":
			for part in cut.pieces:
				if part.joint==&"Ram" and part.box.size.z>1.:
					cut.tint(part,Color("994426"),.391)
				if part.joint==&"Axles" and part.box.size.z>1.: cut.tint(part,HIDE)
		"30-kiln":
			for part in cut.pieces:
				if part.joint==&"Grate": cut.tint(part,IRON,.42)
				if String(part.joint).begins_with("Chimney") and part.box.size.y>.2:
					cut.tint(part,IRON,.59)
		"31-mummy":
			for part in cut.pieces:
				if part.joint==&"Head" and part.box.size.x>.812 and part.center().y>1.42:
					cut.tint(part,Color("d9b685"))
				if part.joint==&"Body" and part.box.size.z>1.04 and part.center().y<.737:
					cut.tint(part,Color("d1aa79"))
		"32-banshee":
			for part in cut.pieces:
				if String(part.joint).begins_with("Wisp"):
					cut.tint(part,Color("9fcddd") if part.center().y<1.46 else Color("c2dfe5"))
				elif part.joint==&"Tail": cut.tint(part,Color("56aea1"))
		"33-draugr":
			for part in cut.pieces:
				if part.joint==&"Roundshield" and part.box.size.x>.85: cut.tint(part,SILVER,.64)
			cut.panel(&"Roundshield",[Vector3(-.879,1.147,-.475),Vector3(-.782,1.19,-.475),
				Vector3(-.459,.506,-.475),Vector3(-.544,.481,-.475)],
				Vector3(-.662,.841,-.485),LINEN)
		"34-skull":
			for part in cut.pieces:
				if String(part.joint).begins_with("Balefire"):
					cut.tint(part,Color("a7ea74") if part.joint==&"Balefire0" else Color("58bd7d"))
				if part.joint==&"Head" and part.center().y>1.39 and part.box.size.x>.91:
					cut.tint(part,Color("328160"))
		"35-casket":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>1.45 and part.box.size.z>.4:
					cut.tint(part,Color("432f38"))
				if part.joint==&"Head" and part.box.size.x>.96:
					cut.fit(part,Vector3(1.,.809,.86),Vector3(0.,.008,0.))
				if part.joint==&"Body" and part.box.size.x>1. and part.box.size.y<.34:
					cut.fit(part,Vector3(1.,.91,1.),Vector3(0.,-.013,0.))
				if part.joint==&"Lock" and part.box.size.x>.26: cut.tint(part,BRASS,.51)
		"36-vampire":
			for part in cut.pieces:
				if part.joint==&"Body":
					if part.box.size.x>.88: cut.tint(part,Color("462944"))
					elif part.center().y<.94 and part.box.size.x<.14: part.cut = true
				if String(part.joint).begins_with("Mantle") and part.box.size.z<.05:
					cut.tint(part,Color("ac1f39"))
		"37-glacier":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>1. and part.center().y<1.:
					cut.tint(part,Color("89b5d4"))
				if part.joint==&"IceHook" and part.box.size.z<.15:
					cut.tint(part,FROST,.3)
			cut.badge(&"Body",Vector3(0.,.887,-.48),.124,.203,Color("d4f7ff"),.33)
		"38-magma":
			for part in cut.pieces:
				if String(part.joint).begins_with("Hand") and part.box.position.y>.1:
					cut.tint(part,Color("a34830"))
				if String(part.joint).begins_with("Shoulder"):
					cut.tint(part,Color("503749"))
		"39-oak":
			cut.band(&"Head",Vector3(0.,1.745,-.05),Vector3(.292,.078,.292),HIDE)
			cut.badge(&"Head",Vector3(0.,1.747,-.349),.061,.071,BRASS)
		"40-sand":
			for part in cut.pieces:
				if part.joint==&"Whorl1" or part.joint==&"Whorl3": cut.tint(part,Color("d79147"))
				if String(part.joint).begins_with("Hand") and part.box.size.x<.253:
					cut.tint(part,Color("a86034"),.46)
		"41-copper":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>.929: cut.tint(part,Color("b66138"),.364)
				if String(part.joint).begins_with("Glove"): cut.tint(part,Color("bd4a2d"),.475)
		"42-church":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>.94: cut.tint(part,Color("667189"))
				if String(part.joint).begins_with("Pennon") and part.box.size.x>.22:
					cut.tint(part,RUSSET)
		"43-pyro":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>.806: cut.tint(part,Color("772431"))
				if part.joint==&"Beard0": cut.tint(part,Color("fdbe4e"))
		"44-frost":
			for part in cut.pieces:
				if part.joint==&"Head" and part.box.size.x>.90: cut.tint(part,Color("bcd6e2"))
				if String(part.joint).begins_with("Braid") and part.center().y>1.:
					cut.tint(part,Color("cee9e9"))
				if part.joint==&"Spearhead": cut.tint(part,FROST,.256)
		"45-necro":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>.874: cut.tint(part,Color("45284d"))
				if part.joint==&"Head" and part.box.size.x>.829 and part.box.size.z<.325:
					cut.tint(part,Color("7e4266"))
		"46-storm":
			for part in cut.pieces:
				if part.joint==&"Thundercloud": cut.tint(part,Color("536280"))
				if part.joint==&"Body" and part.box.size.y>.769: cut.tint(part,Color("2d4876"))
				if String(part.joint).begins_with("Bolt"): cut.tint(part,Color("ffd068"),.31)
		"47-plague":
			# The original wide brim hid both lenses when viewed from above.
			for part in cut.pieces:
				if part.joint==&"Head" and part.box.size.x>1.3:
					cut.fit(part,Vector3(.854,.974,.696),Vector3(0.,.041,.062))
					cut.tint(part,Color("392e32"))
				if part.joint==&"Body" and part.box.size.y>.816: cut.tint(part,Color("375744"))
		"48-time":
			for part in cut.pieces:
				if part.joint==&"Body" and part.box.size.y>.825: cut.tint(part,Color("553463"))
				if part.joint==&"Head" and part.box.size.x>1.: cut.tint(part,Color("603969"))
		"49-hydra":
			# A warm crest marks the central head even when the necks cross.
			for part in cut.pieces:
				if part.joint==&"Viper1" and part.center().y>1.715:
					cut.tint(part,BRASS,.31)
					cut.fit(part,Vector3(1.18,1.27,1.18),Vector3(0.,.019,0.))
				if part.joint==&"Belly": cut.tint(part,Color("36625c"))
				if String(part.joint).begins_with("Throat") or String(part.joint).begins_with("Neck"):
					# One continuous neck instead of two protruding pale tubes.
					if part.box.size.z<.265: part.cut = true
					else: cut.tint(part,Color("457565"))
			# Short, broad scales follow the curved belly rather than the
			# three moving necks.
			for j in 3:
				var y := .716-j*.079
				var width := .25-.041*j
				var z := -.698+3.46*(y-.574)*(y-.574)
				cut.panel(&"Belly",[Vector3(-width,y,z+.04), Vector3(width,y,z+.04),
					Vector3(0.,y-.117,-.684 if j<2 else -.637)],Vector3(0.,y-.04,z-.052),
					Color("91b787").darkened(j*.123))
		"50-worm":
			for part in cut.pieces:
				if part.joint in [&"Coil1",&"Coil3"]: cut.tint(part,Color("643552"))
				if part.joint==&"Maw" and part.box.size.x>.983 and part.box.size.z<.244:
					cut.tint(part,Color("ac4d72"))
		"51-cyclops":
			for part in cut.pieces:
				if part.joint==&"Warden" and part.box.size.y>.84: cut.tint(part,Color("814337"))
				if part.joint==&"DungeonKey" and part.box.size.x>.223: cut.tint(part,Color("a69476"),.57)
			cut.sash(&"Warden",Vector3(0.,.912,0.),Vector3(.557,.561,.536),Color("422a2c"),-1.)
			cut.badge(&"Warden",Vector3(.0,.681,-.63),.064,.098,Color("503230"))
		"52-slime":
			for part in cut.pieces:
				if String(part.joint).begins_with("Puddle"): cut.tint(part,Color("79af41"))
				if part.joint==&"Gel" and part.box.size.x>1.4: cut.tint(part,Color("9fcf49"))
				if part.joint==&"SwallowedSkull" and part.box.size.z>.18:
					cut.tint(part,Color("ded580"))
		"53-imp":
			for part in cut.pieces:
				if String(part.joint).begins_with("BatWing") and part.box.size.z<.08:
					cut.tint(part,Color("602539"))
				if part.joint==&"Trident" and part.center().y>1.41: cut.tint(part,BRASS,.653)
		"54-gorgon":
			for part in cut.pieces:
				if part.joint==&"Torso" and part.box.size.y>.616: cut.tint(part,PINE)
				if String(part.joint).begins_with("Adder") and part.box.size.x<.19:
					cut.tint(part,Color("47816a"))
		"55-grinder":
			for part in cut.pieces:
				if part.joint==&"CircularSaw": cut.tint(part,Color("8da5b3"),.67)
				if part.joint==&"Mask" and part.box.size.x<.09 and absf(part.center().x)<.1: part.cut = true
		"56-ballista":
			for part in cut.pieces:
				if part.joint==&"Trebuchet" and part.box.size.x>.99: cut.tint(part,Color("863e30"))
				if String(part.joint).begins_with("Spike"): cut.tint(part,IRON,.598)
		"57-cauldron":
			for part in cut.pieces:
				if part.joint==&"Liquid" or String(part.joint).begins_with("Foam"):
					cut.tint(part,Color("a5d448") if part.box.size.x>.195 else Color("def680"))
				if part.joint==&"Brew" and part.center().y>1.2: cut.tint(part,IRON,.57)
		"58-book":
			for part in cut.pieces:
				if String(part.joint).begins_with("Cover") and part.box.size.y>.8 and part.box.size.z<.113:
					cut.tint(part,Color("5a3367"))
				if part.joint==&"Grimoire" and part.box.size.y>.8: cut.tint(part,Color("412446"))
		"59-flail":
			for part in cut.pieces:
				if part.joint==&"MorningStar" and part.box.size.z>.248 and part.box.size.x<.39:
					cut.tint(part,SILVER,.61)
		"60-throne":
			for part in cut.pieces:
				if part.joint==&"Seat" and part.center().y>.477 and part.box.size.x>1.: cut.tint(part,WINE)
				if String(part.joint).begins_with("Armrest") and part.box.size.x>.391 and part.center().z<-.26:
					cut.tint(part,BRASS,.54)
