@tool
extends RefCounted
## Each connected piece carries its own paint frame. Bones move the drawing
## with the costume. No world projection, new UV unwrap or per-piece draws.
const Carving = preload("res://scenes/bestiary/style/carving.gd")
const Shape = preload("res://scenes/bestiary/style/silhouettes.gd")
const Outfit = preload("res://scenes/bestiary/style/outfit.gd")
enum { SKIN, WOOL, LEATHER, IRON, BRASS, OAK, SLATE, IVORY, SCALE, PELT, GLASS, WISP, WING, COAL, FLAME }
const Print = preload("res://scenes/bestiary/style/print.gd").Plate
const FROM_ABOVE := 256
const FROM_SIDE := 512
# Local eyelid colour and secondary pigment. Keep pupil and sclera common.
const SWATCH := {
	"01-drummer": [Color("698550"),Color("f7be58")],
	"02-horn": [Color("65839f"),Color("f1a944")],
	"03-sapper": [Color("a44b43"),Color("ffc561")],
	"04-trapper": [Color("7d934f"),Color("eabd4d")],
	"05-cook": [Color("b58942"),Color("f18a42")],
	"06-climber": [Color("547e69"),Color("70c3c0")],
	"07-ironmaw": [Color("3d2c43"),Color("f0b04c")],
	"08-reaver": [Color("3a553d"),Color("f4c759")],
	"09-abyss": [Color("65293f"),Color("f47269")],
	"10-troll": [Color("567779"),Color("fcb856")],
	"11-stinger": [Color("382b47"),Color("fb716c")],
	"12-hexer": [Color("56307a"),Color("fad37b")],
	"13-stump": [Color("7d4123"),Color("ffad42")],
	"14-toad": [Color("536034"),Color("e7ba4e")],
	"15-cap": [Color("963039"),Color("ffe297")],
	"16-snail": [Color("9c4339"),Color("f69245")],
	"17-serpent": [Color("125356"),Color("f9b839")],
	"18-briar": [Color("922743"),Color("ffad59")],
	"19-hornet": [Color("41313d"),Color("ffbd41")],
	"20-gargoyle": [Color("49516c"),Color("f77044")],
	"21-wyvern": [Color("9a2c2d"),Color("ffa448")],
	"22-moth": [Color("381b37"),Color("f19a48")],
	"23-ray": [Color("1c4158"),Color("8fe5da")],
	"24-bomber": [Color("862738"),Color("f6a340")],
	"25-wraith": [Color("1c324b"),Color("7af3ce")],
	"26-mimic": [Color("70361f"),Color("f6b652")],
	"27-reaper": [Color("855f44"),Color("f7b163")],
	"28-bell": [Color("a56129"),Color("6bdec6")],
	"29-ram": [Color("384056"),Color("ecb342")],
	"30-kiln": [Color("973e28"),Color("ff9028")],
	"31-mummy": [Color("936640"),Color("39a69a")],
	"32-banshee": [Color("457e70"),Color("c3fff7")],
	"33-draugr": [Color("374c5b"),Color("f2ba66")],
	"34-skull": [Color("846448"),Color("84e483")],
	"35-casket": [Color("3d222d"),Color("f4ad48")],
	"36-vampire": [Color("ab8082"),Color("f0525e")],
	"37-glacier": [Color("5185ab"),Color("d8fffd")],
	"38-magma": [Color("512b37"),Color("ff7823")],
	"39-oak": [Color("85411f"),Color("f3aa49")],
	"40-sand": [Color("bc7d39"),Color("ffdf82")],
	"41-copper": [Color("99492e"),Color("61c8b3")],
	"42-church": [Color("53586f"),Color("e0ac54")],
	"43-pyro": [Color("b45035"),Color("ffab33")],
	"44-frost": [Color("678ba7"),Color("91effc")],
	"45-necro": [Color("452438"),Color("b7ea81")],
	"46-storm": [Color("c78b4b"),Color("ffda54")],
	"47-plague": [Color("3e302c"),Color("b9e84f")],
	"48-time": [Color("99583f"),Color("ffca5c")],
	"49-hydra": [Color("2d504d"),Color("f9c448")],
	"50-worm": [Color("832d4c"),Color("e69b8a")],
	"51-cyclops": [Color("af513c"),Color("e59c4c")],
	"52-slime": [Color("608e30"),Color("fbfc79")],
	"53-imp": [Color("9e2d2d"),Color("ff933f")],
	"54-gorgon": [Color("62884a"),Color("ffcd61")],
	"55-grinder": [Color("7a2c2f"),Color("f5c46e")],
	"56-ballista": [Color("6e3529"),Color("eabb5a")],
	"57-cauldron": [Color("3e293d"),Color("a8ed54")],
	"58-book": [Color("4b244e"),Color("ffcc66")],
	"59-flail": [Color("3b465c"),Color("f38a4a")],
	"60-throne": [Color("7a1c36"),Color("f5bd5a")],
	"B01-gorr": [Color("708241"),Color("ff6334")],
	"B02-matriarch": [Color("452238"),Color("ff4360")],
	"B03-lich": [Color("755541"),Color("62efc6")],
	"B04-crab": [Color("394663"),Color("fbb649")],
	"B05-elder": [Color("733823"),Color("ffbb38")],
	"B06-eclipse": [Color("56203f"),Color("ffc157")],
	"B07-kraken": [Color("14575f"),Color("69f6d5")],
	"B08-minotaur": [Color("682e28"),Color("f7b244")],
	"B09-glacier": [Color("416491"),Color("a0f9ff")],
	"B10-dragon": [Color("442334"),Color("ff8422")],
}

