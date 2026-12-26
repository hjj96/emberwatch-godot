extends RefCounted
## Additive acting for the bestiary's Move clips. All offsets are local to
## animated joints. Never rotate a support chain, move the root or retime a hit.
enum { DRUM, SCOUT, HAUL, HUNT, GUARD, GIANT, SHAMBLE, CASTER, CLOCK }
const STANCES := {
	"01-drummer": DRUM, "02-horn": SCOUT, "03-sapper": HAUL, "04-trapper": HUNT,
	"05-cook": HAUL, "06-climber": SCOUT, "07-ironmaw": GUARD, "10-troll": GIANT,
	"13-stump": GIANT, "31-mummy": SHAMBLE, "33-draugr": GUARD, "35-casket": SHAMBLE,
	"36-vampire": HUNT, "37-glacier": HAUL, "38-magma": GIANT, "39-oak": HAUL,
	"41-copper": CLOCK, "42-church": GIANT, "43-pyro": CASTER, "44-frost": CASTER,
	"45-necro": CASTER, "47-plague": SCOUT, "48-time": CASTER,
	"B01-gorr": GIANT, "B03-lich": CASTER,
}
# Body pitch, lateral transfer, compression after contact, swing of the free hand.
const LOAD := [
	Vector4(-.05,.036,.042,.08), Vector4(-.19,.028,.033,.15),
	Vector4(-.11,.050,.056,.11), Vector4(-.155,.044,.020,.09),
	Vector4(-.10,.053,.043,.058), Vector4(-.075,.082,.082,.13),
	Vector4(-.15,.064,.046,.046), Vector4(.012,.029,.017,.046),
	Vector4(-.05,.038,.045,.095),
]

