@tool
extends RefCounted
## Follow the existing 159 animated controls. Keep the larger eyes inside
## their original sockets. Give the tiny visor lights room for a pupil.
const Carving = preload("res://scenes/bestiary/style/carving.gd")
const Eyes = preload("res://scenes/bestiary/eye_rig.gd")
const GOLD := Color("e49938")
const ICE := Color("53cbea")
const JADE := Color("67c97c")
const EMBER := Color("ed6142")
const AMETHYST := Color("ce89ee")
const IRIS := {
	"ice": ["23-ray","25-wraith","33-draugr","37-glacier","40-sand","44-frost","B04-crab","B09-glacier"],
	"leaf": ["13-stump","18-briar","39-oak","45-necro","47-plague","52-slime","54-gorgon","57-cauldron","B05-elder"],
	"fire": ["16-snail","20-gargoyle","21-wyvern","27-reaper","31-mummy","32-banshee","34-skull",
		"36-vampire","38-magma","43-pyro","53-imp","B03-lich","B08-minotaur","B10-dragon"],
	"violet": ["09-abyss","11-stinger","12-hexer","22-moth","48-time","58-book","B06-eclipse"],
}
# A single tilted upper lid leaves the pupil visible under helmets,
# shallow ridges and open skulls without adding a second brow mesh.
const LIDS := {
	"07-ironmaw":.26, "08-reaver":.32, "11-stinger":.36, "23-ray":.384, "25-wraith":.52,
	"27-reaper":.51, "31-mummy":.36, "35-casket":.43, "37-glacier":.39,
	"49-hydra":.27, "B02-matriarch":.42, "B06-eclipse":.46,
}
# Half-width, half-height and depth in centimetres, measured in bind space.
const SOCKETS := {
	"07-ironmaw": Vector3(8.7,7.9,5.4), "08-reaver": Vector3(10,9,6.6),
	"11-stinger": Vector3(10.2,9.3,6.3), "25-wraith": Vector3(10.7,10.8,6.2),
	"27-reaper": Vector3(8.1,8.7,4.7), "31-mummy": Vector3(9.4,8.5,5.1),
	"32-banshee": Vector3(6,6.4,3.8), "33-draugr": Vector3(7.7,7.4,4.9),
	"34-skull": Vector3(8.4,9,5.6), "35-casket": Vector3(12.1,10.6,7.2),
	"36-vampire": Vector3(6.6,7.2,4.7), "37-glacier": Vector3(8,7.3,5.3),
	"38-magma": Vector3(9.7,9,6.2), "39-oak": Vector3(6.4,6.4,4.3),
	"40-sand": Vector3(8.6,7.8,5.1), "41-copper": Vector3(6.3,6.1,4.3),
	"42-church": Vector3(9.8,8.8,6.2), "45-necro": Vector3(6.4,6.9,4.6),
	"47-plague": Vector3(9.5,9.9,5.3), "49-hydra": Vector3(8.5,8,5.8),
	"50-worm": Vector3(10.6,9.5,6.5), "54-gorgon": Vector3(3.9,3.7,2.4),
	"55-grinder": Vector3(11.9,10.5,7.4), "56-ballista": Vector3(12.8,11.7,8.5),
	"57-cauldron": Vector3(12.7,11.6,7.8), "B02-matriarch": Vector3(44,40,29),
	"B03-lich": Vector3(24,25,15), "B04-crab": Vector3(56,48,31),
	"B05-elder": Vector3(32,31,21), "B06-eclipse": Vector3(22,21,13),
	"B08-minotaur": Vector3(31,30,19), "B09-glacier": Vector3(34,32,23),
}

static func _colour(id: String) -> Color:
	if id in IRIS.ice: return ICE
	if id in IRIS.leaf: return JADE
	if id in IRIS.fire: return EMBER
	if id in IRIS.violet: return AMETHYST
	return GOLD

