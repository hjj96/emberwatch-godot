extends RefCounted
## Edit only the joints involved in the action. The original gait, mesh, skin
## and imported clips stay shared and unchanged. All curves are baked once,
## never solved on the render or simulation tick.
const Socket = preload("res://scenes/bestiary/melee_socket.gd")
const ZERO := Vector3.ZERO
const ONE := Vector3.ONE
const ROT := Animation.TYPE_ROTATION_3D
const POS := Animation.TYPE_POSITION_3D
const SIZE := Animation.TYPE_SCALE_3D
var _rig: Skeleton3D
var _clip: Animation
var _base: Animation
var _path: String
var _contact: float
var _scale: float
var _tip: Vector3

func build(id: String, rig: Skeleton3D, player: AnimationPlayer, contact: float, scale: float) -> Animation:
	_rig=rig
	_contact=contact
	_scale=scale
	_base=player.get_animation(&"Attack")
	_clip=_base.duplicate()
	_path=String(_base.track_get_path(0)).get_slice(":",0)+":"
	player.play(&"Attack",0.)
	player.seek(contact,true)
	var socket: Array=Socket.TIPS[id]
	_tip=rig.get_bone_global_pose(rig.find_bone(socket[0]))*socket[1]
	_action(id)
	player.stop()
	rig.reset_bone_poses()
	return _clip

# Turn a joint about its own pivot, preserving limb and weapon length. A
# horizontal sweep should meet the target on the midline, even on a high rig.
func _aim(bone: String, height: float, wind: Vector3, follow: Vector3, bias := 0.) -> void:
	var j := _rig.find_bone(bone)
	var pivot := _rig.get_bone_global_pose(j).origin
	var arm := _tip-pivot
	var toward := Vector3(bias/_scale-pivot.x,height/_scale-pivot.y,0.)
	toward.z = -sqrt(maxf(.001,arm.length_squared()-toward.length_squared()))
	var parent := _rig.get_bone_global_pose(_rig.get_bone_parent(j)).basis.orthonormalized()
	var rotate := Quaternion((arm*parent).normalized(),(toward*parent).normalized())
	_turn(bone,wind,rotate.get_euler()*180./PI,follow)

func _turn(bone: String, wind: Vector3, hit: Vector3, follow := ZERO) -> void:
	_curve(bone,ROT,wind*PI/180.,hit*PI/180.,follow*PI/180.)

func _move(bone: String, wind: Vector3, hit: Vector3, follow := ZERO, drive := .66) -> void:
	_curve(bone,POS,wind,hit,follow,drive)

func _squash(bone: String, wind: Vector3, hit: Vector3, follow := ONE) -> void:
	_curve(bone,SIZE,wind-ONE,hit-ONE,follow-ONE)

func _curve(bone: String, type: Animation.TrackType, wind: Vector3, hit: Vector3, follow: Vector3, drive := .66) -> void:
	var rest := _rig.get_bone_rest(_rig.find_bone(bone))
	var path := NodePath(_path+bone)
	var source := _base.find_track(path,type)
	var k := _clip.find_track(path,type)
	if k>=0: _clip.remove_track(k)
	k=_clip.add_track(type)
	_clip.track_set_path(k,path)
	_clip.track_set_interpolation_type(k,Animation.INTERPOLATION_CUBIC)
	# Include the exact combat marker as a key, even between source frames.
	for i in 32:
		var t := i/30. if i<31 else _contact
		if i<31 and absf(t-_contact)<.0001: continue
		var pose: Vector3
		if t<_contact:
			var u := t/_contact
			pose=wind*smoothstep(.02,.58,u)
			# Complete the rotation before the last few centimetres of a thrust.
			pose=pose.lerp(hit,smoothstep(.60,.95,u) if type==ROT else smoothstep(drive,1.,u))
		else:
			var u := (t-_contact)/(1.-_contact)
			pose=hit.lerp(follow,smoothstep(.0,.32,u))*(1.-smoothstep(.32,.97,u))
		match type:
			POS:
				var pos := _base.position_track_interpolate(source,t) if source>=0 else rest.origin
				_clip.position_track_insert_key(k,t,pos+pose)
			ROT:
				var rot := _base.rotation_track_interpolate(source,t) if source>=0 else rest.basis.get_rotation_quaternion()
				_clip.rotation_track_insert_key(k,t,Quaternion.from_euler(pose)*rot)
			SIZE:
				var size := _base.scale_track_interpolate(source,t) if source>=0 else rest.basis.get_scale()
				_clip.scale_track_insert_key(k,t,size*(ONE+pose))

