extends RefCounted
## Draft the actors separately from the gates. A formation may change who
## leads a packet without moving its gate, path, lane, dispatch time or XP.
const T = preload("res://scenes/bestiary/threat_roster.gd")
const ARCHER := {"type":"runner","archer":true,"palette":"Crest"}
const THROWER := {"type":"runner","thrower":true,"palette":"Ash"}
const MAGE := {"type":"runner","mage":true,"palette":"CreamCrest"}
const FLYER := {"type":"flyer"}
const SPIDER := {"type":"brute"}
const GUARDIAN := {"type":"guardian"}
const CHAMPION := {"type":"champion"}
const WARLORD := {"type":"champion","warlord":true}
const SCOUTS := [{"type":"runner","palette":"Moss"},{"type":"orc","palette":"Ash"},{"type":"orc","palette":"Slate"},ARCHER]

# Frontier draws from a woodland roster. Adding a model to the bestiary
# alone must not put it in a regular or endless assault.
const FOREST := [
	"01-drummer","02-horn","03-sapper","04-trapper","05-cook","06-climber","07-ironmaw",
	"08-reaver","10-troll","13-stump","14-toad","15-cap","16-snail","17-serpent",
	"18-briar","19-hornet","22-moth","29-ram","39-oak","49-hydra","52-slime","56-ballista",
]
const CHIEFS := {
	7:"B01-gorr", 9:"B02-matriarch", 11:"B05-elder",
	13:"B01-gorr", 15:"B02-matriarch", 17:"B05-elder",
	19:"B08-minotaur", 21:"B05-elder", 23:"B08-minotaur",
}
const ENDLESS_CHIEFS := ["B05-elder","B08-minotaur","B01-gorr","B02-matriarch"]

# Cumulative shares in percent: II+, III+, IV+, V+. Interpolate the
# thresholds, then round counts once, so no leftover slot turns into a scout.
const MIX := {
	1: Vector4(48, 3, 0, 0),
	2: Vector4(62, 21, 1, 0),
	3: Vector4(70, 32, 9, 0),
	4: Vector4(75, 39, 12.5, 0),
	5: Vector4(80, 46, 14, 3.5),
	10: Vector4(100, 68, 30, 8),
	15: Vector4(100, 100, 52, 16),
	20: Vector4(100, 100, 92, 30),
	21: Vector4(100, 100, 100, 33),
	24: Vector4(100, 100, 100, 45),
}

static func shares(wave: int, endless_step: int) -> Vector4:
	var previous:=1
	for key: int in MIX:
		if wave==key: return MIX[key]
		if wave<key: return MIX[previous].lerp(MIX[key],float(wave-previous)/(key-previous))
		previous=key
	return MIX[24]+Vector4(0,0,0,mini(17,endless_step))

static func _pools(wave: int, legacy: Array) -> Array:
	# One melee and one ranged pool per band. Start with a new species
	# on its debut and rotate the rest without advancing the run RNG.
	var pools: Array=[[],[],[],[],[],[],[],[],[],[]]
	var starts: Dictionary={}
	for skin: String in FOREST:
		var spec: Dictionary=T.UNITS[skin]
		if spec.get("debut",1)>wave: continue
		var slot:=2*(int(spec.threat)-1)+int(T.RANGED.PROFILES.has(skin))
		if spec.get("debut",0)==wave and not starts.has(slot): starts[slot]=pools[slot].size()
		var actor: Dictionary={}
		T.assign(actor,skin)
		pools[slot].append(actor)
	for actor: Dictionary in legacy:
		pools[2*(T.level(actor)-1)+int(T.shoots(actor))].append(actor)
	for i in 10:
		var pool: Array=pools[i]
		if pool.is_empty(): continue
		var start: int=starts.get(i,(wave-1)*(i+3)%pool.size())
		pools[i]=pool.slice(start)+pool.slice(0,start)
	return pools

static func lineup(count: int, wave: int, cap: int, endless_step: int) -> Array[Dictionary]:
	var chief: String=CHIEFS.get(wave,"")
	if endless_step%2==1:
		chief=ENDLESS_CHIEFS[(endless_step/2)%ENDLESS_CHIEFS.size()]
	var boss_slot:=floori(mini(cap,count)*.35) if not chief.is_empty() else -1
	var regular:=count-int(boss_slot>=0)
	var shooters:=roundi(regular*.30)
	var thresholds:=Vector4i((shares(wave,endless_step)*(.01*count)).round())
	var amounts: Array[int]=[count-thresholds.x, thresholds.x-thresholds.y,
		thresholds.y-thresholds.z, thresholds.z-thresholds.w, thresholds.w-int(boss_slot>=0)]
	# The first encounters introduce the old roles in a predictable order.
	# Even this prefix must respect the retirement of the lower bands.
	var intro:=SCOUTS.duplicate()
	if wave>=2: intro.append_array([SPIDER,FLYER,THROWER,MAGE,GUARDIAN])
	if wave>=3: intro.append(CHAMPION)
	var pools:=_pools(wave,intro)
	if wave in [8,10] or (endless_step>0 and endless_step%2==0): intro.append(WARLORD)
	var result: Array[Dictionary]=[]
	for actor: Dictionary in intro:
		var index:=T.level(actor)-1
		if amounts[index]==0: continue
		amounts[index]-=1
		shooters-=int(T.shoots(actor))
		result.append(actor.duplicate())
	# No woodland marksman in tier I, or in tier IV before wave four.
	# Divide the same ranged budget among the eligible bands only.
	var remaining:=0
	for i in 5:
		if not pools[i*2+1].is_empty(): remaining+=amounts[i]
	var quota: Array[int]=[]
	for i in range(4,-1,-1):
		var n:=amounts[i]
		var shots:=0
		if n>0 and not pools[i*2+1].is_empty():
			var desired:=roundi(float(shooters)*n/remaining)
			shots=n if pools[i*2].is_empty() else clampi(desired,maxi(0,shooters-(remaining-n)),mini(n,shooters))
			remaining-=n
		quota.push_front(shots)
		quota.push_front(n-shots)
		shooters-=shots
	# Interleave each quota before sorting the actual lines on each road.
	var used: Array[int]=[0,0,0,0,0,0,0,0,0,0]
	var size:=regular-result.size()
	for j in size:
		if result.size()==boss_slot:
			var boss: Dictionary={}
			T.assign(boss,chief)
			result.append(boss)
		var group:=-1
		var lag:=-1
		for i in 10:
			var due:=(j+1)*quota[i]-used[i]*size
			if used[i]<quota[i] and due>lag:
				group=i
				lag=due
		var pool: Array=pools[group]
		var actor: Dictionary=pool[used[group]%pool.size()].duplicate()
		if actor.get("thrower",false) and used[group]%2: actor.palette="CreamCrest"
		if actor.get("mage",false) and used[group]%2: actor.palette="Slate"
		result.append(actor)
		used[group]+=1
	for actor in result:
		actor.threat=T.level(actor)
		actor.hp=T.health(actor)
	return result
