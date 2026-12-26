extends RefCounted
## World cues follow committed actions. Build previews and refused purchases stay silent.
const MASONRY := ["wall","edge_wall","parapet","rollstone","gustplate","cannon"]

static func _building(g: Node3D, id: String, sample: String, pitch := 1.0) -> Array:
	if not g: return []
	var row: Dictionary = g.build.records.get(id,{})
	if row.is_empty(): return []
	return [sample,Vector2(row.x,row.z),4,pitch,0.0]

static func cue(ev: Dictionary, g: Node3D) -> Array:
	match ev.get("kind",""):
		"place":
			# The follow-up arcadeBuild and first forgeInstalled events are receipts.
			var at := Vector2(ev.x,ev.z)
			match ev.type:
				"turret","catapult","cannon":
					var pitch := 1.08 if ev.type=="turret" else .94 if ev.type=="catapult" else .83
					return ["build_rig",at,4,pitch,0.0]
				_: return ["build_stone" if ev.type in MASONRY else "build_wood",at,4,1.0,0.0]
		"fortify": return _building(g,ev.id,"build_stone")
		"rebuildBreach","repairHit": return _building(g,ev.id,"repair")
		"repaired":
			# A held repair already sounded on every hammer contact.
			return [] if g.arcade_horde else _building(g,ev.id,"repair")
		"dismantled": return ["dismantle",ev.at,4,1.0,0.0]
		"raidHit":
			# A fatal hit also emits breach. Use only its collapse cue.
			if ev.hp<=0: return []
			return ["stone_hit" if ev.type in MASONRY else "wood_hit",ev.at,2,.92,-3.0]
		"breach": return ["collapse_stone" if ev.type in MASONRY else "collapse_wood",ev.at,5,1.0,0.0]
		"hearthHit": return ["wood_hit",Vector2.ZERO,3,.78,0.0]
		"sceneryHit","forgeStoneHit":
			if ev.get("type","rock")=="tree":
				return ["tree_fall",ev.at,4,1.0,0.0] if ev.hp<=0 else ["wood_hit",ev.at,2,1.09,-1.0]
			return ["rock_break",ev.at,4,1.0,0.0] if ev.hp<=0 else ["stone_hit",ev.at,2,1.13,-1.0]
		"forgeInstalled":
			if ev.fusion: return _building(g,ev.source,"fuse")
		"towerBoost":
			if ev.stat in ["damage","rate","range"]: return _building(g,ev.source,"boost_"+ev.stat)
		"arcadeUpgrade","rigUpgrade":
			return _building(g,ev.target,"boost_damage" if ev.branch=="power" else "boost_rate",.92)
		"arcadeCoin":
			# Frequent kill payouts share the coin cooldown and yield to weapons.
			return ["coin",ev.at,2,1.0 if ev.value==1 else 1.12,-6.0]
		"coinPickup":
			return ["coin",ev.at,3,1.0 if ev.value==1 else 1.12,-1.0]
		"treasure_claim":
			if ev.reward.get("coins",0)>0: return ["coin",ev.at,4,.9,0.0]
		"levelUp": return ["level",null,5,1.0,0.0]
		"rewardChosen": return ["card",null,4,1.0,0.0]
	return []
