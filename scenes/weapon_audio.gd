extends RefCounted
## Indexed by the permanent tower_forge catalogue ID, never by the chassis
## left under a fusion. Mechanism and element occupy a single spatial voice.
## Columns: release, contact and their respective playback rates.
const VOICES := {
	1:["ballista_plain","bolt_hit",1.00,1.00],
	2:["catapult_plain","stone_hit",1.00,1.00],
	3:["cannon_plain","shell_hit",1.00,1.00],
	4:["ballista_venom","acid_hit",.93,1.16],
	5:["ballista_arcane","magic_hit",1.08,1.18],
	6:["ballista_storm","spark_hit",1.13,1.15],
	7:["ballista_flame","fire_hit",.97,1.20],
	8:["catapult_venom","acid_hit",1.07,.91],
	9:["catapult_arcane","magic_hit",.95,.94],
	10:["catapult_storm","spark_hit",.91,.92],
	11:["catapult_flame","fire_hit",.88,.89],
	12:["cannon_venom","acid_hit",.95,.99],
	13:["cannon_arcane","magic_hit",1.06,1.03],
	14:["cannon_storm","spark_hit",1.10,1.04],
	15:["cannon_flame","fire_hit",.87,.95],
	16:["ratchet","bolt_hit",1.08,1.21],
	17:["mill","fire_hit",1.17,1.12],
	18:["fangs","acid_hit",1.14,1.28],
	19:["coil","discharge",1.0,1.0],
	20:["raven","magic_hit",1.0,1.10],
	21:["titan","stone_hit",.76,.78],
	22:["meteor","lava",1.0,.90],
	23:["hive","acid_hit",1.0,1.12],
	24:["cyclone","magic_hit",.98,.89],
	25:["sling","shell_hit",.84,.93],
	26:["rotary","round_hit",.95,1.0],
	27:["tar","fire_hit",.93,1.02],
	28:["toxic_mortar","acid_hit",1.06,.86],
	29:["flare","spark_hit",1.11,1.31],
	30:["rift","magic_hit",1.17,.82],
	31:["thunderbolt","spark_hit",.94,.97],
	32:["surtr","fire_hit",1.02,1.08],
	33:["viper","acid_hit",1.04,1.20],
	34:["seer","magic_hit",1.0,1.27],
	35:["rain","lava",1.0,1.16],
	36:["cauldron","acid_hit",.81,.82],
	37:["cluster","shell_hit",.84,.82],
	38:["runestone","stone_hit",.79,.86],
	39:["stormgun","spark_hit",1.08,1.11],
	40:["dartgun","acid_hit",.91,1.06],
	41:["dragon","fire_hit",1.0,.86],
	42:["blight","acid_hit",.89,.94],
	43:["serpent","acid_hit",1.0,.78],
	44:["bifrost","magic_hit",1.04,1.23],
	45:["doomshell","doom_blast",1.0,1.0],
	46:["tempest","spark_hit",1.0,.86],
	47:["hydra","fire_hit",1.0,.83],
	48:["green_arc","spark_hit",1.21,1.01],
	49:["spruce","stone_hit",1.14,1.16],
	50:["fireworks","crackle",1.0,1.0],
	51:["ballista_frost","ice_hit",1.04,1.20],
	52:["catapult_frost","ice_hit",1.11,.90],
	53:["cannon_frost","ice_hit",.91,1.04],
	54:["winter","ice_hit",1.22,1.27],
	55:["glacier","ice_hit",.83,.82],
	56:["snowball","ice_hit",.96,.97],
	57:["volcano","lava",1.0,.77],
	58:["odin","sunbeam",1.0,.92],
	59:["singularity","implosion",1.0,1.0],
	60:["clock","time_stop",1.0,1.0],
	61:["hammer","thunder_strike",1.0,1.0],
	62:["longship","ice_hit",1.0,.76],
	63:["horn","fissure",1.0,1.0],
	64:["kraken","tentacle",1.0,1.0],
	65:["wolf","eclipse",1.0,1.0],
}