static func apply(id: String, cut: Carving, mat: ShaderMaterial) -> void:
	var pair: Array = SWATCH[id]
	mat.set_shader_parameter(&"eyelid",pair[0])
	mat.set_shader_parameter(&"accent",pair[1])
	cut.grain.resize(4*cut.points.size())
	for piece in cut.pieces:
		if piece.cut: continue
		var code := _finish(id,piece,cut.marks[piece.indices[0]])
		_map(cut,piece,code)
	for piece in cut.extras:
		var metal := cut.marks[piece.indices[0]].y
		var kind := LEATHER if piece.joint==&"Sash" else WOOL
		if id=="11-stinger" and piece.joint==&"Panel":
			_map(cut,piece,Vector2i(SCALE,Print.STINGER|FROM_ABOVE))
			continue
		if metal>.2: kind = IRON if cut.colours[piece.indices[0]].b>.587 else BRASS
		_map(cut,piece,Vector2i(kind,0))

static func _map(cut: Carving, piece: Carving.Piece, code: Vector2i) -> void:
	var half_size := piece.box.size.max(Vector3.ONE*.0001)*.5
	var mid := piece.center()
	var scale := Vector3(-1.,1.,-1.)/half_size
	if piece.brow!=0.: scale.x = -signf(piece.brow)/half_size.x
	elif mid.x<-.04 and absf(mid.x)>half_size.x*.73: scale.x *= -1.
	for i in piece.indices:
		var p := (cut.points[i]-mid)*scale
		if code.y & FROM_ABOVE: p = Vector3(p.x,-p.z,p.y)
		elif code.y & FROM_SIDE: p = Vector3(p.z,p.y,p.x)
		if absf(p.z)<.001 and half_size[Vector3.AXIS_Z]<.00011 and code.y<256: p.z = 1.
		var offset := i*4
		cut.grain[offset] = clampi(roundi(127.5+p.x*127.5),0,255)
		cut.grain[offset+1] = clampi(roundi(127.5+p.y*127.5),0,255)
		cut.grain[offset+2] = clampi(roundi(127.5+p.z*127.5),0,255)
		cut.grain[offset+3] = Carving.Eyes.TRACK_BASE+piece.track if piece.track>0 else code.y & 255
		cut.colours[i].a = 1.
		if cut.marks[i].x>=0.:
			cut.marks[i].y = float(code.x)
			cut.marks[i].x += piece.brow

# Helpers refer to the unscaled rest poses of the original models. Select
# the largest planes only. Teeth, handles, pupils and trim need clear space.
static func _finish(id: String, piece: Carving.Piece, mark: Vector2) -> Vector2i:
	if mark.x<-.5: return Vector2i(LEATHER,Print.TURN_SHOE)
	var bone := String(piece.joint)
	var span := piece.box.size
	var c := piece.center()
	if Outfit.DYED.has(id): return _raider(id,bone,c,span)
	if id.begins_with("B"): return _chief(id,bone,c,span)
	if id<"25": return _wild(id,bone,c,span)
	if id<"43": return _bound(id,bone,c,span)
	return _cursed(id,bone,c,span)

