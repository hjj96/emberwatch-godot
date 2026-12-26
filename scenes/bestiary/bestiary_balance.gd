extends RefCounted
## Angular follow-through on the actual path. Local pitch responds to starts
## and stops, yaw and roll to corners. A free joint must never carry a foot.
const Roster = preload("res://scenes/bestiary/threat_roster.gd")
enum { LEAD, MASS, TRAIL }
const HEAD := Vector3(.087,.38,-.085)
const BACK := Vector3(.235,-.42,-.22)
const BANK := Vector3(-.25,.04,.48)
const LOAD := Vector3(.34,-.16,-.37)
const RIGS := {
	"02-horn": [["Pennant",TRAIL,BACK]],
	"04-trapper": [["Weight",TRAIL,LOAD]],
	"05-cook": [["Cauldron",TRAIL,LOAD]],
	"08-reaver": [["Neck",LEAD,HEAD],["Abdomen",TRAIL,BACK]],
	"09-abyss": [["Body",LEAD,HEAD],["Chin",TRAIL,LOAD]],
	"10-troll": [["HeadB",TRAIL,Vector3(.23,-.27,.12)]],
	"11-stinger": [["Head",LEAD,HEAD],["Tail0",MASS,Vector3(.14,-.2,0)],["Tail3",TRAIL,BACK]],
	"12-hexer": [["Body",LEAD,HEAD],["DaggerL",TRAIL,LOAD],["DaggerR",TRAIL,LOAD]],
	"14-toad": [["Toad",LEAD,HEAD],["Reeds",TRAIL,BACK]],
	"15-cap": [["Stem",MASS,Vector3(-.19,.25,.3)],["CapHinge",TRAIL,BACK]],
	"16-snail": [["Fangs",LEAD,HEAD],["Citadel",TRAIL,Vector3(.16,-.24,-.21)]],
	"17-serpent": [["Throat",MASS,Vector3(-.16,.19,.24)],["Neck",LEAD,HEAD],["Hook",TRAIL,BACK]],
	"18-briar": [["Vine-1",TRAIL,BACK],["Vine1",TRAIL,BACK]],
	"19-hornet": [["Thorax",MASS,BANK],["Helmet",LEAD,HEAD],["Sting",TRAIL,BACK]],
	"20-gargoyle": [["Visage",LEAD,HEAD],["Wing-1",TRAIL,BACK],["Wing1",TRAIL,BACK]],
	"21-wyvern": [["Drake",MASS,BANK],["Neck",LEAD,HEAD],["Tail",TRAIL,BACK]],
	"22-moth": [["Abdomen",MASS,BANK],["Skull",LEAD,HEAD],["Tail",TRAIL,BACK]],
	"23-ray": [["Disc",MASS,BANK],["Tip-1",TRAIL,BACK],["Tip1",TRAIL,BACK]],
	"24-bomber": [["Envelope",MASS,BANK],["Payload",TRAIL,Vector3(.45,-.22,-.62)]],
	"25-wraith": [["Mantle",MASS,BANK],["Hood",LEAD,HEAD],["Lantern",TRAIL,LOAD]],
	"26-mimic": [["Arch",LEAD,HEAD],["Tongue",TRAIL,BACK]],
	"27-reaper": [["Skull",LEAD,HEAD],["TatteredHem",TRAIL,BACK]],
	"28-bell": [["Belfry",MASS,BANK],["Clapper",TRAIL,Vector3(.49,-.13,-.78)]],
	"29-ram": [["Ram",MASS,Vector3(-.15,.21,.08)],["Head",TRAIL,LOAD]],
	"30-kiln": [["Grate",LEAD,HEAD],["Chimney-1",TRAIL,LOAD],["Chimney1",TRAIL,LOAD]],
	"32-banshee": [["Body",MASS,BANK],["Head",LEAD,HEAD],["Tail",TRAIL,BACK]],
	"34-skull": [["Body",MASS,BANK],["Head",LEAD,HEAD]],
	"36-vampire": [["Mantle-1",TRAIL,BACK],["Mantle1",TRAIL,BACK]],
	"40-sand": [["Body",MASS,BANK],["Head",LEAD,HEAD],["Whorl3",TRAIL,BACK]],
	"42-church": [["Pennon-1",TRAIL,BACK],["Pennon1",TRAIL,BACK]],
	"46-storm": [["Body",MASS,BANK],["Head",LEAD,HEAD],["Thundercloud",TRAIL,BACK]],
	"49-hydra": [["Throat1",LEAD,HEAD],["Throat0",MASS,HEAD],["Throat2",TRAIL,HEAD],["HookedTail",TRAIL,BACK]],
	"50-worm": [["Coil1",TRAIL,BACK],["Coil3",MASS,HEAD],["Maw",LEAD,HEAD]],
	"51-cyclops": [["Cyclops",LEAD,HEAD],["DungeonKey",TRAIL,LOAD]],
	"52-slime": [["SwallowedSkull",TRAIL,BACK],["Droplet",MASS,BANK]],
	"53-imp": [["Imp",MASS,BANK],["DevilTail",TRAIL,BACK]],
	"54-gorgon": [["Torso",MASS,BANK],["Queen",LEAD,HEAD],["Serpent",TRAIL,BACK]],
	"55-grinder": [["Mask",MASS,Vector3(-.19,.26,.08)]],
	"56-ballista": [["Bow",LEAD,HEAD]],
	"57-cauldron": [["Liquid",TRAIL,Vector3(.35,.03,-.39)],["Handle0",TRAIL,LOAD],["Handle1",TRAIL,LOAD]],
	"58-book": [["Grimoire",MASS,BANK],["Bookmark",TRAIL,BACK]],
	"59-flail": [["Link0",MASS,LOAD],["Link2",TRAIL,LOAD]],
	"60-throne": [["Throne",MASS,Vector3(-.18,.27,.11)]],
	"B01-gorr": [["WarCape",TRAIL,BACK]],
	"B02-matriarch": [["Head",LEAD,HEAD],["Abdomen",TRAIL,BACK]],
	"B04-crab": [["Turret",LEAD,HEAD],["Pincer-1",TRAIL,BACK],["Pincer1",TRAIL,BACK]],
	"B05-elder": [["Crown",MASS,HEAD],["Branch0",TRAIL,BACK],["Branch1",TRAIL,BACK]],
	"B06-eclipse": [["Body",MASS,BANK],["Head",LEAD,HEAD],["Halo",TRAIL,BACK]],
	"B07-kraken": [["Maw",LEAD,HEAD],["Tentacle-1N0",MASS,LOAD],["Tentacle1N0",MASS,LOAD],["Chain",TRAIL,LOAD]],
	"B08-minotaur": [["Bull",LEAD,HEAD],["Labrys",TRAIL,LOAD]],
	"B09-glacier": [["Mammoth",LEAD,HEAD],["Trunk",MASS,BACK],["Trumpet",TRAIL,BACK]],
	"B10-dragon": [["Neck",LEAD,HEAD],["Wing-1",MASS,BANK],["Wing1",MASS,BANK],["Tail",TRAIL,BACK]],
}