# Follow-through of equipment and non-humanoid anatomy. Entries carry
# joint, local angular excursion in radians, phase delay in radians and
# cycles per stride. A wave travels from the base of a limb to its tip.
const GESTURES := {
	"01-drummer": [["Drum",Vector3(.085,0,.065),.5,2]],
	"02-horn": [["Pennant",Vector3(-.25,.04,.16),.92,2]],
	"03-sapper": [["Auger",Vector3(.105,0,.08),.81,2]],
	"04-trapper": [["Weight",Vector3(.23,0,.14),.88,1]],
	"05-cook": [["Cauldron",Vector3(.22,-.08,.14),1.02,1]],
	"08-reaver": [["Neck",Vector3(-.11,.12,.064),0,1],["ShoulderL",Vector3(.27,0,.16),.8,1],["ShoulderR",Vector3(-.27,0,.16),.8,1]],
	"09-abyss": [["Body",Vector3(-.13,.14,.12),0,1],["ClawL",Vector3(.22,.15,0),.7,2],["ClawR",Vector3(.22,-.15,0),.9,2]],
	"10-troll": [["HeadB",Vector3(.11,.23,-.14),1.3,1],["JawB",Vector3(.115,0,0),1.8,2]],
	"11-stinger": [["Tail0",Vector3(.12,.18,0),0,1],["Tail2",Vector3(.16,.18,0),.9,1],["Tail5",Vector3(.22,.11,0),1.9,1]],
	"12-hexer": [["Body",Vector3(.075,.2,-.12),0,1],["DaggerL",Vector3(.26,0,.22),0,2],["DaggerR",Vector3(-.26,0,.22),.6,2]],
	"14-toad": [["Chin",Vector3(.17,0,0),.65,1],["Reeds",Vector3(.23,.18,.18),1.3,1]],
	"15-cap": [["CapHinge",Vector3(.18,.09,.16),.85,1]],
	"16-snail": [["Citadel",Vector3(.13,0,.155),.75,1],["Fangs",Vector3(-.12,.08,0),.72,2]],
	"17-serpent": [["Throat",Vector3(.09,.22,.21),0,1],["Neck",Vector3(.08,-.24,-.26),.8,1],["Crest",Vector3(.09,.12,-.11),1.75,1]],
	"18-briar": [["Vine-1",Vector3(.36,.14,0),0,1],["Vine1",Vector3(-.36,.14,0),0,1]],
	"19-hornet": [["Thorax",Vector3(.12,-.16,-.18),0,1],["Sting",Vector3(.26,.205,0),.84,1]],
	"20-gargoyle": [["Visage",Vector3(.11,.21,0),0,1],["Wing-1",Vector3(0,.15,.28),.3,2],["Wing1",Vector3(0,-.15,-.28),.3,2]],
	"21-wyvern": [["Drake",Vector3(.06,.14,-.17),0,1],["Neck",Vector3(.12,-.14,.12),.5,1],["Tail",Vector3(.13,.25,0),1.22,1]],
	"22-moth": [["Abdomen",Vector3(.16,0,.22),0,1],["Train-1",Vector3(.24,.07,.17),1.2,2],["Train1",Vector3(.24,-.07,-.17),1.2,2]],
	"23-ray": [["Disc",Vector3(-.085,.085,.19),0,1],["Tip-1",Vector3(.18,0,.25),.95,1],["Tip1",Vector3(.18,0,-.25),.95,1]],
	"24-bomber": [["Envelope",Vector3(.12,.08,.105),0,1],["Payload",Vector3(-.27,.1,-.28),.86,1]],
	"25-wraith": [["Mantle",Vector3(.09,.2,-.14),0,1],["Hood",Vector3(-.095,-.19,.14),.52,1],["Lantern",Vector3(.31,.1,.2),1.42,1]],
	"26-mimic": [["Tongue",Vector3(.25,.2,0),.92,2],["Arch",Vector3(-.12,0,.11),.82,1]],
	"27-reaper": [["Skull",Vector3(.09,.19,.09),0,1],["Scythe",Vector3(-.23,.1,.16),.91,1]],
	"28-bell": [["Belfry",Vector3(.105,.13,.16),0,1],["Clapper",Vector3(-.19,0,-.35),1.1,1]],
	"29-ram": [["Ram",Vector3(.08,0,.052),.1,4],["Head",Vector3(-.106,.09,0),.91,4]],
	"30-kiln": [["Grate",Vector3(.15,0,.035),0,2],["Chimney-1",Vector3(.11,0,.09),.5,2],["Chimney1",Vector3(.11,0,.09),1.2,2]],
	"32-banshee": [["Body",Vector3(.08,.18,-.16),0,1],["Tail",Vector3(.15,.16,.29),1.1,1]],
	"34-skull": [["Head",Vector3(.14,.21,.22),0,1],["Jaw",Vector3(.18,0,0),.71,2]],
	"36-vampire": [["Mantle-1",Vector3(.23,.12,0),.82,1],["Mantle1",Vector3(-.23,.12,0),.82,1]],
	"39-oak": [["LogHammer",Vector3(.125,0,.086),.7,2]],
	"40-sand": [["Body",Vector3(-.11,.17,.22),.22,1],["Head",Vector3(.12,-.17,-.135),.71,1]],
	"41-copper": [["Spring-1",Vector3(0,.25,.14),.73,2],["Spring1",Vector3(0,.25,.14),.73,2]],
	"42-church": [["Pennon-1",Vector3(.24,.1,0),.82,2],["Pennon1",Vector3(.21,-.12,0),1.1,2]],
	"45-necro": [["Talisman",Vector3(.19,0,.26),1.03,1]],
	"46-storm": [["Body",Vector3(-.12,.15,.15),0,1],["Thundercloud",Vector3(.07,.33,-.12),1.03,1]],
	"49-hydra": [["Throat0",Vector3(.21,.14,.14),0,1],["Throat1",Vector3(.13,.22,.18),2.09,1],["Throat2",Vector3(.21,.14,.14),4.19,1]],
	"50-worm": [["Coil1",Vector3(.11,0,.14),0,1],["Coil3",Vector3(-.13,0,-.16),.99,1],["Maw",Vector3(.2,.22,0),1.55,1]],
	"51-cyclops": [["Cyclops",Vector3(.1,.2,-.14),0,1],["DungeonKey",Vector3(.27,.1,.21),1.16,1]],
	"52-slime": [["SwallowedSkull",Vector3(.3,.18,.32),.58,1],["Droplet",Vector3(.16,.07,.27),.82,1]],
	"53-imp": [["Imp",Vector3(.13,.2,.17),0,1],["DevilTail",Vector3(.29,.26,0),.92,1]],
	"54-gorgon": [["Torso",Vector3(-.12,.24,.14),0,1],["Queen",Vector3(.085,-.25,-.11),.59,1],["Khopesh",Vector3(.18,0,.22),1.46,1]],
	"55-grinder": [["Mask",Vector3(.08,.11,.08),0,4]],
	"56-ballista": [["Bow",Vector3(.11,.17,0),.72,1]],
	"57-cauldron": [["Liquid",Vector3(.10,0,.09),.88,2],["Handle0",Vector3(.25,0,.19),1.2,2],["Handle1",Vector3(-.25,0,.19),1.2,2]],
	"58-book": [["Grimoire",Vector3(.12,.2,.2),.2,1],["Bookmark",Vector3(.32,.23,.19),1.13,2]],
	"59-flail": [["Link0",Vector3(.18,.14,.19),0,1],["Link2",Vector3(.2,.09,.17),1.13,1]],
	"60-throne": [["Throne",Vector3(.105,.23,.085),.71,1]],
	"B01-gorr": [["WarCape",Vector3(.2,.2,.08),1.1,1]],
	"B02-matriarch": [["Head",Vector3(.09,.17,.09),0,1],["Abdomen",Vector3(-.12,.15,0),1.08,1]],
	"B04-crab": [["Turret",Vector3(.05,.21,0),.82,1],["Pincer-1",Vector3(.24,.13,0),0,1],["Pincer1",Vector3(-.24,.13,0),0,1]],
	"B05-elder": [["Crown",Vector3(.11,.15,-.105),.67,1],["Shoulder0",Vector3(.23,0,.07),.74,1],["Shoulder1",Vector3(-.23,0,.07),.74,1]],
	"B06-eclipse": [["Body",Vector3(.08,.19,.12),0,1],["Halo",Vector3(.11,.18,-.22),1.1,1]],
	"B07-kraken": [["Maw",Vector3(.12,.15,.11),0,1],["Tentacle-1N0",Vector3(.21,.08,.2),.78,1],["Tentacle1N0",Vector3(-.21,.08,.2),1.47,1]],
	"B08-minotaur": [["Bull",Vector3(-.16,.22,.12),.9,1],["Labrys",Vector3(.17,0,.13),1.28,1]],
	"B09-glacier": [["Mammoth",Vector3(.085,.15,.095),.28,1],["Trunk",Vector3(.17,.18,.25),1.26,1],["Trumpet",Vector3(.22,0,.13),1.93,1]],
	"B10-dragon": [["Neck",Vector3(.14,.19,.105),0,1],["Crown",Vector3(-.13,-.14,-.11),.7,1],["Tail",Vector3(.12,.29,0),1.4,1]],
}