static func _globe(id: String, cut: Carving, pivot: Vector3) -> Carving.Piece:
	# Two cyclopes steer the pupil on a different bone from the white.
	for part in cut.pieces:
		if id=="09-abyss" and part.joint==&"Iris": return part
		if part.center().distance_squared_to(pivot)<.0001: return part
	return null

# Oversized brows previously hid the entire pupil from the pitch used
# on Frontier. Find the sculpted piece immediately above this socket, not
# a triangle number. A new exporter may reorder or split the UVs.
const BROWS := {
	"16-snail":"Fangs", "17-serpent":"Crest", "18-briar":"Bloom", "19-hornet":"Helmet", "20-gargoyle":"Visage",
	"21-wyvern":"Crown", "22-moth":"Skull", "23-ray":"Disc", "24-bomber":"Envelope",
	"28-bell":"Belfry", "29-ram":"Head", "30-kiln":"Kiln", "39-oak":"Head", "44-frost":"Head",
	"47-plague":"Head", "49-hydra":"Viper", "50-worm":"Maw",
	"55-grinder":"Mask", "56-ballista":"Trebuchet", "57-cauldron":"Brew",
	"59-flail":"MorningStar", "60-throne":"Throne", "B05-elder":"AncientOak",
	"B07-kraken":"Maw", "B08-minotaur":"Bull", "B09-glacier":"Mammoth", "B10-dragon":"Crown",
}

# The snail strikes with the rim of its visor. Turn each half about
# the strike point so the eye is also visible from the elevated camera.
static func _visor(cut: Carving, part: Carving.Piece) -> void:
	var side := signf(part.center().x)
	var hinge := cut.contact
	hinge.x = side*absf(hinge.x)
	cut.trim(part,Vector3(1.,.876,1.),hinge)
	var yaw := Basis(Vector3.UP,side*.122)
	for i in part.indices:
		cut.points[i] = hinge+yaw*(cut.points[i]-hinge)
		cut.normals[i] = yaw*cut.normals[i]
	part.box = AABB(cut.points[part.indices[0]],Vector3.ZERO)
	for i in part.indices: part.box = part.box.expand(cut.points[i])

# Brow islands that already sit at the correct height. Rigid visors,
# striking surfaces, horns and the main head must never bend with a lid.
const MUSCLES := {
	"01-drummer":"Gaze", "02-horn":"Gaze", "03-sapper":"Gaze", "04-trapper":"Gaze",
	"05-cook":"Gaze", "06-climber":"Gaze", "10-troll":"Gaze", "12-hexer":"Eyebrow",
	"13-stump":"Trunk", "14-toad":"Toad", "15-cap":"CapHinge", "26-mimic":"Arch",
	"32-banshee":"Head", "34-skull":"Head", "36-vampire":"Head", "38-magma":"Head",
	"41-copper":"Head", "43-pyro":"Head", "45-necro":"Head", "46-storm":"Head",
	"48-time":"Head", "52-slime":"Gel", "53-imp":"Imp", "54-gorgon":"Queen",
	"B01-gorr":"Gaze", "B03-lich":"Head", "B06-eclipse":"Head",
}

static func _brow(id: String, cut: Carving, pivot: Vector3, radius: Vector3, side: float, track: int) -> void:
	if side==0. or id in ["16-snail","29-ram","50-worm","56-ballista"]: return
	var name: String = MUSCLES.get(id,BROWS.get(id,""))
	if name.is_empty(): return
	var choice: Carving.Piece
	var best := 2.25
	for part in cut.pieces:
		if part.cut or not String(part.joint).begins_with(name): continue
		var span := part.box.size/radius
		if span.x<1.32 or span.x>3.97 or span.y>2.26 or span.z>2.78: continue
		var gap := (part.center()-pivot)/radius
		if absf(gap.x)>.66 or gap.y<.153 or gap.y>1.664: continue
		var distance := gap.distance_squared_to(Vector3(0.,.86,-.56))
		if distance<best:
			choice = part
			best = distance
	if choice:
		choice.brow = side*minf(radius.y,.29)
		choice.track = track