func _action(id: String) -> void:
	match id:
		"01-drummer":
			# A drum bash. The stick strikes as the rim hits the target.
			_move("Body",Vector3(.04,-.12,.18),Vector3(0,.07,-.35),Vector3(-.07,-.02,-.09))
			_turn("Drum",Vector3(13,0,-8),Vector3(-9,0,4),Vector3(10,0,8))
			_turn("Knot",Vector3(-28,0,3),Vector3(18,0,6),Vector3(-12,0,0))
		"02-horn":
			_aim("Body",1.08,Vector3(8,16,-9),Vector3(-4,18,8))
			_move("GripR",Vector3(-.08,.13,.19),Vector3(0,0,-.14))
			_turn("Pennant",Vector3(-22,0,-6),Vector3(21,0,13),Vector3(-9,0,-11))
		"03-sapper":
			_aim("Body",.88,Vector3(7,-9,7),Vector3(0,19,-3))
			_turn("Auger",Vector3(0,-62,0),Vector3(0,39,0),Vector3(0,98,0))
		"04-trapper":
			_move("GripL",Vector3(.07,.27,.17),Vector3(0,.33,-.08),Vector3(-.09,-.02,.09))
			_turn("Weight",Vector3(-27,0,-21),Vector3(16,0,15),Vector3(-10,0,24))
		"05-cook":
			_turn("Cauldron",Vector3(0,33,-16),Vector3(15,-18,14),Vector3(-8,-27,0))
			_move("GripR",Vector3(-.08,.28,.08),Vector3(0,.06,-.12),Vector3(.06,-.16,0))
		"06-climber":
			_aim("Body",.93,Vector3(11,-19,11),Vector3(-3,32,-14))
			_move("GripL",Vector3(.05,.13,.07),Vector3(-.06,.08,-.23),Vector3(.12,.16,.04))
		"07-ironmaw":
			_move("GauntletR",Vector3(-.03,-.14,.22),Vector3(0,0,-.2),Vector3(.07,-.1,.09))
			_turn("Helmet",Vector3(-14,-6,0),Vector3(-9,9,0),Vector3(9,-4,0))
		"08-reaver":
			_turn("Abdomen",Vector3(-18,16,0),Vector3(15,-13,0),Vector3(10,-23,0))
			_turn("ShoulderR",Vector3(14,22,13),Vector3(8,13,5),Vector3(-26,-8,-21))
			_move("Neck",Vector3(0,.08,.06),Vector3(0,.07,-.12),Vector3(0,-.04,.06))
		"09-abyss":
			# Fold the hooks across the open jaws like a closing bear trap.
			_turn("LowerJaw",Vector3(-24,0,0),Vector3(14,0,0),Vector3(-13,0,0))
			for side in [-1,1]:
				var claw := "ClawL" if side>0 else "ClawR"
				_move(claw,Vector3(.14*side,.14,0),Vector3(-.35*side,.03,-.43),Vector3(-.25*side,-.04,.03))
		"10-troll":
			# Sink into the back leg, then bring the weight over both planted
			# feet. The club meets the Viking just inside axe range.
			_move("Body",Vector3(0,-.08,.23),Vector3(0,0,.158),Vector3(.03,-.045,.145))
			_turn("HeadB",Vector3(14,24,16),Vector3(-9,-22,0),Vector3(-21,-11,-14))
			_move("GripL",Vector3(0,.14,.11),Vector3(0,.16,-.05),Vector3(.1,.15,.13))
		"11-stinger":
			# A traveling bend across the tail, then the venom tip whips back.
			for i in 4:
				_turn("Tail"+str(i),Vector3(4+i,0,3-i),ZERO,Vector3(-3+i,0,-2))
			_move("Carapace",Vector3(0,-.04,.09),Vector3(0,.08,-.16),Vector3(0,-.04,.08))
		"12-hexer":
			_move("DaggerL",Vector3(.07,-.21,.22),Vector3(-.05,.1,-.18),Vector3(-.2,.17,.09))
			_turn("Diadem",Vector3(9,16,0),Vector3(-11,-12,0),Vector3(3,-20,0))
		"13-stump":
			_aim("Trunk",.95,Vector3(6,-15,8),Vector3(-9,42,-7))
			_move("FistL",Vector3(.05,.23,.17),Vector3(-.02,0,-.18),Vector3(.12,-.08,.08))
			_turn("Sprout",Vector3(-12,0,21),Vector3(20,0,-31),Vector3(-7,0,17))
		"14-toad":
			_squash("Toad",Vector3(1.1,.82,1.04),ONE,Vector3(1.07,.93,1))
			_turn("Chin",Vector3(-26,0,0),Vector3(-8,0,0),Vector3(16,0,0))
			_turn("Reeds",Vector3(16,-7,0),Vector3(-24,13,0),Vector3(7,0,0))
		"15-cap":
			_squash("Stem",Vector3(1.16,.75,1.09),Vector3(.96,1.05,1.15),Vector3(1.13,.85,.97))
			_turn("CapHinge",Vector3(19,0,-14),Vector3(-4,0,0),Vector3(4,0,13))
		"16-snail":
			# Plant the foot, retract the head under the shell, then ram.
			_move("Fangs",Vector3(0,.02,.23),Vector3(0,.06,-.04),Vector3(0,.09,.17))
			_turn("Fangs",Vector3(22,-7,-9),Vector3(-8,0,0),Vector3(4,6,5))
			_turn("Citadel",Vector3(7,-5,8),Vector3(-7,0,-2),Vector3(-18,3,-8))
			_squash("Mantle",Vector3(1.11,.84,.93),Vector3(.97,1.04,1.01),Vector3(1.09,.84,.97))
		"17-serpent":
			_turn("Throat",Vector3(17,22,0),Vector3(12,0,0),Vector3(-4,-13,0))
			_turn("Jaw",Vector3(-33,0,0),Vector3(4,0,0),Vector3(-8,0,0))
			_move("Coil",Vector3(0,-.08,.09),Vector3(0,.07,-.26),Vector3(.04,0,.04))
		"18-briar":
			for side in [-1,1]:
				_turn("Petal"+str(side),Vector3(19,0,-27*side),Vector3(-5,0,14*side),Vector3(-11,0,21*side))
				_move("Vine"+str(side),Vector3(0,.09,.12),Vector3(0,0,-.18))
		"19-hornet":
			_move("Thorax",Vector3(.2,.37,.22),Vector3(0,-.02,-.23),Vector3(-.11,.14,.09))
			_turn("Sting",Vector3(24,0,-12),ZERO,Vector3(-21,0,13))
		"20-gargoyle":
			_aim("Block",1.05,Vector3(9,-8,-11),Vector3(-8,23,6))
			_turn("Wing1",Vector3(0,8,-32),Vector3(0,4,18),Vector3(0,8,26))
		_: _creatures(id)