static func _raider(id: String, bone: String, c: Vector3, s: Vector3) -> Vector2i:
	if bone=="Body":
		if s.y>.67:
			if id=="07-ironmaw": return Vector2i(IRON,Print.MAIL)
			return Vector2i(WOOL,Print.TWINS if id=="10-troll" else Print.HEM)
		if s.x>1. and s.y>.21:
			if id=="02-horn": return Vector2i(WOOL,Print.CLARION)
			if id=="06-climber": return Vector2i(WOOL,Print.ASCENT)
		if id=="05-cook" and c.z<-.4 and s.x>.68:
			return Vector2i(LEATHER,Print.APRON)
		if c.y<.605 and s.y>.39: return Vector2i(WOOL,0)
		if c.z<-.52 and s.x<.34: return Vector2i(BRASS,Print.FLUTED)
		return Vector2i(LEATHER,0)
	if bone.begins_with("Head"):
		if s.y>.55 and s.x<.73: return Vector2i(SKIN,Print.CHEEK)
		if id=="03-sapper" and s.x>.89: return Vector2i(IRON,Print.SAPPER)
		if id=="04-trapper" and s.x>.65: return Vector2i(WOOL,Print.NET)
		if id=="06-climber" and s.x>.71: return Vector2i(WOOL,Print.HEM)
		if s.x>.49: return Vector2i(WOOL,0)
	if bone=="Helmet": return Vector2i(IRON,Print.JAW if s.y>.69 else 0)
	if bone=="Drum":
		if s.x>.62 and s.y<.05: return Vector2i(IVORY,Print.DRUM|FROM_ABOVE)
		return Vector2i(LEATHER,0)
	if bone=="Auger" or bone=="Cauldron": return Vector2i(IRON,Print.TARNISH)
	if bone.begins_with("Gauntlet"): return Vector2i(IRON,Print.FIST)
	if bone.begins_with("Grip"):
		if s.y>.46:
			if id=="02-horn": return Vector2i(IVORY,Print.FLUTED)
			return Vector2i(OAK,Print.BARK if s.x>.31 else 0)
		if s.x>.26 and s.y>.24: return Vector2i(SKIN,Print.FIST)
	if bone.begins_with("Gaze"): return Vector2i(PELT,0)
	return Vector2i(SKIN,0)