var _joints:=PackedInt32Array()
var _axis:=PackedVector3Array()
var _stage:=PackedByteArray()
var _base:Array[Quaternion]=[]
var _applied:=false
var _speed:float
var _response:float
var _previous:=-1.0
var _heading:=0.0
var _pace:=0.0
var _held_since:=-1.0
var _signal:=[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO]
var _active:=false

func _init(id:String, rig:Skeleton3D, body:int, head:int) -> void:
	var stats:Dictionary=Roster.UNITS[id]
	_speed=stats.speed
	_response=lerpf(21.0,12.5,smoothstep(1,6,stats.threat))
	if body>=0:
		_bind(body,MASS,Vector3(-.18,.105,.26))
		_bind(head,LEAD,HEAD)
	for link:Array in RIGS.get(id,[]):
		_bind(rig.find_bone(link[0]),link[1],link[2])

func _bind(joint:int, stage:int, axis:Vector3) -> void:
	_joints.append(joint)
	_stage.append(stage)
	_axis.append(axis)
	_base.append(Quaternion.IDENTITY)

# Integrate once per actual animation sample, including 20 Hz crowd LOD.
# The difference between current and loaded pace is the braking impulse.
func steer(yaw:float, speed:float, now:float, has_target:bool, far:bool) -> void:
	var dt:=now-_previous
	if dt<=0: return
	var rotation:=angle_difference(_heading,yaw)
	_previous=now
	_heading=yaw
	var drive:=clampf(speed/_speed,0.0,1.35)
	if dt>.16 or far:
		_pace=drive
		if _active: _signal.fill(Vector2.ZERO)
		_active=false
		return
	# Hold the last exact pose through short collision pauses with no aim.
	if has_target:
		_held_since=-1.0
	else:
		if _held_since<0.0: _held_since=now
		if now-_held_since<.26: return
	var input:=Vector2(clampf(rotation/(dt*6.0),-1,1),drive-_pace)
	_pace=lerpf(_pace,drive,1.0-exp(-dt*_response*.52))
	if not _active and input.length_squared()<.0001: return
	_signal[LEAD]=_signal[LEAD].lerp(input,1.0-exp(-dt*32.0))
	_signal[MASS]=_signal[MASS].lerp(_signal[LEAD],1.0-exp(-dt*_response))
	_signal[TRAIL]=_signal[TRAIL].lerp(_signal[MASS],1.0-exp(-dt*_response*.61))
	_active=maxf(_signal[LEAD].length_squared(),maxf(_signal[MASS].length_squared(),_signal[TRAIL].length_squared()))>.000025
	if not _active: _signal.fill(Vector2.ZERO)

func apply(rig:Skeleton3D) -> void:
	if not _active: return
	for i in _joints.size():
		var b:=_joints[i]
		var weight:Vector2=_signal[_stage[i]]
		_base[i]=rig.get_bone_pose_rotation(b)
		var offset:=_axis[i]*Vector3(weight.y,weight.x,weight.x)
		rig.set_bone_pose_rotation(b,Quaternion.from_euler(offset)*_base[i])
	_applied=true

func release(rig:Skeleton3D) -> void:
	if not _applied: return
	for i in _joints.size():
		rig.set_bone_pose_rotation(_joints[i],_base[i])
	_applied=false
