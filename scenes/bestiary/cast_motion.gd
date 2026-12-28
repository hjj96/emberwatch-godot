extends RefCounted
## A separate action, authored in joint-local space. Build once per species,
## starting in a settled Move pose. AnimationPlayer does all runtime sampling.
## Keys are gathering force, suspension, release, recoil and return to rest.
const RELEASE := .70
const LENGTH := 1.10
const TIMES := [0., .28, .55, RELEASE, .80, LENGTH]
const ZERO := Vector3.ZERO
const ONE := Vector3.ONE
const SOCKETS := {
	"08-reaver": [&"Mandible", Vector3(0,-.035,-.27)],
	"09-abyss": [&"Pupil", Vector3(0,0,-.085)],
	"12-hexer": [&"Diadem", Vector3(0,.015,-.47)],
}

var _rig: Skeleton3D
var _clip := Animation.new()
var _path: String

func build(id: String, rig: Skeleton3D, rest: Animation) -> Animation:
	_rig = rig
	_path = String(rest.track_get_path(0)).get_slice(":",0)+":"
	_clip.length = LENGTH
	_clip.resource_name = "Ranged"
	for i in rest.get_track_count():
		var k := _clip.add_track(rest.track_get_type(i))
		_clip.track_set_path(k,rest.track_get_path(i))
		_clip.track_insert_key(k,0.,rest.track_get_key_value(i,0))
	match id:
		"08-reaver": _mantis()
		"09-abyss": _gaze()
		"12-hexer": _crown()
		"17-serpent": _spit()
		"21-wyvern": _breath()
		"23-ray": _discharge()
		"24-bomber": _bomb()
		"34-skull": _balefire()
		"43-pyro": _fireball()
		"44-frost": _icicle()
		"45-necro": _soul()
		"46-storm": _lightning()
		"47-plague": _flask()
		"48-time": _hourglass()
		"49-hydra": _hydra()
		"56-ballista": _bolt()
		"57-cauldron": _boil()
		"58-book": _incantation()
		_: push_error("Missing cast choreography for "+id)
	return _clip

func _keys(bone: String, type: Animation.TrackType, values: Array, times := TIMES) -> void:
	var path := NodePath(_path+bone)
	var k := _clip.find_track(path,type)
	if k < 0:
		var rest := _rig.get_bone_rest(_rig.find_bone(bone))
		k = _clip.add_track(type)
		_clip.track_set_path(k,path)
		match type:
			Animation.TYPE_POSITION_3D: _clip.position_track_insert_key(k,0.,rest.origin)
			Animation.TYPE_ROTATION_3D: _clip.rotation_track_insert_key(k,0.,rest.basis.get_rotation_quaternion())
			Animation.TYPE_SCALE_3D: _clip.scale_track_insert_key(k,0.,rest.basis.get_scale())
	var start: Variant = _clip.track_get_key_value(k,0)
	if type != Animation.TYPE_SCALE_3D:
		_clip.track_set_interpolation_type(k,Animation.INTERPOLATION_CUBIC)
	for i in values.size():
		var v: Vector3 = values[i]
		var t: float = times[i+1]
		match type:
			Animation.TYPE_POSITION_3D: _clip.position_track_insert_key(k,t,start+v)
			Animation.TYPE_ROTATION_3D: _clip.rotation_track_insert_key(k,t,Quaternion.from_euler(v*PI/180.)*start)
			Animation.TYPE_SCALE_3D: _clip.scale_track_insert_key(k,t,start*v)
	_clip.track_insert_key(k,LENGTH,start)

func _turn(bone: String, load_pose: Vector3, hold: Vector3, release: Vector3, recoil: Vector3) -> void:
	_keys(bone,Animation.TYPE_ROTATION_3D,[load_pose,hold,release,recoil])

func _shift(bone: String, load_pose: Vector3, hold: Vector3, release: Vector3, recoil: Vector3) -> void:
	_keys(bone,Animation.TYPE_POSITION_3D,[load_pose,hold,release,recoil])

