extends RefCounted
## Reservations live only as long as the owner is alive and under fire.
const MEMORY:=6.0
const SLOTS:=4
var mode:Node
var owners:Dictionary={}
var budget:=0

func _init(arcade:Node) -> void:
	mode=arcade

func fired(foe:Dictionary,id:String) -> void:
	if foe.hp<=0 or foe.family=="flyer": return
	if not foe.has("attackers"):
		foe.attackers={}
		foe.choose_at=mode.g.now+.012*(int(foe.march_id)%11)
	foe.attackers[id]=mode.g.now+MEMORY

func artillery() -> void:
	var raid:Node=mode.g.siege
	for shot in raid.heavy.in_flight:
		if shot.start!=raid.elapsed: continue
		var radius:float=mode.g.build.upgrades.profile(shot.type,shot.branch).radius
		for foe in raid.enemies:
			if foe.at.distance_squared_to(shot.aim)<=radius*radius: fired(foe,shot.rig)

func release(foe:Dictionary) -> void:
	if not foe.has("siege_target"): return
	owners.erase(foe.slot_key)
	foe.erase("slot_key")
	foe.erase("siege_target")
	foe.goal=Vector2.ZERO
	foe.route=PackedVector2Array()
	foe.point=0

func _path(at:Vector2,slot:Vector2,radius:float) -> PackedVector2Array:
	if mode._fence_leg(at,slot,radius): return PackedVector2Array([slot])
	# Test the two shoulders of nearby panels before falling back to terrain A*.
	for row in mode.g.build.along(at,slot):
		if row.type not in ["wall","fence"] or row.hp<=0: continue
		var shape:Array=mode.g.build.shape(row)
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		if mode.g.build._gap_line(at,slot,a,b)>radius+float(shape[4]): continue
		var axis:=a.direction_to(b)
		var normal:=axis.orthogonal()
		if normal.dot(at-a)<0: normal=-normal
		for edge in [a,b]:
			var turn:Vector2=edge+(axis if edge==b else -axis)*(radius+.85)
			var pre:=turn+normal*(radius+.55)
			var post:=turn-normal*(radius+.55)
			if mode._fence_leg(at,pre,radius) and mode._fence_leg(pre,post,radius) and mode._fence_leg(post,slot,radius):
				return PackedVector2Array([pre,post,slot])
		break
	var route:PackedVector2Array=mode.g.siege._route(at,slot)
	var prev:=at
	var result:=PackedVector2Array()
	for point in route:
		if prev.distance_squared_to(point)<.25: continue
		if not mode._fence_leg(prev,point,radius): return PackedVector2Array()
		result.append(point)
		prev=point
	if not mode._fence_leg(prev,slot,radius): return PackedVector2Array()
	result.append(slot)
	return result

func guide(foe:Dictionary) -> bool:
	var g:Node=mode.g
	var at:Vector2=foe.at
	var old:Dictionary=foe.get("siege_target",{})
	if not old.is_empty() and old.hp<=0:
		release(foe)
		old={}
	if g.now<foe.choose_at or budget<=0: return not old.is_empty()
	budget-=1
	foe.choose_at=g.now+.55+.017*(int(foe.march_id)%9)
	var candidates:Array=[]
	for id in foe.attackers.keys():
		var row:Dictionary=g.build.records.get(id,{})
		if row.is_empty() or row.hp<=0 or foe.attackers[id]<g.now:
			foe.attackers.erase(id)
		else:
			candidates.append(row)
	if foe.attackers.is_empty(): foe.erase("attackers")
	candidates.sort_custom(func(a,b): return _score(a,old,at)<_score(b,old,at))
	for row in candidates:
		var center:=Vector2(row.x,row.z)
		var radius:=float(foe.stats.radius)
		var reach:=float(g.build.shape(row)[4])+radius+.08
		var nearest:=roundi((at-center).angle()*SLOTS/TAU)
		for offset in [0,1,-1,2]:
			var index:=posmod(nearest+int(offset),SLOTS)
			var key:="%s/%d"%[row.id,index]
			if owners.has(key) and owners[key]!=foe.id: continue
			var slot:=center+Vector2.RIGHT.rotated(index*TAU/SLOTS)*reach
			if g._blocked(slot,slot,0,radius,"",false): continue
			var route:=_path(at,slot,radius)
			if route.is_empty(): continue
			release(foe)
			foe.erase("arcade_detour")
			foe.siege_target=row
			foe.slot_key=key
			owners[key]=foe.id
			foe.raid_link=false
			foe.goal=slot
			foe.route=route
			foe.point=0
			return true
	release(foe)
	return false

func _score(row:Dictionary,old:Dictionary,at:Vector2) -> float:
	var distance:=at.distance_to(Vector2(row.x,row.z))
	return distance-.65 if row.id==old.get("id","") else distance
