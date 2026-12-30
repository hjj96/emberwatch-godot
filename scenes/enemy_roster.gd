extends RefCounted
## Draft the actors separately from the gates. A formation may change who
## leads a packet without moving its gate, path, lane, dispatch time or XP.
const T = preload("res://scenes/bestiary/threat_roster.gd")
const ARCHER := {"type":"runner","archer":true,"palette":"Crest"}
const THROWER := {"type":"runner","thrower":true,"palette":"Ash"}
const MAGE := {"type":"runner","mage":true,"palette":"CreamCrest"}
const SKELETON := {"type":"runner","bone":true}
const FLYER := {"type":"flyer"}
const SPIDER := {"type":"brute"}
const GUARDIAN := {"type":"guardian"}
const CHAMPION := {"type":"champion"}
const WARLORD := {"type":"champion","warlord":true}
const SCOUTS := [{"type":"runner","palette":"Moss"},SKELETON,{"type":"orc","palette":"Slate"},ARCHER]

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

static func _pools(wave: int) -> Array:
	# One melee and one ranged pool per band. Start with a new species
	# on its debut and rotate the rest without advancing the run RNG.
	var pools: Array=[[],[],[],[],[],[],[],[],[],[],[]]
	var starts: Dictionary={}
	for skin: String in T.UNITS:
		var spec: Dictionary=T.UNITS[skin]
		if spec.get("debut",1)>wave: continue
		var slot:=2*(int(spec.threat)-1)+int(T.RANGED.PROFILES.has(skin))
		if spec.get("debut",0)==wave and not starts.has(slot): starts[slot]=pools[slot].size()
		var actor: Dictionary={}
		T.assign(actor,skin)
		pools[slot].append(actor)
	var legacy: Array=[SCOUTS[0],SCOUTS[2],ARCHER]
	if wave>=2: legacy.append_array([SKELETON,FLYER,SPIDER,THROWER,MAGE,GUARDIAN])
	if wave>=3: legacy.append(CHAMPION)
	for actor: Dictionary in legacy:
		pools[2*(T.level(actor)-1)+int(T.shoots(actor))].append(actor)
	for i in 10:
		var pool: Array=pools[i]
		if pool.is_empty(): continue
		var start: int=starts.get(i,(wave-1)*(i+3)%pool.size())
		pools[i]=pool.slice(start)+pool.slice(0,start)
	return pools

static func _boss_index(wave: int, step: int, count: int) -> int:
	if step%2==1: return (2+step/2)%count
	if wave>=7 and wave<=23 and wave%2==1: return (wave-7)/2
	return -1

static func lineup(count: int, wave: int, cap: int, endless_step: int) -> Array[Dictionary]:
	var pools:=_pools(wave)
	var boss:=_boss_index(wave,endless_step,pools[10].size())
	var boss_slot:=floori(mini(cap,count)*.35) if boss>=0 else -1
	var regular:=count-int(boss>=0)
	var shooters:=roundi(regular*.30)
	var thresholds:=Vector4i((shares(wave,endless_step)*(.01*count)).round())
	var amounts: Array[int]=[count-thresholds.x, thresholds.x-thresholds.y,
		thresholds.y-thresholds.z, thresholds.z-thresholds.w, thresholds.w-int(boss>=0)]
	# The first encounters introduce the old roles in a predictable order.
	# Even this prefix must respect the retirement of the lower bands.
	var intro:=SCOUTS.duplicate()
	if wave>=2: intro.append_array([SPIDER,FLYER,THROWER,MAGE,GUARDIAN])
	if wave>=3: intro.append(CHAMPION)
	if wave in [8,10] or (endless_step>0 and endless_step%2==0): intro.append(WARLORD)
	var result: Array[Dictionary]=[]
	for actor: Dictionary in intro:
		var index:=T.level(actor)-1
		if amounts[index]==0: continue
		amounts[index]-=1
		shooters-=int(T.shoots(actor))
		result.append(actor.duplicate())
	# Favour IV marksmen over repeating the only ranged monster of tier V.
	var remaining:=regular-result.size()
	var quota: Array[int]=[]
	for i in range(4,-1,-1):
		var n:=amounts[i]
		var shots:=0
		if n>0 and not pools[i*2+1].is_empty():
			var desired:=roundi(n*.18) if i==4 else roundi(float(shooters)*n/remaining)
			shots=n if pools[i*2].is_empty() else clampi(desired,maxi(0,shooters-(remaining-n)),mini(n,shooters))
		quota.push_front(shots)
		quota.push_front(n-shots)
		remaining-=n
		shooters-=shots
	# Interleave each quota before sorting the actual lines on each road.
	var used: Array[int]=[0,0,0,0,0,0,0,0,0,0]
	var size:=regular-result.size()
	for j in size:
		if result.size()==boss_slot: result.append(pools[10][boss].duplicate())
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