func _grow(bone: String, load_pose: Vector3, hold: Vector3, release: Vector3, recoil: Vector3) -> void:
	_keys(bone,Animation.TYPE_SCALE_3D,[load_pose,hold,release,recoil])

func _mantis() -> void:
	# Brace on the hind legs. Open the sickles to expose the venom sac.
	_turn("Abdomen",Vector3(14,0,0),Vector3(26,0,0),Vector3(-7,0,0),Vector3(-12,0,0))
	_turn("Neck",Vector3(13,-12,0),Vector3(20,2,0),Vector3(-25,0,0),Vector3(-10,0,0))
	_turn("Head",Vector3(-6,8,8),Vector3(-18,-2,0),Vector3(13,0,0),Vector3(20,0,0))
	_turn("Mandible",ZERO,Vector3(-28,0,0),Vector3(-38,0,0),Vector3(3,0,0))
	for side in [-1,1]:
		_turn("Shoulder"+("L" if side>0 else "R"),Vector3(5,0,18*side),Vector3(10,-26*side,25*side),
			Vector3(30,-18*side,-21*side),Vector3(20,-12*side,-27*side))

func _gaze() -> void:
	# The whole creature focuses into a single contracting pupil.
	_shift("Body",Vector3(0,.19,.04),Vector3(0,.29,.19),Vector3(0,.02,-.18),Vector3(0,.1,.12))
	_turn("Body",Vector3(6,0,14),Vector3(4,0,22),Vector3(-6,0,-4),Vector3(6,0,-9))
	_grow("Iris",ONE*.72,ONE*1.22,ONE*1.35,ONE*.81)
	_grow("Pupil",Vector3(.28,1,1),Vector3(.2,1.15,1),ONE*1.17,ONE*.74)
	for side in [-1,1]:
		_turn("Claw"+("L" if side>0 else "R"),Vector3(0,22*side,27*side),Vector3(0,42*side,36*side),
			Vector3(0,-30*side,-14*side),Vector3(0,-22*side,-24*side))

func _crown() -> void:
	_shift("Body",Vector3(0,-.13,.08),Vector3(0,.22,.05),Vector3(0,.12,-.16),Vector3(0,-.04,0))
	_turn("Diadem",Vector3(16,26,0),Vector3(13,5,0),Vector3(-16,0,0),Vector3(8,-15,0))
	for side in [-1,1]:
		var blade := "DaggerL" if side>0 else "DaggerR"
		_shift(blade,Vector3(.21*side,.54,0),Vector3(-.28*side,.88,-.47),
			Vector3(-.44*side,.53,-.65),Vector3(.14*side,.11,-.3))
		_turn(blade,Vector3(0,39*side,-50*side),Vector3(-11,0,42*side),
			Vector3(-40,0,12*side),Vector3(4,0,-53*side))

func _spit() -> void:
	_turn("Throat",Vector3(16,-23,-11),Vector3(29,-12,-5),Vector3(-24,-9,-3),Vector3(-9,6,2))
	_grow("Throat",Vector3(1.1,.84,1.08),Vector3(1.24,.88,1.18),Vector3(.96,1.18,.94),ONE)
	_turn("Neck",Vector3(-11,23,6),Vector3(8,28,11),Vector3(-7,14,4),Vector3(14,-7,0))
	_turn("Crest",Vector3(-12,0,5),Vector3(-30,-15,-7),Vector3(25,-5,0),Vector3(8,3,-8))
	_turn("Jaw",Vector3(-3,0,0),Vector3(-32,0,0),Vector3(-24,0,0),Vector3(2,0,0))
	_grow("Fork",ONE*.55,ONE*.06,ONE*.04,ONE*.3)

