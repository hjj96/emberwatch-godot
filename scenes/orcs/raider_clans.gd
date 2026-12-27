extends RefCounted
## Dress the original rigid templates once, before the crowd's draw groups
## are built. Both render paths use the same head, eyes, torso and weapons.
const RIG = preload("res://scenes/orcs/raider_mesh.gd")
const HEAD = preload("res://scenes/orcs/headgear.gd")
const BODY = preload("res://scenes/orcs/war_gear.gd")
const EQUIPMENT = preload("res://scenes/orcs/raider_gear.gdshader")
const EYE = preload("res://scenes/orcs/raider_eye.gdshader")
const FACE = preload("res://scenes/orcs/raider_skin.gdshader")
const STEEL = preload("res://scenes/orcs/raider_steel.gdshader")
const GRAIN = preload("res://assets/meadow/brush-field.png")
const Role = RIG.Role
# Uniform, lining or hair, forged metal. Preserve the skin of each GLB.
const LOOKS := {
	"_runner_orc__Moss":[Role.SCOUT,Color("224742"),Color("c34424"),Color("465561")],
	"_runner_orc__Crest":[Role.ARCHER,Color("1e5352"),Color("68a881"),Color("44646a")],
	"_runner_orc__Slate":[Role.CUTTER,Color("187d9b"),Color("acceda"),Color("495978")],
	"_runner_orc__Ash":[Role.BANNER,Color("9c2931"),Color("eac174"),Color("63433b")],
	"_runner_orc__RedAsh":[Role.BERSERKER,Color("5d2426"),Color("db963f"),Color("403747")],
	"_runner_orc__CreamCrest":[Role.WOLF,Color("295668"),Color("e4d3ad"),Color("566677")],
	"_runner_orc_thrower_Ash":[Role.QUARRY,Color("95502a"),Color("f3bb64"),Color("50464b")],
	"_runner_orc_thrower_CreamCrest":[Role.EMBER,Color("a34121"),Color("ffe1a0"),Color("563b35")],
	"_runner_orc_mage_CreamCrest":[Role.SEER,Color("49266b"),Color("d681f6"),Color("533764")],
	"_runner_orc_mage_Slate":[Role.WINTER,Color("293559"),Color("69e2ee"),Color("3f536b")],
	"_champion_orc__":[Role.CAPTAIN,Color("8f202a"),Color("e7a543"),Color("313545")],
}
const MARKS := {
	Role.SCOUT:[0,Color("d9d4af")],
	Role.ARCHER:[1,Color("193739")],
	Role.CUTTER:[2,Color("1c4051")],
	Role.BANNER:[3,Color("8b2a1c")],
	Role.BERSERKER:[2,Color("eacb9f")],
	Role.WOLF:[4,Color("253542")],
	Role.QUARRY:[4,Color("61382a")],
	Role.EMBER:[1,Color("e4b376")],
	Role.SEER:[3,Color("ffe2ab")],
	Role.WINTER:[3,Color("91e9f2")],
	Role.CAPTAIN:[5,Color("9d251b")],
}

static var _cache:Dictionary={}

static func dress(stash:Node3D) -> void:
	var tools:Dictionary={}
	var ink:=ShaderMaterial.new()
	ink.shader=EQUIPMENT
	ink.set_shader_parameter("brush",GRAIN)
	for rig:Node3D in stash.find_children("Foe_*","Node3D",true,false):
		var key:=String(rig.name).trim_prefix("Foe_")
		if not LOOKS.has(key): continue
		var head:=rig.find_child("HeadPivot*",true,false) as Node3D
		var body:=rig.find_child("BodyPivot*",true,false) as Node3D
		if not head or not body or head.has_node("ClanHead"): continue
		var profile:Array=LOOKS[key]
		var role:int=profile[0]
		if not _cache.has(role):
			_cache[role]={"ClanHead":HEAD.new().build(profile),"ClanBody":BODY.new().build(profile)}
		# The crowd prunes accessory nodes, so carry the rest height on
		# the shared rig before duplication. Damage labels read it in O(1).
		var ornament:ArrayMesh=_cache[role].ClanHead
		var frame:=rig.global_transform.affine_inverse()*head.global_transform
		rig.set_meta(&"clan_height",(frame*ornament.get_aabb()).end.y+.034)
		_attach(head,"ClanHead",_cache[role],ink)
		_attach(body,"ClanBody",_cache[role],ink)
		_eyes(head,role,profile[2])
		_surfaces(rig,head,role,tools)