# Paired hinges still beat while hovering. Only angular offsets change,
# keeping the distance clock free of motion while queued behind an ally.
const HOVER := {
	"19-hornet": ["Wing-1","Wing1",Vector3(0,.35,.29),5.2],
	"21-wyvern": ["Wing-1","Wing1",Vector3(0,.17,.34),1.65],
	"22-moth": ["Ocellus-1","Ocellus1",Vector3(0,.43,.13),2.6],
	"23-ray": ["Fin-1","Fin1",Vector3(0,.09,.26),1.4],
	"34-skull": ["TempleWing-1","TempleWing1",Vector3(0,.095,.34),3.7],
	"53-imp": ["BatWing0","BatWing1",Vector3(0,.17,.39),3.15],
	"58-book": ["Cover0","Cover1",Vector3(0,.38,.085),2.15],
}

var _stance := -1
var _load: Vector4
var _body := -1
var _head := -1
var _left := -1
var _right := -1
var _span := 1.0
var _grip := false
var _favour := 0.0
var _joints := PackedInt32Array()
var _angles := PackedVector3Array()
var _wave := PackedVector2Array()
var _idle_at := -1.0
var _idle_rot := Quaternion.IDENTITY
var _idle_joint := -1
var _breathe := 0.0
var _idle_origin := Vector3.ZERO
var _wing_angle := Vector3.ZERO
var _wing_rate := 0.0
var _hover_at := -5.0
var _hover_offset := Vector3.ZERO
var _wing_l := Quaternion.IDENTITY
var _wing_r := Quaternion.IDENTITY