static func _wild(id: String, bone: String, c: Vector3, s: Vector3) -> Vector2i:
	match id:
		"08-reaver":
			if bone.begins_with("Scythe"): return Vector2i(IVORY,Print.MANTIS)
			if bone=="Abdomen" or bone=="Thorax": return Vector2i(SCALE,Print.MAIL|FROM_ABOVE)
			if bone=="Neck": return Vector2i(SCALE,Print.MAIL)
			return Vector2i(SCALE,0)
		"09-abyss":
			if bone=="Body" and s.x>1.: return Vector2i(SKIN,Print.ABYSS)
			if bone=="Brow": return Vector2i(SCALE,Print.FLUTED)
		"11-stinger":
			if bone=="Amethyst": return Vector2i(GLASS,Print.ICE)
			if bone=="Carapace": return Vector2i(SCALE,Print.FLUTED|FROM_SIDE)
			if bone.begins_with("Dactyl"): return Vector2i(SCALE,Print.FLUTED)
			return Vector2i(SCALE,0)
		"12-hexer":
			if bone=="Body" and s.y>1.5: return Vector2i(GLASS,Print.PRISM)
			if bone.begins_with("Dagger") and s.y>.39: return Vector2i(GLASS,Print.ICE)
			if bone=="Diadem": return Vector2i(BRASS,Print.FLUTED)
		"13-stump":
			if bone=="Trunk" and s.y>.8: return Vector2i(OAK,Print.STUMP)
			if bone.begins_with("Fist") and s.y>.32: return Vector2i(OAK,Print.BARK)
			if bone.begins_with("Roots"): return Vector2i(OAK,0)
			if c.y>1.3 and s.y<.03: return Vector2i(IVORY,0)
		"14-toad":
			if bone=="Toad" and (s.x>1.6 or (absf(c.x)>.7 and s.x>.45)):
				return Vector2i(SKIN,Print.BOG|FROM_ABOVE)
			if bone=="Chin" and s.x>1.3: return Vector2i(SKIN,Print.CHEEK)
		"15-cap":
			if bone=="CapHinge" and s.y>.78: return Vector2i(SKIN,Print.CAP)
			if bone=="Stem" and s.y>.58: return Vector2i(IVORY,Print.LOCKS)
			if bone.begins_with("Shoe"): return Vector2i(IVORY,0)
		"16-snail":
			if bone=="Citadel":
				if s.y>1.: return Vector2i(SLATE,Print.TURRET)
				if s.x>.75: return Vector2i(IRON,Print.FLUTED)
				return Vector2i(SLATE,Print.FAULT|FROM_SIDE if s.z>.7 else 0)
			if bone=="Fangs" and s.x>.95: return Vector2i(SKIN,Print.CHEEK)
			if bone=="Mantle" and s.x>1.: return Vector2i(SKIN,Print.SWELL|FROM_SIDE)
		"17-serpent":
			if bone=="Throat" and s.y>.84 and s.x<.49: return Vector2i(SCALE,Print.SERPENT)
			if bone=="Coil" or bone=="Hook": return Vector2i(SCALE,Print.MAIL|FROM_SIDE)
			if bone=="Crest" and s.x>.72: return Vector2i(SCALE,Print.CHEEK)
			if bone=="Neck": return Vector2i(SCALE,Print.MAIL)
		"18-briar":
			if bone.begins_with("Petal"): return Vector2i(WING,Print.BRIAR)
			if bone=="Bloom" and s.x>.72: return Vector2i(WING,Print.SWELL)
		"19-hornet":
			if bone.begins_with("Wing") or bone.begins_with("Hindwing"):
				return Vector2i(WING,Print.BEE)
			if bone=="Helmet" and s.x>.68: return Vector2i(IRON,Print.FLUTED)
			if bone.begins_with("Scythe"): return Vector2i(IRON,0)
			return Vector2i(SCALE,0)
		"20-gargoyle":
			if bone=="Block" and s.x>1.: return Vector2i(SLATE,Print.GARGOYLE)
			if bone=="Block" and s.x<.3: return Vector2i(GLASS,0)
			if bone.begins_with("Wing") and s.x>.68 and s.z<.1: return Vector2i(WING,Print.MEMBRANE)
			if bone.begins_with("Claw") and s.y>.45: return Vector2i(SLATE,Print.FAULT)
			return Vector2i(SLATE,0)
		"21-wyvern":
			if bone.begins_with("Wing") and s.x>.9 and s.z<.1: return Vector2i(WING,Print.WYVERN)
			if bone=="Drake" and s.x>.66: return Vector2i(SCALE,Print.MAIL|FROM_SIDE)
			if bone=="Crown" and s.x>.59: return Vector2i(SCALE,Print.CHEEK)
			if bone=="Neck" and s.x<.4 and s.y>.74: return Vector2i(IVORY,Print.MAIL)
		"22-moth":
			if bone.begins_with("Ocellus") and s.x>1.: return Vector2i(WING,Print.MOTH)
			if bone.begins_with("Train") and s.x>.63: return Vector2i(WING,Print.MEMBRANE)
			if bone=="Abdomen": return Vector2i(PELT,Print.MAIL)
		"23-ray":
			if bone=="Disc" and s.x>1.1: return Vector2i(SCALE,Print.RAY|FROM_ABOVE)
			if bone.begins_with("Fin") and s.x>.76: return Vector2i(WING,Print.SWELL|FROM_ABOVE)
			if bone.begins_with("Tip") and s.y>.63: return Vector2i(SCALE,Print.FLUTED)
			if bone=="Bolt": return Vector2i(WISP,0)
		"24-bomber":
			if bone=="Envelope" and s.x>1.: return Vector2i(IRON,Print.FLUTED)
			if bone=="Envelope" and s.y>1.28: return Vector2i(WOOL,Print.BALLOON)
			if bone=="Payload": return Vector2i(IRON,Print.TARNISH if s.x>.3 else 0)
	return Vector2i(SKIN,0)