func _breath() -> void:
	_shift("Drake",Vector3(0,-.14,.05),Vector3(0,.21,.12),Vector3(0,.04,-.14),Vector3(0,-.07,.01))
	_turn("Neck",Vector3(11,8,0),Vector3(27,0,0),Vector3(-31,0,0),Vector3(-23,0,0))
	_turn("Crown",Vector3(-14,-6,-5),Vector3(-14,0,0),Vector3(13,0,0),Vector3(17,0,0))
	_turn("Mandible",Vector3(5,0,0),Vector3(-21,0,0),Vector3(-39,0,0),Vector3(-28,0,0))
	_turn("Tail",Vector3(-9,21,0),Vector3(11,8,0),Vector3(-21,-14,0),Vector3(-8,-21,0))
	for side in [-1,1]:
		_turn("Wing"+str(side),Vector3(0,12*side,56*side),Vector3(0,-12*side,-43*side),
			Vector3(0,-18*side,-25*side),Vector3(0,23*side,42*side))

func _discharge() -> void:
	_shift("Disc",Vector3(0,.18,.08),Vector3(0,.36,.24),Vector3(0,-.04,-.21),Vector3(0,-.19,-.07))
	_turn("Disc",Vector3(15,0,-18),Vector3(19,0,11),Vector3(-6,0,0),Vector3(-18,0,-4))
	_turn("Bolt",Vector3(18,-38,0),Vector3(-19,12,0),Vector3(24,0,0),Vector3(35,18,0))
	for side in [-1,1]:
		_turn("Fin"+str(side),Vector3(0,0,-28*side),Vector3(0,0,-53*side),Vector3(0,0,33*side),Vector3(0,0,54*side))
		_turn("Tip"+str(side),Vector3(0,0,29*side),Vector3(0,0,-16*side),Vector3(0,0,-45*side),Vector3(0,0,19*side))

func _bomb() -> void:
	# Sling the payload forward from underneath the basket.
	_shift("Envelope",Vector3(0,.34,0),Vector3(0,.44,.12),Vector3(0,.21,-.18),Vector3(0,.38,0))
	_turn("Envelope",Vector3(-12,0,-9),Vector3(-18,0,4),Vector3(13,0,0),Vector3(8,0,9))
	_turn("Payload",Vector3(-19,0,-12),Vector3(-27,0,-12),Vector3(35,0,-12),Vector3(49,0,-12))
	_shed("Payload")

func _balefire() -> void:
	_shift("Body",Vector3(0,.18,0),Vector3(0,.48,.18),Vector3(0,.22,-.12),Vector3(0,.32,.13))
	_turn("Head",Vector3(16,13,-24),Vector3(23,0,12),Vector3(-3,0,0),Vector3(18,-8,-12))
	_turn("Jaw",Vector3(-16,0,0),Vector3(-53,0,0),Vector3(-47,0,0),Vector3(-9,0,0))
	for side in [-1,1]:
		_turn("TempleWing"+str(side),Vector3(0,0,47*side),Vector3(0,0,-39*side),Vector3(0,0,19*side),Vector3(0,0,35*side))
	for i in range(-2,3):
		_grow("Balefire"+str(i),ONE*.65,Vector3(1,1.38+.12*i,1),ONE*1.13,ONE*.52)

func _fireball() -> void:
	_turn("Body",Vector3(8,25,-9),Vector3(15,36,-14),Vector3(-12,-28,5),Vector3(-16,-34,12))
	_turn("Head",Vector3(-9,-20,0),Vector3(-16,-35,0),Vector3(9,26,0),Vector3(13,20,-8))
	_shift("HandR",Vector3(.17,.21,.2),Vector3(.27,.43,.11),Vector3(.43,-.04,-.56),Vector3(.21,-.16,-.39))
	_shift("HandL",Vector3(-.23,.15,-.32),Vector3(-.41,.36,-.46),Vector3(.06,-.05,.24),Vector3(-.1,-.12,.17))
	_grow("Fireball",ONE*.54,ONE*1.23,ONE,ONE*.09)