static func _attach(pivot:Node3D,label:String,data:Dictionary,mat:ShaderMaterial) -> void:
	var shell:=MeshInstance3D.new()
	shell.name=label
	shell.mesh=data[label]
	shell.material_override=mat
	shell.extra_cull_margin=.15
	pivot.add_child(shell)

static func _eyes(head:Node3D,role:int,accent:Color) -> void:
	var mage:=role in [Role.SEER,Role.WINTER]
	var chief:=role==Role.CAPTAIN
	var color:=Color("c27a34")
	if role in [Role.ARCHER,Role.CUTTER,Role.WOLF]: color=Color("759ea3")
	if mage: color=accent
	if chief: color=Color("ef7131")
	for s:float in [-1.,1.]:
		var suffix:="L" if s>0 else "R"
		var brow:=head.find_child("Brow"+suffix+"*",true,false) as MeshInstance3D
		if brow:
			brow.rotation.z+=s*(.42 if chief else .32 if role in [Role.CUTTER,Role.BERSERKER,Role.ARCHER] else .215)
			brow.position+=Vector3(.009*s,-.079 if chief else -.067,.022)
			brow.scale=Vector3(1.165,1.52 if chief else 1.18,1.12)
		var eye:=head.find_child("EyeWhite"+suffix+"*",true,false) as MeshInstance3D
		var pupil:=head.find_child("Pupil"+suffix+"*",true,false) as MeshInstance3D
		if not eye or not pupil: continue
		var ink:=ShaderMaterial.new()
		ink.shader=EYE
		ink.set_shader_parameter("iris",color)
		ink.set_shader_parameter("magic",mage)
		ink.set_shader_parameter("center",Vector2(pupil.position.x,pupil.position.y))
		eye.scale=Vector3(.936,.799,.94)
		eye.material_override=ink
		pupil.hide()

static func _surfaces(rig:Node3D,head:Node3D,role:int,tools:Dictionary) -> void:
	var dyes:Dictionary={}
	for model:MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
		if not model.mesh: continue
		var part:=-1
		var tool:=-1
		var cast:=model.mesh.surface_get_material(0) as StandardMaterial3D
		if not cast: continue
		var name:=String(model.name)
		if model.get_parent()==head and name.begins_with("RigidCrowdGroup"):
			part=0 if cast.resource_name=="Skin" else 1
		elif name.begins_with("HandMesh"): part=2
		elif name.begins_with("FootMesh"): part=3
		elif name.begins_with("Brow"): part=4
		elif name.begins_with("Ashcaller · grand amethyst"): tool=3
		elif cast.vertex_color_use_as_albedo:
			var parent:=String(model.get_parent().name)
			if parent.begins_with("Stoneborn broadhead"): tool=0
			if parent.begins_with("Watchfort chipped sword"): tool=1
			if parent.begins_with("Raid bow"): tool=2
		if part>=0:
			if not dyes.has(part):
				var surface:=ShaderMaterial.new()
				surface.shader=FACE
				surface.set_shader_parameter("brush",GRAIN)
				surface.set_shader_parameter("part",part)
				surface.set_shader_parameter("tint",cast.albedo_color)
				surface.set_shader_parameter("tattoo",MARKS[role][0])
				surface.set_shader_parameter("ink",MARKS[role][1])
				dyes[part]=surface
			model.material_override=dyes[part]
		if tool>=0:
			if not tools.has(tool):
				var forged:=ShaderMaterial.new()
				forged.shader=STEEL
				forged.set_shader_parameter("brush",GRAIN)
				forged.set_shader_parameter("tool",tool)
				tools[tool]=forged
			model.material_override=tools[tool]