func _creatures(id: String) -> void:
	match id:
		"21-wyvern":
			# Bite with the lower jaw. The flame plume belongs to the cast.
			_squash("Breath",ONE*.03,ONE*.02,ONE*.03)
			_turn("Neck",Vector3(13,10,0),Vector3(-18,0,0),Vector3(-11,-8,0))
			_turn("Mandible",Vector3(-30,0,0),Vector3(12,0,0),Vector3(8,0,0))
			_move("Drake",Vector3(0,.14,.17),Vector3(0,-.11,-.24),Vector3(0,.08,.12))
		"22-moth":
			_aim("Abdomen",1.,Vector3(0,21,-31),Vector3(-12,-17,33))
			_move("Abdomen",Vector3(.07,.3,.19),Vector3(0,0,-.31),Vector3(-.08,.05,.11))
		"23-ray":
			# Sweep down on the edge of the disk, then bank away.
			_turn("Disc",Vector3(23,-9,42),Vector3(-9,0,12),Vector3(-16,14,-36))
			_move("Disc",Vector3(.11,.33,.18),Vector3(0,-.05,-.32),Vector3(-.06,-.14,.08))
		"24-bomber":
			_move("Envelope",Vector3(0,.24,.2),Vector3(0,-.04,-.19),Vector3(0,.17,.15))
			_turn("Payload",Vector3(-27,0,-15),Vector3(23,0,1),Vector3(9,0,11))
		"25-wraith":
			_aim("Mantle",.82,Vector3(8,-11,-19),Vector3(-5,27,12))
			_turn("Spirit",Vector3(-12,17,-11),Vector3(14,0,-18),Vector3(0,-14,17))
		"26-mimic":
			_move("Chest",Vector3(0,.06,.12),Vector3(0,.12,-.31),Vector3(0,-.01,.02))
			_turn("Lid",Vector3(24,0,0),Vector3(-7,0,0),Vector3(8,0,0))
			_squash("Chest",Vector3(1.07,.85,1.03),Vector3(.98,1.03,1.08),Vector3(1.08,.81,1.06))
		"27-reaper":
			_aim("Spine",1.06,Vector3(8,-18,9),Vector3(-8,38,-11))
			_move("Hand-1",Vector3(0,.15,.1),Vector3(0,0,-.13),Vector3(.16,.04,.13))
			_turn("TatteredHem",Vector3(11,19,2),Vector3(-14,-21,-8),Vector3(9,-32,-11))
		"28-bell":
			# Twin fists swing in as the clapper kicks the opposite way.
			_turn("Clapper",Vector3(-35,0,0),Vector3(34,0,0),Vector3(-26,0,0))
			for side in [-1,1]:
				_move("Gauntlet"+str(side),Vector3(-.12*side,.2,.08),Vector3(.51*side,.02,-.31),Vector3(.29*side,-.14,.17))
		"29-ram":
			_move("Ram",Vector3(0,.06,.21),Vector3(0,0,-.13),Vector3(0,.03,.16))
			_turn("Head",Vector3(15,0,0),Vector3(-19,0,0),Vector3(6,0,0))
		"30-kiln":
			_turn("Grate",Vector3(-24,0,0),Vector3(34,0,0),Vector3(9,0,0))
			_move("Embers",Vector3(0,0,.11),Vector3(0,.08,-.31),Vector3(0,0,.1))
			_squash("Embers",ONE*.38,ONE*1.36,ONE*.72)
		"31-mummy":
			_aim("Body",.98,Vector3(5,-12,-13),Vector3(4,11,-5))
			_move("HandL",Vector3(0,-.16,.06),Vector3(-.1,0,-.29),Vector3(.08,.24,.13))
		"32-banshee":
			# A shriek and a sharp head-first rush, sleeves trailing.
			_turn("Jaw",Vector3(-13,0,0),Vector3(-42,0,0),Vector3(-6,0,0))
			_move("Body",Vector3(0,.3,.22),Vector3(0,-.04,-.33),Vector3(-.12,-.11,.07))
			_turn("Tail",Vector3(11,31,0),Vector3(20,-24,0),Vector3(-8,-41,0))
		"33-draugr":
			_aim("Body",.93,Vector3(7,-12,-11),Vector3(-8,18,13))
			_turn("Roundshield",Vector3(0,29,7),Vector3(0,-19,4),Vector3(0,-14,-15))
		"34-skull":
			_move("Body",Vector3(.21,.18,.22),Vector3(0,.12,-.53),Vector3(-.12,.29,.09))
			_turn("Jaw",Vector3(-33,0,0),Vector3(11,0,0),Vector3(-7,0,0))
			_turn("Head",Vector3(15,12,-29),Vector3(-4,0,0),Vector3(14,-19,23))
		"35-casket":
			_move("HandL",Vector3(0,.1,.07),Vector3(.09,-.06,-.14),Vector3(.21,-.11,.03))
			_turn("Lock",Vector3(-11,-29,14),Vector3(-6,23,-9),Vector3(0,17,19))
		"36-vampire":
			_aim("Body",1.17,Vector3(9,-27,-7),Vector3(-3,24,17))
			_move("Body",Vector3(0,-.11,.15),Vector3(0,0,-.17),Vector3(0,.07,.11))
			for side in [-1,1]:
				_turn("Mantle"+str(side),Vector3(0,-26*side,0),Vector3(0,33*side,0),Vector3(0,47*side,0))
		"37-glacier":
			_turn("IceHook",Vector3(-14,14,-27),Vector3(5,-8,9),Vector3(21,-8,31))
			_move("HandL",Vector3(0,.17,.1),Vector3(-.04,0,-.1),Vector3(-.16,-.14,.09))
		"38-magma":
			_aim("Body",.84,Vector3(13,-8,5),Vector3(-9,24,-13))
			_move("HandL",Vector3(.09,.29,.12),Vector3(0,.06,-.14),Vector3(-.12,.31,.16))
		"39-oak":
			_move("HandL",Vector3(0,.21,.07),Vector3(0,-.14,-.09),Vector3(.06,-.21,.07))
			_turn("Timber1",Vector3(-14,18,0),Vector3(21,0,7),Vector3(8,-24,0))
		"40-sand":
			_aim("Body",1.16,Vector3(0,-26,17),Vector3(0,39,-12))
			_move("HandL",Vector3(.08,.19,.12),Vector3(0,0,-.11),Vector3(.19,.08,.16))
			for i in 4:
				_turn("Whorl"+str(i),Vector3(0,-24-i*10,0),Vector3(0,47+i*8,0),Vector3(0,74+i*9,0))
		"41-copper":
			_turn("Key",Vector3(0,0,-53),Vector3(0,0,46),Vector3(0,0,83))
			_move("Spring-1",Vector3(0,-.05,.21),Vector3(0,0,-.14),Vector3(0,-.04,.19))
		"42-church":
			_aim("Body",1.11,Vector3(12,-18,2),Vector3(-9,31,-9))
			_move("HandL",Vector3(0,.11,.09),Vector3(0,-.08,-.1),Vector3(-.16,-.1,.11))
		"43-pyro":
			_aim("Body",1.05,Vector3(11,14,4),Vector3(-4,-26,13))
			_squash("Fireball",ONE*.67,ONE*1.17,ONE*.89)
		"44-frost":
			_move("HandL",Vector3(.13,.21,.22),Vector3(-.02,0,-.18),Vector3(.18,.03,.08))
			_turn("Braid1",Vector3(-21,0,11),Vector3(16,0,-6),Vector3(-9,0,4))
		"45-necro":
			_aim("Body",1.21,Vector3(12,17,7),Vector3(-11,-14,-6))
			_move("HandR",Vector3(0,.06,.03),Vector3(0,0,-.05),Vector3(0,.16,.15))
			_turn("Talisman",Vector3(-25,-15,0),Vector3(7,0,0),Vector3(22,13,0))
		"46-storm":
			_aim("Body",.98,Vector3(-8,19,-13),Vector3(3,-23,9))
			_move("Thundercloud",Vector3(.14,.08,.07),Vector3(-.05,0,.21),Vector3(-.16,0,-.04))
		"47-plague":
			_aim("Body",.94,Vector3(8,17,-13),Vector3(-5,-24,8))
			_move("HandR",Vector3(0,.27,.06),Vector3(.05,0,-.14),Vector3(-.07,-.17,.14))
		"48-time":
			_aim("Body",1.11,Vector3(16,18,-7),Vector3(-12,-22,9))
			_move("HandR",Vector3(0,.06,.07),Vector3(0,0,-.06),Vector3(.03,.05,.18))
			_turn("Hourglass",Vector3(0,0,-21),Vector3(0,0,36),Vector3(0,0,17))
		_: _monsters(id)