func _init(id: String, rig: Skeleton3D, serial: int) -> void:
	# Handedness is deterministic. Do not disturb the battle's random stream.
	_favour = (fposmod(serial*.618034,1.0)-.5)*.28
	_breathe = 2.85+.9*fposmod(serial*.414214,1.0)
	_stance = STANCES.get(id,-1)
	if _stance>=0:
		_load = LOAD[_stance]
		_grip = rig.find_bone(&"HeadA")>=0 or id in ["07-ironmaw","13-stump"]
		_body = rig.find_bone(&"Trunk" if id=="13-stump" else &"Body")
		_head = rig.find_bone(&"HeadA" if _grip else &"Head")
		if _head<0: _head = rig.find_bone(&"Helmet" if id=="07-ironmaw" else &"Sprout")
		var hand := "Gauntlet" if id=="07-ironmaw" else "Fist" if id=="13-stump" else "Grip" if _grip else "Hand"
		_left = rig.find_bone(hand+"L")
		_right = rig.find_bone(hand+"R")
		_span = rig.get_bone_rest(_body).origin.y/.82
		_idle_joint = _head
	if HOVER.has(id):
		var hinges: Array=HOVER[id]
		_left=rig.find_bone(hinges[0])
		_right=rig.find_bone(hinges[1])
		_wing_angle=hinges[2]
		_wing_rate=TAU*hinges[3]
	for cue: Array in GESTURES.get(id,[]):
		var bone:=rig.find_bone(cue[0])
		_joints.append(bone)
		_angles.append(cue[1])
		_wave.append(Vector2(cue[2],cue[3]))
		if _idle_joint<0: _idle_joint=bone

func _tilt(rig: Skeleton3D, joint: int, turn: Vector3) -> void:
	rig.set_bone_pose_rotation(joint,Quaternion.from_euler(turn)*rig.get_bone_pose_rotation(joint))

func _shift(rig: Skeleton3D, joint: int, step: Vector3) -> void:
	rig.set_bone_pose_position(joint,rig.get_bone_pose_position(joint)+step*_span)

func apply(rig: Skeleton3D, angle: float, now:=0.0) -> void:
	# Return from hovering to the travelling wing beat without snapping
	# the two tips to the frozen distance sample in a single frame.
	if _wing_rate>0 and now>=_hover_at and now-_hover_at<.12:
		var carry:=_hover_offset*(1.0-smoothstep(0,.12,now-_hover_at))
		_tilt(rig,_left,carry)
		_tilt(rig,_right,-carry)
	if _stance>=0:
		# Two families of glTF clips. Zero = left heel contact, not mid-stance.
		_walk(rig,angle if _grip else angle+PI*.5)
	for i in _joints.size():
		var wave:=_wave[i]
		var beat:=sin(angle*wave.y-wave.x+_favour)
		_tilt(rig,_joints[i],_angles[i]*(beat*(.75+.25*beat*beat)))

func _walk(rig: Skeleton3D, angle: float) -> void:
	var side:=sin(angle)
	var reach:=cos(angle-.37-_favour)
	# Fast absorption after landing and a long push-off. Drop the shoulder
	# carrying a tool, or let a giant's head lag behind the settling torso.
	var impact:=maxf(0.0,cos(2.0*angle-.64))
	impact*=impact*(1.0+_favour*reach)
	var twist:=reach*(-.15 if _grip else -.064)
	var tilt:=-side*.057
	if _stance==HAUL: tilt-=.074
	if _stance==SHAMBLE: tilt+=.10
	if _stance==GIANT: tilt*=1.6
	var pitch:=_load.x-impact*.055
	_shift(rig,_body,Vector3(_load.y*side,-_load.z*impact,-.041*impact))
	_tilt(rig,_body,Vector3(pitch,twist,tilt))
	_tilt(rig,_head,Vector3(-pitch*.7-.065*sin(angle*2.0-.98),-twist*.74+.072*side,-tilt*.61))
	if _stance==CLOCK: return
	var left:=Vector3(0,0,_load.w*reach)
	var right:=-left
	match _stance:
		DRUM:
			_beat(rig,_left,1.0,angle/TAU)
			_beat(rig,_right,-1.0,angle/TAU+.5)
			return
		SCOUT:
			left.y=.073-.09*reach
			right.y=.074+.09*reach
		HAUL:
			left=Vector3(.03,.035+.036*side,-.11)
			right.x=-.072
		GUARD:
			right=Vector3(-.018,.12-.026*impact,-.21)
		GIANT:
			left.y=-.065-.05*side
			right.y=-.065+.05*side
		SHAMBLE:
			left+=Vector3(0,.162-.091*reach,-.285)
			right+=Vector3(0,.067+.052*side,-.193)
		CASTER:
			left+=Vector3(.018,.091+.061*side,-.093)
			right+=Vector3(-.085,.18-.05*side,-.155)
		HUNT:
			left+=Vector3(.085,-.063,-.11)
			right+=Vector3(-.085,-.063,-.11)
	_shift(rig,_left,left)
	_shift(rig,_right,right)
	_tilt(rig,_left,Vector3(-left.z*.67,0,left.y*.74))
	_tilt(rig,_right,Vector3(-right.z*.67,0,-right.y*.74))