static func _lift(id: String, cut: Carving, center: Vector3, radius: Vector3) -> void:
	for part in cut.pieces:
		if part.cut or not String(part.joint).begins_with(BROWS[id]): continue
		var distance := (part.center()-center)/radius
		if absf(distance.x)>.66 or absf(distance.z)>1.21 or distance.y<.13 or distance.y>1.41: continue
		if part.box.size.x<radius.x*1.52: continue
		if id=="23-ray":
			# The disc pitches down at impact. Keep the brow behind its
			# striking edge and use the eyelid to shape the scowl.
			cut.fit(part,Vector3(1.,.844,.919),Vector3(0.,-.014,.012))
			cut.tint(part,Color("19394b"))
			continue
		if id=="22-moth":
			cut.fit(part,Vector3(1.19,1.04,1.06),Vector3(0.,.025,-.003))
			cut.tint(part,Color("42233c"))
			continue
		if id=="16-snail":
			_visor(cut,part)
			continue
		if id=="29-ram":
			cut.grip(part,Vector3(.961,.775,.82))
			continue
		if id=="50-worm":
			# The body pitches over the mouth at the tip of the lunge.
			cut.fit(part,Vector3(.961,.912,.95),Vector3(0.,.008,.012))
			continue
		if id in ["55-grinder","56-ballista","57-cauldron","59-flail","60-throne","B05-elder","B08-minotaur"]:
			cut.fit(part,Vector3(.961,.912,.95),Vector3(0.,radius.y*.102,-radius.z*.069))
			continue
		var offset := Vector3(0.,radius.y*(.146 if id=="49-hydra" else .341),radius.z*.205)
		cut.fit(part,Vector3(.961,.812,.76),offset)

static func carve(id: String, cut: Carving) -> bool:
	var rows: Array = Eyes.CATALOGUE.data[id]
	var iris := _colour(id)
	for i in rows.size():
		var key := StringName(Eyes.PREFIX+str(i))
		if not cut.binds.has(key): return false
		var pivot := Eyes._point(rows[i][2])
		var radius: Vector3
		var inward := .105 if i%2==0 else -.105
		if rows.size()==1: inward = 0.
		if rows[i][1]=="turn":
			var globe := _globe(id,cut,pivot)
			if not globe: return false
			globe.cut = true
			radius = globe.box.size*.5
			pivot = globe.center()
		else:
			if not SOCKETS.has(id): return false
			radius = SOCKETS[id]*.01
			if id=="45-necro" and i>=2: radius *= .71
			if id=="B02-matriarch":
				if i%3!=0: radius *= .42
				inward = signf(pivot.x)*.1
		if id=="33-draugr":
			pivot += Vector3(.027*signf(pivot.x),-.003,-.039)
		if id=="35-casket":
			pivot += Vector3(0.,.019,-.05)
		if id=="34-skull":
			pivot.z += .019
		if id=="09-abyss":
			pivot.z -= .02
		if id=="22-moth":
			pivot.z -= .023
			radius *= Vector3(1.35,1.53,1.27)
		if id=="23-ray":
			pivot.z -= .034
			radius *= Vector3(1.09,1.21,1.17)
		if id=="37-glacier":
			pivot += Vector3(.021*signf(pivot.x),.014,-.018)
		var track: int = Eyes.TRACKS[id][i] if Eyes.TRACKS.has(id) else 0
		_brow(id,cut,pivot,radius,signf(inward),track)
		if BROWS.has(id):
			_lift(id,cut,pivot,radius)
			pivot.z -= radius.z*(.418 if id=="16-snail" else .207)
		var lid := Vector2.ZERO
		if LIDS.has(id) and (id!="B02-matriarch" or i%3==0):
			lid = Vector2(.46*signf(inward),LIDS[id])
		cut.eye(cut.binds[key],pivot,radius,iris,inward,lid,track)
	for part in cut.pieces:
		if String(part.joint).begins_with(Eyes.PREFIX): part.cut = true
	return true
