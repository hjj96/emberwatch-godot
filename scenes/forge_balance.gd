extends RefCounted
## Frontier profiles shared by live weapons, placement and both catalogues.
## Keep the original export as the source of the chassis, ammo and branch text.
const STARTERS := {
	"turret":{
		"base":{"damage":9,"range":15.0},
		"power":{"damage":12,"range":15.0},
		"control":{"damage":9,"range":18.0,"interval":.72},
	},
	"catapult":{
		"base":{"base":13,"impact":3,"max":14.0,"blast":2.15,"radius":2.15},
		"power":{"base":16,"impact":4,"radius":2.55},
		"control":{"base":12,"impact":2,"radius":2.35},
	},
	"cannon":{
		"base":{"damage":15,"range":13.5,"radius":2.2},
		"power":{"damage":19,"radius":2.55},
		"control":{"damage":14,"radius":2.35},
	},
}

static func artillery() -> Dictionary:
	var config: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/artillery-v430.json")).balance
	for chassis in STARTERS:
		for path in STARTERS[chassis]:
			config[chassis][path].merge(STARTERS[chassis][path],true)
	return config

# Pure fire keeps the strongest debuff. Meteors trade part of that
# potential for an impact but still improve the previous mark.
const FIRE := {11:25,7:70,17:130, 15:25,27:70,41:130,47:185,57:250}
const METEOR_FIRE := {22:145,35:165}
const ICE := {51:30,54:40,52:50,55:65,56:75, 53:30}
const SHATTER := {51:30,54:50,52:80,55:130,56:180, 53:30}
# Starting at II the ice cannon also deals damage. Its shatter remains
# percentage-only, even where its percentage matches a pure support tower.
const MIXED_ICE := {75:40,85:50,60:56,62:65}
const MIXED_SHATTER := {75:35,85:40,60:45,62:50}
const FIRE_MIN := {70:50,130:120,145:140,165:160,185:180,250:250}
const SHATTER_MIN := {50:40,80:80,130:140,180:200}

# Keep the installed damage and rate cards on the guaranteed part of a hit.
# Cap the extra benefit when several damage and rate cards are installed.
static func support_minimum(id: int, boosts: Dictionary) -> int:
	var fire: int = FIRE.get(id,METEOR_FIRE.get(id,0))
	var base: int = FIRE_MIN.get(fire,0) if fire else SHATTER_MIN.get(SHATTER.get(id,0),0)
	if not base or boosts.is_empty(): return base
	var damage:=1.0+.01*int(boosts.get("damage",0))
	var rate:=1.0+.01*int(boosts.get("rate",0))
	return roundi(base*clampf(damage*rate,1.0,2.0))

# A flat +7 used to nearly double early rapid shots while doing little for
# a late siege weapon. Keep the bonus integral before per-hit modifiers.
static func power_bonus(raw: int) -> int:
	return roundi(raw*.15)

# Preserve the remaining lifetime of each strength. A cheap follow-up
# cannot extend a stronger mark. The highest active percentage wins.
static func mark(foe: Dictionary, key: StringName, layers: StringName, percent: int, now: float, seconds: float) -> void:
	var end:=now+seconds
	if foe.get(key,0.0)<=now or not foe.has(layers):
		foe[layers]={}
		if key==&"forge_burn": foe.erase("burn_remainder")
	var by_power: Dictionary=foe[layers]
	by_power[percent]=maxf(by_power.get(percent,0.0),end)
	foe[key]=maxf(foe.get(key,0.0),end)

static func strongest(foe: Dictionary, layers: StringName, now: float) -> int:
	if not foe.has(layers): return 50
	var best:=0
	var times: Dictionary=foe[layers]
	for pct in times:
		if pct>best and times[pct]>now: best=pct
	return best

static func fire_bonus(foe: Dictionary, damage: int, direct: bool, now: float) -> int:
	if damage<=0: return 0
	var power:=strongest(foe,&"burns",now)
	# One minimum per enemy per second. A new tower, burst or overlapping
	# splash cannot restart it. Never add the minimum to the percentage.
	if direct and FIRE_MIN.has(power) and now>=foe.get("fire_ready",0.0):
		foe.fire_ready=now+1.0
		var minimum: int=FIRE_MIN[power]
		if now<foe.get("burn_floor_until",0.0):
			minimum=maxi(minimum,strongest(foe,&"burn_floors",now))
		if damage*power<100*minimum: return minimum
	# Small poison ticks only get the percentage. Carry fractional points.
	var hundredths:=damage*power+int(foe.get("burn_remainder",50))
	foe.burn_remainder=hundredths%100
	return hundredths/100