# Each mallet recovers quickly, waits above the rim, then follows the
# opposite heel down. Local contact points on the hide are x=.13 and -.21.
func _beat(rig: Skeleton3D, joint: int, side: float, phase: float) -> void:
	var t:=fposmod(phase,1.0)
	var up:=smoothstep(.04,.34,t)*(1.0-smoothstep(.36,.55,t))
	var down:=smoothstep(.37,.55,t)*(1.0-smoothstep(.575,.76,t))
	var hand:=Vector3(.606*side,.193+.148*up,-.335)
	var drop:=Vector3(.505*side-.04,.295,-.435)
	var angle:=Vector3(-.43+.4*up,0,.39*side)
	var strike:=Vector3(-1.24,0,.71*side)
	rig.set_bone_pose_position(joint,hand.lerp(drop,down))
	rig.set_bone_pose_rotation(joint,Quaternion.from_euler(angle.lerp(strike,down)))

# Allow a short collision pause without twitching or stepping in place.
# A held pose then breathes and scans, using the last sample as its baseline.
func rest_pose(rig: Skeleton3D, now: float, hovering:=false) -> void:
	if _idle_joint<0: return
	if _idle_at<0.0:
		_idle_at=now
		_idle_rot=rig.get_bone_pose_rotation(_idle_joint)
		if _body>=0: _idle_origin=rig.get_bone_pose_position(_body)
		if _wing_rate>0:
			_wing_l=rig.get_bone_pose_rotation(_left)
			_wing_r=rig.get_bone_pose_rotation(_right)
	var age:=now-_idle_at
	# A flyer waiting in attack range must keep generating lift. A zero
	# heading still keeps the common brief hold used by paused formations.
	if _wing_rate>0 and (hovering or age>=.26):
		var gain:=smoothstep(0,.085,age) if hovering else smoothstep(.26,.58,age)
		_hover_at=now
		_hover_offset=_wing_angle*(sin(age*_wing_rate)*gain)
		rig.set_bone_pose_rotation(_left,Quaternion.from_euler(_hover_offset)*_wing_l)
		rig.set_bone_pose_rotation(_right,Quaternion.from_euler(-_hover_offset)*_wing_r)
	if age<.26: return
	var breath:=age*_breathe
	var offset:=Vector3(.053*sin(breath),.107*sin(.63*breath+_favour),.042*sin(breath-.7))
	var weight:=smoothstep(.26,.58,age)
	rig.set_bone_pose_rotation(_idle_joint,Quaternion.from_euler(offset*weight)*_idle_rot)
	if _body>=0:
		var air:=Vector3(.017*sin(.63*breath),.021*sin(breath-.51),-.012*sin(breath))
		rig.set_bone_pose_position(_body,_idle_origin+air*(_span*weight))

func release(rig: Skeleton3D) -> void:
	if _idle_at>=0.0:
		rig.set_bone_pose_rotation(_idle_joint,_idle_rot)
		if _body>=0: rig.set_bone_pose_position(_body,_idle_origin)
		if _wing_rate>0:
			rig.set_bone_pose_rotation(_left,_wing_l)
			rig.set_bone_pose_rotation(_right,_wing_r)
		_idle_at=-1.0
