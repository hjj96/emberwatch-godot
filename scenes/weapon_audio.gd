extends RefCounted
## Indexed by the permanent tower_forge catalogue ID, never by the chassis
## left under a fusion. Columns: release, contact, their pitches, optional
## release accent. Each shot keeps its identity after a rebuild or sale.
const VOICES := {
	1:["ballista","bolt_hit",1.00,1.00],
	2:["catapult","stone_hit",1.00,1.00],
	3:["cannon","shell_hit",1.00,1.00],
	# Elemental weapons keep the sound of their launching mechanism.
	4:["ballista","acid_hit",.93,1.16,"venom"],
	5:["ballista","magic_hit",1.08,1.18,"arcane"],
	6:["ballista","spark_hit",1.13,1.15,"storm"],
	7:["ballista","fire_hit",.97,1.20,"flame"],
	8:["catapult","acid_hit",1.07,.91,"venom"],
	9:["catapult","magic_hit",.95,.94,"arcane"],
	10:["catapult","spark_hit",.91,.92,"storm"],
	11:["catapult","fire_hit",.88,.89,"flame"],
	12:["cannon","acid_hit",.95,.99,"venom"],
	13:["cannon","magic_hit",1.06,1.03,"arcane"],
	14:["cannon","spark_hit",1.10,1.04,"storm"],
	15:["cannon","fire_hit",.87,.95,"flame"],
	16:["barrage","bolt_hit",1.19,1.21,"ballista"], # triple rail
	17:["flame","fire_hit",1.17,1.12,"stake"],
	18:["venom","acid_hit",1.23,1.28,"ballista"],
	19:["storm","spark_hit",1.06,1.24,"arcane"], # Tesla
	20:["swarm","magic_hit",.90,1.10,"ballista"],
	21:["catapult","stone_hit",.76,.78,"stake"],
	22:["mortar","fire_hit",.93,.80,"flame"],
	23:["swarm","acid_hit",1.18,1.12,"venom"],
	24:["storm","magic_hit",.89,.89,"swarm"],
	25:["catapult","shell_hit",.84,.93,"mortar"],
	26:["barrage","shell_hit",.99,1.20,"cannon"],
	27:["flame","fire_hit",.93,1.02,"venom"],
	28:["mortar","acid_hit",1.06,.86,"venom"],
	29:["barrage","spark_hit",1.11,1.31,"flame"],
	30:["void","magic_hit",1.17,.82,"cannon"],
	31:["storm","spark_hit",.94,.97,"ballista"],
	32:["flame","fire_hit",1.02,1.08,"barrage"],
	33:["swarm","acid_hit",1.04,1.20,"ballista"],
	34:["arcane","magic_hit",1.19,1.27],
	35:["mortar","fire_hit",1.18,.92,"barrage"],
	36:["venom","acid_hit",.81,.82,"catapult"],
	37:["mortar","shell_hit",.84,.82,"cannon"],
	38:["stake","stone_hit",.79,.86,"arcane"],
	39:["barrage","spark_hit",1.08,1.11,"storm"],
	40:["barrage","acid_hit",.81,1.06,"venom"],
	41:["flame","fire_hit",.81,.86,"cannon"],
	42:["venom","acid_hit",.89,.94,"swarm"],
	43:["venom","acid_hit",.73,.78,"void"], # Midgard serpent
	44:["arcane","magic_hit",1.04,1.23,"storm"],
	45:["void","shell_hit",.81,.72,"mortar"],
	46:["storm","spark_hit",.81,.86,"swarm"],
	47:["flame","fire_hit",.75,.83,"barrage"],
	48:["storm","spark_hit",1.21,1.01,"venom"],
	49:["stake","stone_hit",1.14,1.16,"venom"],
	50:["barrage","fire_hit",1.26,1.29,"sun"],
	51:["ballista","ice_hit",1.04,1.20,"frost"],
	52:["catapult","ice_hit",1.11,.90,"frost"],
	53:["cannon","ice_hit",.91,1.04,"frost"],
	54:["frost","ice_hit",1.22,1.27,"ballista"],
	55:["frost","ice_hit",.83,.82,"stake"],
	56:["frost","ice_hit",.96,.97,"cannon"],
	57:["mortar","fire_hit",.76,.75,"flame"],
	58:["sun","magic_hit",1.09,1.13,"arcane"],
	59:["void","magic_hit",.75,.73,"arcane"],
	60:["arcane","ice_hit",.89,1.13,"frost"],
	61:["storm","spark_hit",.73,.78,"stake"],
	62:["frost","ice_hit",.76,.76,"barrage"],
	63:["arcane","stone_hit",.71,.71,"mortar"],
	64:["void","stone_hit",.88,.91,"swarm"],
	65:["sun","magic_hit",.79,.77,"void"], # eclipse
}

static func cue(ev: Dictionary, g: Node3D) -> Array:
	var release := false
	var id := 0
	match ev.get("kind",""):
		"shoot","arcadeBoltLaunch":
			id = 1
			release = true
		"arcadeBoltHit":
			if ev.get("damage",1)<=0: return []
			id = 1
		"artilleryLaunch","artilleryImpact":
			release = ev.kind=="artilleryLaunch"
			if not release and (ev.get("covered",false) or ev.get("count",0)<=0): return []
			match ev.get("item",""):
				"catapult": id = 2
				"cannon": id = 3
				_: return []
		"forgeLaunch","forgeImpact":
			release = ev.kind=="forgeLaunch"
			# Do not replay a fresh impact on every tick of a lingering field.
			if not release and (ev.get("hits",0)<=0 or ev.get("mode","")=="field"): return []
			id = int(ev.get("tower",0))
		_: return []
	if not VOICES.has(id): return []
	var point: Variant = ev.get("contact",ev.get("at"))
	if release and point==null and g:
		var row: Dictionary = g.build.records.get(ev.get("source",""),{})
		if not row.is_empty(): point = Vector2(row.x,row.z)
	if not point is Vector2 or not point.is_finite(): return []
	var voice: Array = VOICES[id]
	var pitch: float = voice[2 if release else 3]
	match ev.get("branch",""):
		"power": pitch *= .91
		"control": pitch *= 1.09
	if release:
		var shot := [voice[0],point,3,pitch,-1.5 if voice.size()>4 else -1.0]
		if voice.size()>4: shot.append(voice[4])
		return shot
	match ev.get("mode",""):
		"ship_volley": return ["shell_hit",point,2,1.10,-3.0]
		"echo_minor": return ["magic_hit",point,2,pitch*1.12,-6.0]
		"direct","swarm": return [voice[1],point,2,pitch,-5.0]
		"collapse": return [voice[1],point,3,pitch,-1.0]
	return [voice[1],point,2,pitch,-2.5]