static func _bound(id: String, bone: String, c: Vector3, s: Vector3) -> Vector2i:
	match id:
		"25-wraith":
			if bone=="Hood" and s.x>.85: return Vector2i(WOOL,Print.LANTERN if s.y>.71 else Print.SWELL)
			if bone=="Hood": return Vector2i(WOOL,0)
			if bone=="Lantern":
				if s.x>.35 and s.y<.3: return Vector2i(FLAME,0)
				return Vector2i(IRON,0)
			if bone=="Spirit" or bone.begins_with("Hand"): return Vector2i(WISP,Print.SWELL if s.y>.37 else 0)
			if bone=="Mantle" and s.x>.6: return Vector2i(SCALE,Print.MAIL)
			return Vector2i(BRASS,0)
		"26-mimic":
			if bone=="Chest" or bone=="Arch":
				if s.x>1.3 and s.y>.16: return Vector2i(OAK,Print.CHEST)
				if s.z>.78 and s.x<.208: return Vector2i(BRASS,Print.FLUTED)
				return Vector2i(OAK,0)
			if bone=="Lock": return Vector2i(BRASS,Print.TARNISH)
		"27-reaper":
			if bone=="Scythe" and s.x>1.2: return Vector2i(IRON,Print.SHROUD if s.y>.34 else 0)
			if bone=="TatteredHem": return Vector2i(WOOL,Print.HEM)
			if bone=="Skull" and s.x>.58: return Vector2i(IVORY,Print.MARROW)
			if bone=="Spine" and s.x>.73: return Vector2i(WOOL,0)
		"28-bell":
			if bone=="Belfry" and s.y>.85: return Vector2i(BRASS,Print.FLUTED)
			if bone=="Belfry" and s.x>1.18 and s.x<1.38: return Vector2i(IRON,Print.BELL)
			if bone.begins_with("Gauntlet"): return Vector2i(BRASS,Print.FIST)
			return Vector2i(IRON,0)
		"29-ram":
			if bone=="Ram" and s.z>1.: return Vector2i(OAK,Print.RAM|FROM_SIDE)
			if bone=="Head" and s.x>.65: return Vector2i(IRON,Print.FLUTED)
			if bone=="Head" and s.x>.48: return Vector2i(BRASS,0)
			if bone=="Axles": return Vector2i(OAK,0)
			return Vector2i(IRON,0)
		"30-kiln":
			if bone=="Kiln" and s.x>1.: return Vector2i(COAL,Print.KILN)
			if bone.begins_with("Chimney"): return Vector2i(IRON,Print.TARNISH)
			if bone=="Grate": return Vector2i(IRON,Print.FLUTED)
		"31-mummy":
			if bone=="Body" and s.x>.9 and s.y<.59: return Vector2i(WOOL,Print.WRAP)
			if bone=="Head" and s.y>.5: return Vector2i(WOOL,Print.WRAP)
			if bone.begins_with("Hand") or bone.begins_with("Foot"): return Vector2i(WOOL,0)
		"32-banshee":
			if bone=="Tail": return Vector2i(WISP,Print.BANSHEE)
			if bone.begins_with("Wisp"): return Vector2i(WING,Print.LOCKS)
			if bone=="Body": return Vector2i(WISP,Print.SWELL)
			if bone=="Head" and s.x>.69: return Vector2i(SKIN,Print.CHEEK)
		"33-draugr":
			if bone=="Roundshield": return Vector2i(OAK,Print.SHIELD) if s.x>.8 and s.x<.85 else Vector2i(IRON,0)
			if bone=="Head" and s.x>.75: return Vector2i(IRON,Print.FLUTED if s.y>.24 else 0)
			if bone=="Body" and c.y>.81: return Vector2i(WOOL,Print.MAIL)
			if bone=="Body": return Vector2i(LEATHER,0)
		"34-skull":
			if bone=="Head" and s.x>.9:
				return Vector2i(IVORY,Print.SKULL) if s.y>.6 else Vector2i(WISP,0)
			if bone.begins_with("Balefire"): return Vector2i(WISP,Print.BANSHEE)
			return Vector2i(IVORY,0)
		"35-casket":
			if bone=="Body" or bone=="Head":
				if s.y>1.46: return Vector2i(OAK,Print.BARK if s.z>.45 else 0)
				if s.x>.74: return Vector2i(OAK,Print.COFFIN if s.x>.94 else Print.CHEST)
			if bone=="Lock": return Vector2i(BRASS,Print.TARNISH)
		"36-vampire":
			if bone=="Body" and s.x>.93: return Vector2i(WOOL,Print.VAMPIRE)
			if bone=="Head" and (c.y>1.515 or absf(c.x)>.35): return Vector2i(PELT,Print.LOCKS)
			if bone.begins_with("Mantle"): return Vector2i(WING,Print.MEMBRANE)
		"37-glacier":
			if bone=="Body" and s.x>1.: return Vector2i(SLATE,Print.FROZEN)
			if s.y>.69 or bone=="IceHook": return Vector2i(GLASS,Print.ICE)
			return Vector2i(GLASS,0)
		"38-magma":
			if bone=="Body":
				if s.x>1.2 and c.y>.9: return Vector2i(FLAME,0)
				if s.x>1. and c.y>1.1: return Vector2i(COAL,Print.MAGMA|FROM_ABOVE)
				return Vector2i(COAL,Print.MAGMA if s.x>1. else 0)
			if bone.begins_with("Shoulder"): return Vector2i(COAL,Print.FAULT)
			if bone.begins_with("Hand") and s.x>.51: return Vector2i(COAL,Print.MAGMA)
			return Vector2i(SLATE,0)
		"39-oak":
			if bone=="LogHammer" and s.y<.4: return Vector2i(OAK,Print.OAKHEART)
			if bone=="LogHammer" and s.y>.77: return Vector2i(OAK,Print.BARK|FROM_SIDE)
			if bone=="Body" and s.y>1.: return Vector2i(OAK,Print.BARK)
			if bone=="Body" and s.x>.88: return Vector2i(LEATHER,0)
			if bone=="Head" and s.x>.48: return Vector2i(OAK,Print.OAKHEART|FROM_ABOVE)
			return Vector2i(OAK,0)
		"40-sand":
			if bone=="Whorl0": return Vector2i(SLATE,Print.DUNE)
			if bone.begins_with("Whorl"): return Vector2i(SLATE,Print.SWELL)
			if bone=="Head" and s.x>.58: return Vector2i(SLATE,Print.CHEEK)
			if bone.begins_with("Hand") and s.x<.25: return Vector2i(BRASS,0)
		"41-copper":
			if bone=="Body" and s.y>.89: return Vector2i(BRASS,Print.COPPER)
			if bone=="Head" and s.x>.53: return Vector2i(BRASS,Print.FLUTED)
			if bone.begins_with("Glove"): return Vector2i(BRASS,Print.FIST)
			return Vector2i(IRON,0)
		"42-church":
			if bone=="Body" and s.y>.9: return Vector2i(SLATE,Print.BELFRY)
			if bone=="Head" and s.x>1.: return Vector2i(SLATE,Print.TURRET|FROM_ABOVE)
			if bone.begins_with("Hand"): return Vector2i(IRON,Print.FLUTED if s.y>.73 else 0)
			return Vector2i(SLATE,0)
	return Vector2i(SKIN,0)