func _icicle() -> void:
	# Lift the lance vertically, brace it with the second arm, level it.
	_shift("Body",Vector3(0,-.08,.04),Vector3(0,.06,.12),Vector3(0,-.07,-.13),Vector3(0,-.1,-.02))
	_turn("Body",Vector3(0,-21,0),Vector3(6,-14,5),Vector3(-7,12,-5),Vector3(-13,17,-4))
	_shift("HandL",Vector3(-.12,.15,0),Vector3(-.28,.37,-.12),Vector3(-.34,.31,-.41),Vector3(-.25,.16,-.32))
	_shift("HandR",Vector3(.1,.11,-.24),Vector3(.38,.12,-.46),Vector3(.47,.23,-.57),Vector3(.38,.04,-.41))
	_turn("Staff",Vector3(10,0,13),Vector3(-18,0,21),Vector3(-74,-7,0),Vector3(-79,-4,-5))

func _soul() -> void:
	_turn("Body",Vector3(-16,-18,0),Vector3(10,12,7),Vector3(7,-9,-4),Vector3(-6,-14,-10))
	_turn("Head",Vector3(-7,16,0),Vector3(19,-12,0),Vector3(-13,8,0),Vector3(-19,14,0))
	_shift("HandL",Vector3(-.28,-.18,-.24),Vector3(-.38,.46,-.21),Vector3(-.55,.41,-.64),Vector3(-.22,.06,-.47))
	_shift("HandR",Vector3(.24,-.09,0),Vector3(.12,.31,-.08),Vector3(.27,.16,-.27),Vector3(.32,.08,-.14))
	_turn("Crook",Vector3(-24,0,-34),Vector3(12,0,-20),Vector3(-41,0,-23),Vector3(-52,0,-18))
	_turn("Talisman",Vector3(0,0,22),Vector3(-23,0,0),Vector3(36,0,18),Vector3(57,0,32))

func _lightning() -> void:
	_shift("Body",Vector3(0,-.14,.11),Vector3(0,.26,.02),Vector3(0,.12,-.16),Vector3(0,-.1,.05))
	_turn("Thundercloud",Vector3(0,-58,0),Vector3(0,12,0),Vector3(0,71,0),Vector3(0,95,0))
	_shift("HandL",Vector3(-.14,.28,0),Vector3(-.39,.76,.04),Vector3(-.16,.22,.31),Vector3(.06,-.12,.12))
	_shift("HandR",Vector3(.07,.27,.21),Vector3(.44,.72,0),Vector3(.52,.09,-.72),Vector3(.42,-.17,-.53))
	_turn("Bolt-1",Vector3(0,0,40),Vector3(0,0,29),Vector3(0,0,-48),Vector3(0,0,-72))
	_turn("Bolt1",Vector3(0,0,-40),Vector3(0,0,-29),Vector3(-86,0,-3),Vector3(-104,0,0))

func _flask() -> void:
	_turn("Body",Vector3(0,-18,8),Vector3(9,-36,17),Vector3(-9,26,-4),Vector3(-17,34,-13))
	_shift("HandR",Vector3(.23,.12,-.21),Vector3(.17,.18,-.42),Vector3(.1,-.12,.19),Vector3(.01,-.24,.26))
	_shift("HandL",Vector3(-.04,.23,.18),Vector3(-.29,.77,.17),Vector3(-.41,.48,-.57),Vector3(-.51,.04,-.62))
	_turn("Vial-1",Vector3(-36,0,-8),Vector3(-71,0,31),Vector3(38,0,-10),Vector3(71,0,0))
	_shed("Vial-1")

func _hourglass() -> void:
	# A deliberate pause as the hourglass inverts, then a sharp snap.
	_shift("HandL",Vector3(-.23,.24,-.21),Vector3(-.34,.41,-.38),Vector3(-.44,.37,-.36),Vector3(-.14,.08,-.14))
	_keys("Hourglass",Animation.TYPE_ROTATION_3D,[Vector3(0,0,86),Vector3(0,0,178),Vector3(0,0,179),Vector3(0,0,284)])
	_turn("Body",Vector3(0,11,-8),Vector3(0,16,-8),Vector3(-7,-21,6),Vector3(-9,-23,3))
	_shift("HandR",Vector3(.11,.21,.04),Vector3(.24,.32,.09),Vector3(.25,.19,-.35),Vector3(.06,.14,-.11))
	_turn("Staff",Vector3(13,0,9),Vector3(26,0,4),Vector3(-41,7,-11),Vector3(-24,0,-8))