func _monsters(id: String) -> void:
	match id:
		"49-hydra":
			_aim("Throat1",1.16,Vector3(17,9,0),Vector3(-16,-11,0))
			_turn("Bite1",Vector3(-27,0,0),Vector3(21,0,0),Vector3(12,0,0))
			for side in [-1,1]:
				_turn("Throat"+str(1-side),Vector3(-13,0,-11*side),Vector3(19,-13*side,-19*side),Vector3(8,8*side,4*side))
		"50-worm":
			# Compression runs up the segmented body into the toothed maw.
			for i in 5:
				_turn("Coil"+str(i),Vector3(4-i,0,5-i),ZERO,Vector3(i-2,0,-3))
			_move("Burrow",Vector3(0,-.11,.14),Vector3(0,.08,-.15),Vector3(0,.09,.16))
			_turn("Rasp",Vector3(0,-39,0),Vector3(0,24,0),Vector3(0,46,0))
		"51-cyclops":
			_aim("Warden",1.1,Vector3(13,-12,-7),Vector3(-4,41,6))
			_move("Bangle0",Vector3(0,.18,.1),Vector3(0,.04,-.14),Vector3(.07,-.15,.08))
		"52-slime":
			_squash("Gel",Vector3(1.19,.66,1.06),Vector3(.92,.92,1.28),Vector3(1.17,.74,1.05))
			_move("Gel",Vector3(0,0,.21),Vector3(0,.05,-.28),Vector3(0,-.06,.09))
			_turn("SwallowedSkull",Vector3(16,0,22),Vector3(-22,0,-9),Vector3(0,0,-26))
		"53-imp":
			_aim("Imp",.79,Vector3(5,8,-16),Vector3(-6,4,12))
			_turn("DevilTail",Vector3(0,39,0),Vector3(21,-16,0),Vector3(-12,-28,0))
		"54-gorgon":
			_aim("Torso",.99,Vector3(9,-21,11),Vector3(-5,48,-9))
			for i in 5:
				_turn("Adder"+str(i),Vector3(16,-6*i,5*i),Vector3(-13,6*i,-4*i),Vector3(-22,8*i,-9*i))
		"55-grinder":
			# Tip the wheel onto its cutting edge and roll it into the target.
			_aim("Mask",1.23,Vector3(24,-9,0),Vector3(-18,4,0))
			_move("Carriage",Vector3(0,-.04,.16),Vector3(0,0,-.27),Vector3(0,.03,.07))
			for i in 2: _turn("Wheel"+str(i),Vector3(22,0,0),Vector3(-36,0,0))
		"56-ballista":
			# Keep the bolt seated for the bayonet thrust. The imported
			# animation retracts and hides it like a second ranged attack.
			_replace_bolt()
			_move("Trebuchet",Vector3(0,-.07,.19),Vector3(0,-.04,-.24),Vector3(0,.09,.12))
			_turn("Bow",Vector3(12,0,-4),Vector3(-17,0,0),Vector3(-4,0,6))
		"57-cauldron":
			_move("Brew",Vector3(0,.06,.19),Vector3(0,.06,-.27),Vector3(0,-.05,.14))
			_turn("Brew",Vector3(19,9,5),Vector3(-13,0,0),Vector3(11,-6,-11))
			_turn("Liquid",Vector3(-14,0,0),Vector3(22,0,0),Vector3(-13,0,0))
		"58-book":
			_move("Grimoire",Vector3(0,.27,.14),Vector3(0,.16,-.26),Vector3(.03,.12,.07))
			for i in 2:
				var sign_side := 1 if i==0 else -1
				_turn("Cover"+str(i),Vector3(0,-36*sign_side,0),Vector3(0,49*sign_side,0),Vector3(0,18*sign_side,0))
		"59-flail":
			_move("MorningStar",Vector3(.22,.26,.12),Vector3(0,-.02,-.36),Vector3(-.23,.13,.08))
			for i in 4:
				_turn("Link"+str(i),Vector3(7+i,0,-4*i),Vector3(-6-i,0,5*i),Vector3(4*i,0,2*i))
		"60-throne":
			_turn("Throne",Vector3(14,-9,-6),Vector3(-12,0,0),Vector3(8,2,5))
			_move("Seat",Vector3(0,-.09,.1),Vector3(0,.04,-.18),Vector3(0,-.05,.06))
		"B01-gorr":
			_move("GripL",Vector3(0,.32,.19),Vector3(0,.17,-.15),Vector3(.22,.03,.45))
			_turn("WarCape",Vector3(17,-12,0),Vector3(-24,13,-8),Vector3(11,18,5))
			_turn("JawA",Vector3(-23,0,0),Vector3(-11,0,0),Vector3(4,0,0))
		"B02-matriarch":
			# Both fangs converge in front of the face.
			for side in [-1,1]:
				_turn("Fang"+("L" if side>0 else "R"),Vector3(13,-27*side,0),Vector3(8,23*side,0),Vector3(-11,4*side,0))
			_turn("Abdomen",Vector3(-12,8,0),Vector3(13,-7,0),Vector3(17,0,0))
		"B03-lich":
			_aim("HandL",1.19,Vector3(14,17,-5),Vector3(-20,21,4))
			_turn("Jaw",Vector3(-18,0,0),Vector3(-12,0,0),Vector3(3,0,0))
		"B04-crab":
			_aim("Forearm-1",1.12,Vector3(14,-19,-6),Vector3(-7,23,6))
			_turn("Mandible-1",Vector3(-27,0,0),Vector3(15,0,0),Vector3(8,0,0))
			_turn("Forearm1",Vector3(-13,17,0),Vector3(47,27,0),Vector3(22,6,0))
			_move("Forearm-1",Vector3(.09,.23,.29),Vector3(0,0,-.26),Vector3(.12,.07,.31))
		"B05-elder":
			_aim("Shoulder0",1.02,Vector3(8,-18,10),Vector3(-19,53,-11))
			_move("Shoulder0",Vector3(0,.28,.26),Vector3(0,.16,-.77),Vector3(.22,.12,.25))
			_turn("Branch1",Vector3(-9,24,0),Vector3(7,-31,0),Vector3(12,-19,0))
		"B06-eclipse":
			_aim("Body",1.21,Vector3(7,20,-9),Vector3(-6,-23,12))
			_turn("Halo",Vector3(0,-41,-13),Vector3(0,21,7),Vector3(0,52,12))
		"B07-kraken":
			_aim("Tentacle-1N0",1.06,Vector3(21,14,-22),Vector3(-41,12,17))
			_move("Tentacle-1N0",Vector3(0,.21,.27),Vector3(0,.09,-1.12),Vector3(.32,-.26,.18),.82)
			_turn("Chain",Vector3(0,0,-22),Vector3(0,0,28),Vector3(0,0,-14))
			for side in [-1,1]:
				_turn("Tentacle"+str(side)+"N3",Vector3(0,15*side,0),Vector3(0,31*side,0),Vector3(0,13*side,0))
		"B08-minotaur":
			_aim("Stampede",1.02,Vector3(13,-18,6),Vector3(-9,57,-14))
			_move("Grip0",Vector3(.13,.07,.76),Vector3(-.1,.08,-.19),Vector3(0,-.13,.36),.84)
			_turn("Roar",Vector3(-23,0,0),Vector3(-9,0,0),Vector3(3,0,0))
		"B09-glacier":
			_aim("Trunk",1.04,Vector3(23,9,0),Vector3(-41,-27,6))
			_move("Mammoth",Vector3(0,.05,.38),Vector3(0,.08,-.17),Vector3(0,.04,.19))
			_turn("Ear0",Vector3(0,29,9),Vector3(0,-27,-3),Vector3(0,-14,0))
			_turn("Ear1",Vector3(0,-29,-9),Vector3(0,27,3),Vector3(0,14,0))
		"B10-dragon":
			_aim("Neck",1.24,Vector3(13,-14,0),Vector3(-21,9,0))
			_turn("Mandible",Vector3(-26,0,0),Vector3(9,0,0),Vector3(-6,0,0))
			_squash("Breath",ONE*.02,ONE*.02,ONE*.02)
		_: push_error("Missing melee choreography for "+id)

func _replace_bolt() -> void:
	for type in [POS,SIZE]:
		var path := NodePath(_path+"Bolt")
		var k := _clip.find_track(path,type)
		if k>=0: _clip.remove_track(k)
		k=_clip.add_track(type)
		_clip.track_set_path(k,path)
		if type==SIZE:
			_clip.scale_track_insert_key(k,0.,ONE)
		else:
			var rest := _rig.get_bone_rest(_rig.find_bone("Bolt")).origin
			_clip.track_set_interpolation_type(k,Animation.INTERPOLATION_CUBIC)
			_clip.position_track_insert_key(k,0.,rest)
			_clip.position_track_insert_key(k,.31,rest+Vector3.BACK*.13)
			_clip.position_track_insert_key(k,_contact,rest+Vector3.FORWARD*.42)
			_clip.position_track_insert_key(k,.69,rest+Vector3.BACK*.05)
			_clip.position_track_insert_key(k,1.,rest)