static func _cursed(id: String, bone: String, c: Vector3, s: Vector3) -> Vector2i:
	match id:
		"43-pyro":
			if bone=="Body" and s.y>.85: return Vector2i(WOOL,Print.FIRE)
			if bone.begins_with("Beard") or (bone=="Head" and s.x>.82): return Vector2i(PELT,Print.LOCKS)
			if bone=="Fireball": return Vector2i(FLAME,0)
			if bone.begins_with("Hand"): return Vector2i(LEATHER,Print.FIST)
		"44-frost":
			if bone=="Body" and s.y>.85: return Vector2i(WOOL,Print.FROST)
			if bone=="Head" and s.x>.85: return Vector2i(PELT,Print.LOCKS)
			if bone.begins_with("Braid"): return Vector2i(PELT,0)
			if bone=="Spearhead": return Vector2i(GLASS,Print.ICE)
			if bone=="Staff": return Vector2i(IRON,0)
		"45-necro":
			if bone=="Body" and s.y>.76: return Vector2i(WOOL,Print.NECRO)
			if bone=="Head" and s.x>.82: return Vector2i(WOOL,Print.HEM)
			if bone=="Crook": return Vector2i(OAK,0)
			if bone.contains("Skull"): return Vector2i(IVORY,Print.MARROW)
		"46-storm":
			if bone=="Body" and s.y>.65: return Vector2i(WOOL,Print.STORM)
			if bone=="Thundercloud": return Vector2i(SLATE,Print.SWELL)
			if bone.begins_with("Bolt"): return Vector2i(FLAME,0)
			if bone=="Head" and s.x<.73 and s.y>.3: return Vector2i(PELT,Print.LOCKS)
		"47-plague":
			if bone=="Body" and s.y>.86: return Vector2i(WOOL,Print.PLAGUE)
			if bone=="Head" and s.x>1.: return Vector2i(LEATHER,Print.SEAM)
			if bone.begins_with("Vial"): return Vector2i(WISP,0) if s.y<.34 else Vector2i(GLASS,0)
		"48-time":
			if bone=="Body" and s.y>.86: return Vector2i(WOOL,Print.HOUR)
			if bone=="Head" and s.x>.87: return Vector2i(WOOL,Print.SWELL)
			if bone=="Hourglass": return Vector2i(GLASS,0) if s.x>.28 and s.y>.22 else Vector2i(BRASS,0)
			if bone=="Staff": return Vector2i(OAK,0)
		"49-hydra":
			if bone=="Belly": return Vector2i(SCALE,Print.HYDRA)
			if bone.begins_with("Viper") and s.x>.46 and s.y>.3: return Vector2i(SCALE,Print.CHEEK)
			if bone.begins_with("Neck") or bone=="HookedTail": return Vector2i(SCALE,Print.MAIL)
			return Vector2i(SCALE,0)
		"50-worm":
			if bone=="Maw" and s.z<.244 and s.x>.98: return Vector2i(SKIN,Print.WORM)
			if bone=="Coil3" or bone=="Coil1": return Vector2i(SKIN,Print.SWELL|FROM_SIDE)
		"51-cyclops":
			if bone=="Warden" and s.y>.89: return Vector2i(LEATHER,Print.WARDEN)
			if bone=="DungeonKey": return Vector2i(IRON,Print.FLUTED)
			if bone=="Cyclops" and s.x>.59: return Vector2i(SKIN,Print.CHEEK)
		"52-slime":
			if bone=="Gel" and s.x>1.4: return Vector2i(SKIN,Print.SLIME)
			if bone=="SwallowedSkull": return Vector2i(IVORY,Print.MARROW if s.x>.38 else 0)
			if bone=="Droplet": return Vector2i(WISP,0)
		"53-imp":
			if bone.begins_with("BatWing") and s.z<.08: return Vector2i(WING,Print.IMP)
			if bone=="Imp" and s.x>.86: return Vector2i(SKIN,Print.CHEEK)
			if bone=="Trident": return Vector2i(BRASS,0)
		"54-gorgon":
			if bone=="Torso" and s.y>.56: return Vector2i(WOOL,Print.GORGON)
			if bone=="Coil": return Vector2i(SCALE,Print.MAIL|FROM_ABOVE)
			if bone=="Serpent": return Vector2i(SCALE,Print.SERPENT if s.x<.49 else 0)
			if bone=="Queen" and s.x>.5: return Vector2i(SKIN,Print.CHEEK)
			if bone.begins_with("Adder"): return Vector2i(SCALE,0)
		"55-grinder":
			if bone=="CircularSaw": return Vector2i(IRON,Print.SAW if s.x>.91 else 0)
			if bone=="Mask" and s.x>.9: return Vector2i(IRON,Print.TARNISH)
			if bone.begins_with("Wheel"): return Vector2i(OAK,Print.OAKHEART|FROM_SIDE)
		"56-ballista":
			if bone=="Trebuchet" and s.x>.96: return Vector2i(OAK,Print.BALLISTA)
			if bone=="Bow": return Vector2i(OAK,Print.CHEST|FROM_ABOVE if s.x>1. else 0)
			if bone.begins_with("Strut") or bone.begins_with("Spike"): return Vector2i(IRON,0)
		"57-cauldron":
			if bone=="Brew" and s.y>.81: return Vector2i(IRON,Print.CAULDRON)
			if bone=="Liquid": return Vector2i(WISP,Print.SLIME|FROM_ABOVE)
			if bone.begins_with("Foam"): return Vector2i(WISP,0)
			return Vector2i(IRON,0)
		"58-book":
			if bone.begins_with("Cover"):
				if s.y>.84: return Vector2i(LEATHER,Print.TOME) if s.z<.112 else Vector2i(IVORY,0)
				return Vector2i(BRASS,0)
			if bone=="Grimoire" and s.y>.81: return Vector2i(LEATHER,Print.SEAM)
		"59-flail":
			if bone=="MorningStar" and s.x>1.14: return Vector2i(IRON,Print.STAR)
			return Vector2i(IRON,0)
		"60-throne":
			if bone=="Throne":
				if s.y>1. and s.z>.08 and s.z<.13: return Vector2i(WOOL,Print.THRONE)
				if s.y>1. and s.z>.13: return Vector2i(OAK,Print.BARK)
				if s.z<.08 and s.x>.88: return Vector2i(BRASS,Print.FLUTED)
			if bone=="Seat" and s.x>1.: return Vector2i(WOOL,Print.HEM) if c.y>.48 else Vector2i(BRASS,0)
			if bone.begins_with("Armrest"): return Vector2i(OAK,0)
	return Vector2i(SKIN,0)