func _hydra() -> void:
	# The two sentries fan out, the centre throat swells and spits.
	for side in [-1,1]:
		var n := str(1-side)
		_turn("Throat"+n,Vector3(-14,14*side,18*side),Vector3(9,-21*side,-21*side),
			Vector3(23,-28*side,-31*side),Vector3(11,-8*side,-22*side))
		_turn("Viper"+n,Vector3(2,21*side,0),Vector3(-8,34*side,0),Vector3(-19,31*side,0),Vector3(-9,16*side,0))
		_turn("Bite"+n,Vector3(-24,0,0),Vector3(-42,0,0),Vector3(-7,0,0),ZERO)
	_grow("Throat1",Vector3(1.08,.91,1.09),Vector3(1.16,1.03,1.13),Vector3(.96,1.15,.96),ONE)
	_turn("Throat1",Vector3(18,0,6),Vector3(27,0,0),Vector3(-32,0,0),Vector3(-12,0,0))
	_turn("Neck1",Vector3(14,0,-8),Vector3(-19,0,0),Vector3(-16,0,0),Vector3(7,0,0))
	_turn("Viper1",Vector3(-21,0,0),Vector3(-4,0,0),Vector3(38,0,0),Vector3(14,0,0))
	_turn("Bite1",ZERO,Vector3(-33,0,0),Vector3(-38,0,0),Vector3(-6,0,0))

func _bolt() -> void:
	_turn("Bow",Vector3(5,-7,0),Vector3(-6,0,0),Vector3(-4,0,0),Vector3(7,0,0))
	_shift("Trebuchet",Vector3(0,-.06,.06),Vector3(0,-.09,.04),Vector3(0,0,-.03),Vector3(0,.04,.14))
	for side in [-1,1]:
		_turn("Bowstring"+("0" if side>0 else "1"),Vector3(0,8*side,0),Vector3(0,20*side,0),
			Vector3(0,-25*side,0),Vector3(0,3*side,0))
	_keys("Bolt",Animation.TYPE_POSITION_3D,[Vector3.BACK*.14,Vector3.BACK*.28,Vector3.BACK*.28,Vector3.FORWARD*.54,Vector3.BACK*.07],
		[0.,.31,.52,.65,RELEASE,.84])
	_shed("Bolt")

func _boil() -> void:
	_turn("Brew",Vector3(8,0,-11),Vector3(16,0,6),Vector3(-34,0,0),Vector3(-13,0,5))
	_shift("Brew",Vector3(0,-.12,.04),Vector3(0,-.03,.16),Vector3(0,.26,-.08),Vector3(0,.04,0))
	_grow("Liquid",Vector3(1,.67,1),Vector3(.9,1.31,.9),Vector3(.76,1.73,.76),Vector3(1,.46,1))
	for i in 5:
		_shift("Foam"+str(i),Vector3.UP*.06*(i%3),Vector3.UP*.06*(4-i),Vector3.UP*.08*i,Vector3.DOWN*.07)

func _incantation() -> void:
	_shift("Grimoire",Vector3(0,.23,.09),Vector3(0,.43,.15),Vector3(0,.31,-.24),Vector3(0,.27,.04))
	_turn("Grimoire",Vector3(16,6,-19),Vector3(9,-3,12),Vector3(-3,0,4),Vector3(19,0,10))
	for side in [-1,1]:
		_turn("Cover"+("0" if side>0 else "1"),Vector3(0,70*side,0),Vector3(0,89*side,0),
			Vector3(0,-36*side,0),Vector3(0,-15*side,0))
	_turn("Bookmark",Vector3(0,0,-31),Vector3(-21,0,17),Vector3(8,0,16),Vector3(31,0,-15))

func _shed(bone: String) -> void:
	# The prop leaves its parent on the next instant and reloads on return.
	_keys(bone,Animation.TYPE_SCALE_3D,[ONE,ONE*.01,ONE*.01],[0.,RELEASE,RELEASE+.012,.93])