# Still below the hero's pain, death and important notifications.
const FEATURED := [19,20,34,41,43,45,47,50,57,58,59,60,61,62,63,64,65]
const PHASES := {"intercept":"wings","breath":"breath","bite":"bite","broadside":"broadside"}
const REACTIONS := ["steam","shatter","conduction"]
const BURSTS := ["ratchet","rotary","stormgun","dartgun"]

static func cue(ev: Dictionary, g: Node3D) -> Array:
	var release := false
	var id := 0
	var mode: String = ev.get("mode","")
	var phase: String = ev.get("phase","")
	var point: Variant = ev.get("contact",ev.get("at"))
	match ev.get("kind",""):
		"shoot","arcadeBoltLaunch":
			id = 1
			release = true
		"arcadeBoltHit":
			if ev.get("damage",1)<=0: return []
			id = 1
		"artilleryLaunch","artilleryImpact":
			release = ev.kind=="artilleryLaunch"
			match ev.get("item",""):
				"catapult": id = 2
				"cannon": id = 3
				_: return []
		"forgeLaunch","forgeImpact","towerPhase":
			release = ev.kind=="forgeLaunch"
			id = int(ev.get("tower",0))
		"forgeCombo":
			if mode in REACTIONS and point is Vector2 and point.is_finite():
				return [mode,point,3,1.0,-4.0]
			return []
		_: return []
	if not VOICES.has(id): return []
	if release and point==null and g:
		var row: Dictionary = g.build.records.get(ev.get("source",""),{})
		if not row.is_empty(): point = Vector2(row.x,row.z)
	# Keep a missed shockwave audible near its origin, not at the map edge.
	if phase in ["primary","aftershock"] and ev.get("hits",0)==0:
		point = ev.get("origin",point)
	if not point is Vector2 or not point.is_finite(): return []
	var voice: Array = VOICES[id]
	var rate := 1.0
	match ev.get("branch",""):
		"power": rate = .91
		"control": rate = 1.09
	if release or phase=="round":
		var priority := 4 if id in FEATURED else 3
		var gain := -3.0 if phase=="round" else -1.0
		return [voice[0],point,priority,voice[2]*rate,gain]
	if ev.kind=="towerPhase":
		if phase=="flyby":
			return ["flyby",point,2,(1.72 if id==3 else .92)*rate,-6.0,float(ev.height)]
		if phase=="rocket": return ["flare",point,3,1.16*rate,-4.0]
		if phase=="hold": return ["capacitor",point,2,rate,-8.0]
		if phase=="pull": return ["suction" if id==45 else "gravity",point,4,1.0,-2.0]
		if PHASES.has(phase): return [PHASES[phase],point,4,rate,-2.0]
		return []
	var pitch: float = voice[3]*rate
	if ev.kind=="artilleryImpact":
		if ev.get("covered",false): return ["stone_hit",point,2,.86,-5.0]
		if ev.get("count",0)==0: return [voice[1],point,2,pitch,-5.0]
	if ev.kind=="forgeImpact":
		# Ground fields tick repeatedly. A bite has its own one-shot event.
		if mode in ["field","snake_link"]: return []
		if phase=="return": return ["hammer_return",ev.at,4,rate,-1.0]
		if phase=="sheep": return ["sheep",point,4,rate,-3.0]
		if phase=="aftershock": return [voice[1],point,3,pitch*.78,-5.0]
		if phase=="primary": return [voice[1],point,4,pitch,-1.5]
		if mode=="collapse": return [voice[1],ev.at,4,pitch,0.0]
		if mode=="ship_volley": return ["shell_hit",ev.at,2,1.10,-4.5]
		# A detonation still sounds when the target walked out of the radius.
		if ev.get("hits",0)<=0:
			if id in [8,9,10,11,12,13,14,15,21,22,25,28,35,37,50,57,60,61] and mode!="echo_minor":
				return [voice[1],point,2,pitch,-5.0]
			return []
	match mode:
		"echo_minor": return ["magic_hit",point,2,pitch*1.12,-6.0]
		"direct","swarm": return [voice[1],point,2,pitch,-5.0]
		"odin": pitch *= 1.0+.12*int(ev.get("beam_step",0))
	return [voice[1],point,3 if id in [19,58,61] else 2,pitch,-2.5]
