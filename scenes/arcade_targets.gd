extends RefCounted
## A push toward the hearth. Only nearby threats and structures blocking
## the approach are worth a diversion. Reservations belong to living foes.
const Reach=preload("res://scenes/enemy_reach.gd")
const MEMORY:=6.0
const SLOTS:=4
const DECISIONS:=3
var mode:Node
var owners:Dictionary={}
var budget:=0

func _init(arcade:Node) -> void:
	mode=arcade

func can_divert(foe:Dictionary) -> bool:
	return foe.family not in ["flyer","mage","guardian"] and not foe.carries_bow and not foe.thrower and not foe.warlord and not foe.get("lab",false)

# Nearest face cutting across the current line to the fire. Test the actual
# rotated panel, not its grid centre. The same cover matters to casters.
func blocker(at: Vector2, radius: float, reach: float) -> Dictionary:
	var builder: Node3D=mode.g.build
	var end:=at.move_toward(Vector2.ZERO,reach)
	var best: Dictionary={}
	var limit:=reach
	for row: Dictionary in builder.along(at,end):
		if row.hp<=0 or row.type not in mode.STRUCTURES or builder.is_passable(row): continue
		var shape: Array=builder.shape(row)
		var a:=Vector2(shape[0],shape[1])
		var b:=Vector2(shape[2],shape[3])
		if builder._gap_line(at,end,a,b)>float(shape[4])+radius: continue
		var face:=Reach.face(shape,at)
		if (at-face).dot(at)<=0.: continue
		var distance:=at.distance_to(face)
		if distance>limit: continue
		best=row
		limit=distance
	return best

func on_approach(at: Vector2, row: Dictionary) -> bool:
	var center:=Vector2(row.x,row.z)
	if center.length_squared()>=at.length_squared(): return false
	# Reject a long sideways chase, especially after passing the gun.
	return at.distance_to(center)+center.length()-at.length()<=2.7

func fired(foe:Dictionary,id:String) -> void:
	if foe.hp<=0 or id.is_empty() or not can_divert(foe): return
	if not foe.has("attackers"):
		foe.attackers={}
		foe.choose_at=mode.g.now+.012*(int(foe.march_id)%11)
	foe.attackers[id]=mode.g.now+MEMORY

# A column can see a gun directly in its way without first taking a shot.
# Stagger the short probes and use the same four slots as retaliation.
func survey(foe: Dictionary) -> void:
	if not foe.has("raid") or foe.has("attackers") or not can_divert(foe): return
	var at: Vector2=foe.at
	if mode.g.now<foe.get("survey_at",0.) or at.length_squared()<=foe.hearth_limit2: return
	foe.survey_at=mode.g.now+.35+.03*(int(foe.march_id)%7)
	if mode.g.build.nearby(at).is_empty(): return
	var obstacle:=blocker(at,foe.stats.radius+.32,4.)
	if obstacle.is_empty() or obstacle.type=="wall": return
	fired(foe,obstacle.id)
	foe.choose_at=mode.g.now

func artillery() -> void:
	var raid:Node=mode.g.siege
	for shot in raid.heavy.in_flight:
		if shot.start!=raid.elapsed: continue
		var radius:float=mode.g.build.upgrades.profile(shot.type,shot.branch).radius
		radius=(radius+.32*String(shot.extra).count("K"))*shot.get("area_scale",1.0)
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
	foe.probe_at=0.0
	foe.erase("bypass_until")

func destroyed(id:String) -> void:
	# Release even stunned or transformed attackers before the next decision.
	for foe in mode.g.siege.enemies:
		if not foe.has("attackers"): continue
		foe.attackers.erase(id)
		if foe.get("siege_target","")==id: release(foe)
		foe.choose_at=0.0

func reset() -> void:
	for foe in mode.g.siege.enemies:
		release(foe)
		foe.erase("attackers")
	owners.clear()

# The target itself can block a far slot. Check the corners of its footprint
# before trying the terrain route, which does not include player structures.
func _around_rig(at:Vector2,center:Vector2,slot:Vector2,radius:float) -> PackedVector2Array:
	var axis:=slot-center
	for dir in [1.0,-1.0]:
		var side:=axis.orthogonal()*float(dir)*1.25
		var corner:=center+axis+side
		if not mode._wall_leg(corner,slot,radius): continue
		if mode._wall_leg(at,corner,radius): return PackedVector2Array([corner,slot])
		var far:=center-axis+side
		if mode._wall_leg(at,far,radius) and mode._wall_leg(far,corner,radius):
			return PackedVector2Array([far,corner,slot])
	return PackedVector2Array()