static func _chief(id: String, bone: String, c: Vector3, s: Vector3) -> Vector2i:
	match id:
		"B01-gorr":
			if bone=="Body" and s.x>4.7 and s.y>2.: return Vector2i(SKIN,Print.GORR)
			if bone=="WarCape": return Vector2i(WOOL,Print.HEM)
			if bone=="HeadA" and s.x>2.: return Vector2i(SKIN,Print.CHEEK)
			if bone.begins_with("Grip"):
				if s.y>3.: return Vector2i(OAK,0)
				if s.x>1.3 and s.z>1.1: return Vector2i(SKIN,Print.FIST)
			if bone=="Body" and absf(c.x)>1.75: return Vector2i(IRON,Print.FLUTED if s.x>1.42 else 0)
		"B02-matriarch":
			if bone=="Abdomen": return Vector2i(SCALE,Print.QUEEN if s.x>4.9 else 0)
			if bone=="Thorax": return Vector2i(SCALE,Print.MAIL|FROM_ABOVE)
			if bone=="Heart": return Vector2i(GLASS,Print.ICE)
			if bone.begins_with("Tibia") and s.x<1.: return Vector2i(BRASS,0)
			return Vector2i(SCALE,0)
		"B03-lich":
			if bone.begins_with("Mantle"): return Vector2i(WOOL,Print.LICH)
			if bone=="Head" and s.x>2.: return Vector2i(IVORY,Print.MARROW)
			if bone.begins_with("BoneGuard"): return Vector2i(IVORY,0)
			if bone=="Crown": return Vector2i(BRASS,Print.FLUTED if s.y>.89 else 0)
			if bone=="Body" and s.x>3. and s.y>3.: return Vector2i(WOOL,Print.NECRO)
			if bone=="Staff": return Vector2i(IRON,0)
		"B04-crab":
			if bone=="Bastion":
				if s.x>5. and s.y>2.8: return Vector2i(IRON,Print.BASTION|FROM_ABOVE)
				if s.x>4.4 and s.y<1.6: return Vector2i(BRASS,Print.FLUTED)
			if bone.begins_with("Turret") and s.x>3.76: return Vector2i(IRON,Print.BASTION)
			if bone.begins_with("Pincer") and s.y>2.: return Vector2i(IRON,Print.TARNISH)
			return Vector2i(IRON,0)
		"B05-elder":
			if bone=="AncientOak" and s.y>4.: return Vector2i(OAK,Print.ELDER)
			if bone.begins_with("Roots"): return Vector2i(OAK,Print.BARK)
			if bone.begins_with("LogFist"):
				if s.z<.3 and s.x>.49: return Vector2i(OAK,Print.OAKHEART)
				if s.x>2.39: return Vector2i(PELT,Print.LOCKS)
				return Vector2i(OAK,0)
			if bone.begins_with("Branch") or bone=="Crown":
				return Vector2i(OAK,0) if s.y>.684 else Vector2i(PELT,0)
			if bone=="AncientOak" and s.x>.92 and c.y<3.26: return Vector2i(GLASS,0)
		"B06-eclipse":
			if bone=="Body" and s.x>4.: return Vector2i(WOOL,Print.ECLIPSE)
			if bone=="Halo" and s.x>3.7: return Vector2i(BRASS,Print.FLUTED)
			if bone=="Head" and s.x>2.4 and s.y>1.94:
				return Vector2i(WOOL,Print.SWELL) if s.z>2.3 else Vector2i(BRASS,Print.TARNISH)
			if bone=="Skirt" and s.y>1.: return Vector2i(BRASS,0)
		"B07-kraken":
			if bone=="Maw" and s.y>3.7: return Vector2i(SKIN,Print.KRAKEN)
			if bone=="Maw" and s.x>3.5: return Vector2i(BRASS,Print.BELL)
			if bone.begins_with("Tentacle") and s.y>2.: return Vector2i(SKIN,Print.SWELL)
			if bone=="Mantle": return Vector2i(SCALE,Print.TWINS)
		"B08-minotaur":
			if bone=="Bull":
				if s.y>2.4: return Vector2i(PELT,Print.CHEEK)
				if s.x>1.67: return Vector2i(IVORY,0)
			if bone=="Stampede":
				if s.x>4.4 and s.y>3.7: return Vector2i(PELT,Print.BULL)
				if s.y>2.: return Vector2i(LEATHER,Print.SEAM)
				if s.x>4.4 and s.y>1.: return Vector2i(WOOL,Print.ASCENT)
			if bone=="Labrys": return Vector2i(OAK,0) if s.y>4. else Vector2i(IRON,Print.FLUTED)
			if bone.begins_with("Plate"): return Vector2i(BRASS,0)
		"B09-glacier":
			if bone=="Avalanche":
				if c.y>4.4: return Vector2i(GLASS,Print.ICE if s.x>1.83 else 0)
				return Vector2i(PELT,Print.MAMMOTH|FROM_SIDE)
			if bone=="Mammoth":
				if s.x>2.8: return Vector2i(PELT,Print.MAMMOTH if s.y>2. else Print.LOCKS)
				if s.x>1.6: return Vector2i(IVORY,0)
			if bone.begins_with("Pillar") and s.y>1.: return Vector2i(PELT,Print.LOCKS)
		"B10-dragon":
			if bone.begins_with("Wing") and s.x>4. and s.z<.47: return Vector2i(WING,Print.DRAGON)
			if bone=="Drake" and s.x>3.5: return Vector2i(SCALE,Print.MAIL|FROM_SIDE)
			if bone=="Drake" and s.y<1. and c.z<-1.: return Vector2i(COAL,Print.FLUTED)
			if bone=="Crown" and s.y>1.6: return Vector2i(COAL,Print.SERPENT|FROM_ABOVE)
			if bone=="Neck": return Vector2i(SCALE,Print.MAIL)
			return Vector2i(SCALE,0)
	return Vector2i(SKIN,0)
