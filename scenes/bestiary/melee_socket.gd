extends RefCounted
## One rigid strike vertex per Attack clip. Positions are relative to the named
## joint, in the unscaled rig. No mesh/skin arrays are read during combat.
## Check these after a model reimport with tests/verify_melee_sockets.gd.
const TIPS := {
	"01-drummer": [&"GripR", Vector3(0.0752, 0.5128, -0.1623)],
	"02-horn": [&"GripR", Vector3(-0.0137, 0.7221, -0.5800)],
	"03-sapper": [&"Auger", Vector3(0.0, -0.5570, 0.0)],
	"04-trapper": [&"Net", Vector3(0.0521, 0.3623, 0.0)],
	"05-cook": [&"GripR", Vector3(-0.1597, 0.5631, 0.1074)],
	"06-climber": [&"GripL", Vector3(0.1050, 0.5930, 0.0)],
	"07-ironmaw": [&"GauntletR", Vector3(-0.2443, 0.0015, -0.1405)],
	"08-reaver": [&"ScytheL", Vector3(0.2460, -0.1954, -0.1884)],
	"09-abyss": [&"ClawLHook", Vector3(0.1476, 0.1138, -0.0857)],
	"10-troll": [&"GripL", Vector3(0.2378, 0.9235, 0.0844)],
	"11-stinger": [&"Amethyst", Vector3(0.0, -0.5363, -0.4635)],
	"12-hexer": [&"DaggerL", Vector3(0.0, 0.6040, 0.0)],
	"13-stump": [&"FistL", Vector3(-0.2567, 0.1653, -0.1489)],
	"14-toad": [&"Tongue", Vector3(0.0, -0.0030, -0.1820)],
	"15-cap": [&"CapHinge", Vector3(0.0610, 0.6476, -1.3945)],
	"16-snail": [&"Fangs", Vector3(0.3171, 0.7183, -0.3659)],
	"17-serpent": [&"Fork", Vector3(0.0, -0.0638, -0.5100)],
	"18-briar": [&"Thorns1", Vector3(-0.2640, 0.2820, -0.0430)],
	"19-hornet": [&"Sting", Vector3(0.0, -0.8880, 0.6620)],
	"20-gargoyle": [&"Claw-1", Vector3(0.3799, -0.5515, -0.4784)],
	"21-wyvern": [&"Mandible", Vector3(0.0, -0.1786, -0.4061)],
	"22-moth": [&"Skull", Vector3(0.2555, 0.6848, 0.0136)],
	"23-ray": [&"Disc", Vector3(-0.0106, 0.0387, -0.8022)],
	"24-bomber": [&"Payload", Vector3(0.0240, -0.5283, 0.0739)],
	"25-wraith": [&"Lantern", Vector3(-0.1600, -0.5920, 0.0)],
	"26-mimic": [&"Arch", Vector3(0.2877, 0.8163, -0.7118)],
	"27-reaper": [&"Scythe", Vector3(-1.0620, 1.0610, 0.0345)],
	"28-bell": [&"Gauntlet1", Vector3(-0.2722, -0.0227, -0.3157)],
	"29-ram": [&"Head", Vector3(0.2259, 0.2698, -0.4924)],
	"30-kiln": [&"Embers", Vector3(0.0266, 0.3202, -0.1599)],
	"31-mummy": [&"HandL", Vector3(-0.0323, -0.0445, -0.1682)],
	"32-banshee": [&"HandL", Vector3(-0.0965, 0.0255, -0.1387)],
	"33-draugr": [&"HandL", Vector3(0.4900, 0.7470, -0.0855)],
	"34-skull": [&"Jaw", Vector3(0.1125, -0.1390, -0.2276)],
	"35-casket": [&"HandL", Vector3(-0.0738, 0.1979, -0.2613)],
	"36-vampire": [&"HandL", Vector3(-0.1198, 0.0316, -0.1720)],
	"37-glacier": [&"IceHook", Vector3(0.1946, -0.1382, -0.0189)],
	"38-magma": [&"HandL", Vector3(-0.1803, -0.0810, -0.3387)],
	"39-oak": [&"LogHammer", Vector3(0.2710, -0.1740, -0.2440)],
	"40-sand": [&"HandL", Vector3(-0.1327, -0.0558, -0.1810)],
	"41-copper": [&"Glove-1", Vector3(0.1994, 0.0572, 0.1048)],
	"42-church": [&"HandL", Vector3(0.2160, 0.2560, -0.0755)],
	"43-pyro": [&"Fireball", Vector3(-0.1674, 0.3654, -0.0418)],
	"44-frost": [&"Spearhead", Vector3(0.0, 0.7190, 0.0)],
	"45-necro": [&"Talisman", Vector3(-0.0902, 0.1569, -0.1312)],
	"46-storm": [&"Bolt1", Vector3(-0.2010, 0.5190, -0.0455)],
	"47-plague": [&"Vial1", Vector3(0.0444, -0.4940, -0.1072)],
	"48-time": [&"Staff", Vector3(-0.1363, 1.0010, 0.0)],
	"49-hydra": [&"Bite1", Vector3(-0.0467, -0.0520, -0.2388)],
	"50-worm": [&"Rasp", Vector3(0.0, 0.4724, -0.1032)],
	"51-cyclops": [&"DungeonKey", Vector3(-0.0771, 0.8210, 0.0445)],
	"52-slime": [&"Gel", Vector3(0.2858, 1.3149, -0.5624)],
	"53-imp": [&"Trident", Vector3(0.0, 1.1600, 0.0)],
	"54-gorgon": [&"Khopesh", Vector3(-0.1410, 0.9880, 0.0365)],
	"55-grinder": [&"CircularSaw", Vector3(-0.5103, 0.7099, -0.0595)],
	"56-ballista": [&"Bolt", Vector3(-0.0040, -0.0124, -1.5970)],
	"57-cauldron": [&"Brew", Vector3(0.0, 0.6045, -0.6425)],
	"58-book": [&"Fork", Vector3(-0.1020, -0.2530, -0.0645)],
	"59-flail": [&"MorningStar", Vector3(-0.7343, 0.4106, -0.1728)],
	"60-throne": [&"Throne", Vector3(0.0, 1.5390, -0.2405)],
	"B01-gorr": [&"GripL", Vector3(1.0771, 3.3703, 0.5011)],
	"B02-matriarch": [&"FangL", Vector3(0.0252, -2.0032, -0.9090)],
	"B03-lich": [&"Staff", Vector3(0.4852, 4.2988, -0.0167)],
	"B04-crab": [&"Pincer-1", Vector3(-0.3162, 2.8632, 0.0)],
	"B05-elder": [&"LogFist0", Vector3(1.2027, 0.4982, 0.0268)],
	"B06-eclipse": [&"LunarBlade-1", Vector3(0.3874, 2.3775, 0.0)],
	"B07-kraken": [&"Anchor", Vector3(0.3124, 2.5857, 0.0)],
	"B08-minotaur": [&"Labrys", Vector3(-0.7510, 3.8772, 0.2211)],
	"B09-glacier": [&"Trumpet", Vector3(0.0740, 1.6752, -0.5230)],
	"B10-dragon": [&"Mandible", Vector3(0.0, -0.6394, -1.4540)],
}

# BestiaryActor.pose() already maps the combat clock to each clip's impact
# frame. Read that exact pose even when slowed, without seeking a second time.
static func sample(foe: Dictionary, clip := &"Attack") -> Vector3:
	var tip: Variant = TIPS.get(foe.get("bestiary", ""))
	var actor: Variant = foe.get("node")
	if tip == null or not is_instance_valid(actor) or not actor.is_inside_tree():
		return Vector3.INF
	var player: AnimationPlayer = actor.player
	var rig: Skeleton3D = actor.rig
	if not player or player.current_animation != clip or not rig:
		return Vector3.INF
	var joint := rig.find_bone(tip[0])
	if joint < 0: return Vector3.INF
	return rig.global_transform * (rig.get_bone_global_pose(joint) * tip[1])

static func size_factor(foe: Dictionary) -> float:
	var actor: Variant = foe.get("node")
	if not TIPS.has(foe.get("bestiary", "")) or not is_instance_valid(actor) or not actor.is_inside_tree():
		return 1.0
	# crown_height includes the mesh scale. Bosses also scale their parent.
	return clampf(actor.crown_height * actor.global_basis.get_scale().y / 1.9, .55, 2.5)