func _path(at:Vector2,center:Vector2,slot:Vector2,radius:float) -> PackedVector2Array:
	if mode._wall_leg(at,slot,radius): return PackedVector2Array([slot])
	if (at-center).dot(slot-center)<(slot-center).length_squared():
		var around:=_around_rig(at,center,slot,radius)
		if not around.is_empty(): return around
	# Test the two shoulders of nearby panels before falling back to terrain A*.
	for row in mode.g.build.along(at,slot):
		if row.type!="wall" or row.hp<=0: continue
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
			if mode._wall_leg(at,pre,radius) and mode._wall_leg(pre,post,radius) and mode._wall_leg(post,slot,radius):
				return PackedVector2Array([pre,post,slot])
		break
	var route:PackedVector2Array=mode.g.siege._route(at,slot)
	var prev:=at
	var result:=PackedVector2Array()
	for point in route:
		if prev.distance_squared_to(point)<.25: continue
		if not mode._wall_leg(prev,point,radius): return PackedVector2Array()
		result.append(point)
		prev=point
	if not mode._wall_leg(prev,slot,radius): return PackedVector2Array()
	result.append(slot)
	return result

func guide(foe:Dictionary) -> bool:
	var g:Node=mode.g
	var at:Vector2=foe.at
	if g.siege._at_hearth(foe):
		release(foe)
		foe.erase("attackers")
		return false
	var old:String=foe.get("siege_target","")
	if old!="" and (foe.attackers.get(old,0.0)<=g.now or g.build.records.get(old,{}).get("hp",0)<=0):
		release(foe)
		old=""
	if g.now<foe.choose_at or budget<=0: return old!=""
	budget-=1
	foe.choose_at=g.now+.55+.017*(int(foe.march_id)%9)
	var candidates:Array=[]
	for id in foe.attackers.keys():
		var row:Dictionary=g.build.records.get(id,{})
		if row.is_empty() or row.hp<=0 or foe.attackers[id]<=g.now:
			foe.attackers.erase(id)
		elif not foe.has("raid") or on_approach(at,row):
			candidates.append(row)
	if foe.attackers.is_empty(): foe.erase("attackers")
	if foe.has("raid") and not candidates.is_empty():
		var obstacle:=blocker(at,foe.stats.radius,6.0)
		if not obstacle.is_empty():
			# Keep the existing wall approach. The column will use a nearby
			# gap, or attack the panel rather than chasing the gun behind it.
			if obstacle.type=="wall":
				release(foe)
				return false
			candidates=[obstacle]
	candidates.sort_custom(func(a,b): return _score(a,old,at)<_score(b,old,at))
	for row in candidates:
		var center:=Vector2(row.x,row.z)
		var radius:=float(foe.stats.radius)
		var reach:=float(g.build.shape(row)[4])+float(foe.tower_reach)
		var nearest:=roundi((at-center).angle()*SLOTS/TAU)
		for offset in [0,1,-1,2]:
			var index:=posmod(nearest+int(offset),SLOTS)
			var key:="%s/%d"%[row.id,index]
			if owners.has(key) and owners[key]!=foe.id: continue
			var slot:=center+Vector2.RIGHT.rotated(index*TAU/SLOTS)*reach
			if g._blocked(slot,slot,0,radius,"",false): continue
			var route:=_path(at,center,slot,radius)
			if route.is_empty(): continue
			release(foe)
			foe.erase("arcade_detour")
			foe.erase("bypass_until")
			# A forged rig already retains its tracked foe. Keep only the ID here.
			foe.siege_target=row.id
			foe.slot_key=key
			owners[key]=foe.id
			foe.raid_link=false
			foe.goal=slot
			foe.route=route
			foe.point=0
			return true
	release(foe)
	return false

func _score(row:Dictionary,old:String,at:Vector2) -> float:
	var distance:=at.distance_to(Vector2(row.x,row.z))
	return distance-.65 if row.id==old else distance
