extends RefCounted
## Position constraints after movement. Keep combat and knockback timers independent.
const CELL := 1.8
const HOST := 1
const ALLY := 2
const GUARD := 3

class Body:
	var at: Vector2
	var start: Vector2
	var radius: float
	var height: float
	var kind: int
	var actor: Dictionary
	var site: Dictionary

var bodies: Array[Body]=[]
var bins := {}
var count := 0
var pairs := PackedInt32Array()
var limit := 0.0

func add_body(at: Vector2, radius: float, height: float, kind: int, actor: Dictionary={}, site: Dictionary={}) -> void:
	if count==bodies.size(): bodies.append(Body.new())
	var b:=bodies[count]
	b.at=at
	b.start=at
	b.radius=radius
	b.height=height
	b.kind=kind
	b.actor=actor
	b.site=site
	count+=1

func candidates() -> void:
	bins.clear()
	pairs.clear()
	for i in count:
		var b:=bodies[i]
		var cell:=Vector2i((b.at/CELL).floor())
		for x in range(cell.x-1,cell.x+2):
			for y in range(cell.y-1,cell.y+2):
				var key:=Vector2i(x,y)
				if not bins.has(key): continue
				for j: int in bins[key]:
					var other:=bodies[j]
					var reach:=b.radius+other.radius+.18
					if absf(b.height-other.height)<1.32 and b.at.distance_squared_to(other.at)<reach*reach:
						pairs.append(j)
						pairs.append(i)
		if not bins.has(cell): bins[cell]=[]
		bins[cell].append(i)

func shift(g: Node3D, b: Body, delta: Vector2) -> bool:
	var dest:=b.at+delta
	if maxf(absf(dest.x),absf(dest.y))>limit and dest.length_squared()>b.at.length_squared(): return false
	if b.kind==GUARD:
		if not g.guarded_treasure._walk(b.site,b.actor,dest): return false
	elif g._blocked(b.at,dest,b.height,minf(.32,b.radius) if b.kind else float(b.actor.stats.radius)):
		return false
	b.at=dest
	return true

func _native(g: Node3D) -> bool:
	var kernel: RefCounted=g.siege.horde_kernel
	if not kernel or not kernel.has_method("solve_contacts"): return false
	if not g.build.storeys.slots.is_empty() or not g.battle_forge.combat.stones.is_empty(): return false
	var walls: Array=[]
	for row: Dictionary in g.build.records.values():
		if row.has("mount") or row.type=="parapet" or g.build.storeys.KITS.has(row.type): return false
		if row.hp>0 and not g.build.is_passable(row): walls.append(g.build.shape(row))
	var points:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	points.resize(count)
	meta.resize(count*3)
	for i in count:
		var b:=bodies[i]
		if b.kind==GUARD: return false
		points[i]=b.at
		meta[3*i]=b.radius
		meta[3*i+1]=b.height
		meta[3*i+2]=minf(.32,b.radius) if b.kind else float(b.actor.stats.radius)
	var solved: PackedVector2Array=kernel.solve_contacts(points,meta,limit,walls,g.buckets,g.resources)
	for i in count: bodies[i].at=solved[i]
	return true

func solve(g: Node3D) -> void:
	count=0
	limit=g.data.meta.limit
	if g.hp>0 and (not is_instance_valid(g.watchtower) or g.watchtower.climb.is_empty()):
		add_body(g.position_xz,.46,g.air,HOST)
	if g.crew.local_player and g.crew.hp>0: add_body(g.crew.at,.46,0,ALLY)
	if is_instance_valid(g.guarded_treasure) and g.guarded_treasure._phase_open():
		for site: Dictionary in g.guarded_treasure.sites:
			for guard: Dictionary in site.guards:
				if guard.hp>0: add_body(guard.at,.46,0,GUARD,guard,site)
	if g.siege.phase=="wave":
		for foe: Dictionary in g.siege.enemies:
			if foe.hp>0 and not foe.has("gust"):
				add_body(foe.at,foe.body_radius,foe.lift,0,foe)
	if count<2: return
	var weighted:bool=g.engineering!=null and g.engineering.lab.weighted
	if count<12 or weighted or not _native(g): _resolve(g,weighted)
	_commit(g)

func _resolve(g: Node3D, weighted: bool) -> void:
	candidates()
	for iteration in 4:
		var worst:=0.0
		for n in range(0,pairs.size(),2):
			var a:=bodies[pairs[n]]
			var b:=bodies[pairs[n+1]]
			var axis:=b.at-a.at
			var width:=a.radius+b.radius
			if axis.length_squared()>=width*width: continue
			var dist:=axis.length()
			var depth:=width-dist
			if depth<.001: continue
			worst=maxf(worst,depth)
			var normal:=axis/dist if dist>.0001 else Vector2.from_angle(pairs[n+1]*2.39996)
			var correction:=normal*minf(depth*.5,.135)
			var a_share:=1.0
			if weighted:
				var ma:float=g.engineering.lab.mass(a.kind,a.actor)
				var mb:float=g.engineering.lab.mass(b.kind,b.actor)
				a_share=2.0*mb/(ma+mb)
			var moved:=shift(g,a,-correction*a_share)
			if not shift(g,b,correction*(2.0-a_share) if moved else correction*2.0) and moved:
				shift(g,a,-correction*(2.0-a_share))
		if worst<.006: break
		if iteration==1 and worst>.15: candidates()

func _commit(g: Node3D) -> void:
	for i in count:
		var b:=bodies[i]
		if b.start==b.at: continue
		if b.kind==HOST:
			g.position_xz=b.at
			var normal:=b.start.direction_to(b.at)
			g.pace-=normal*minf(0.0,g.pace.dot(normal))*.65
		elif b.kind==ALLY:
			g.crew.at=b.at
			g.crew.model.position=Vector3(b.at.x,g.ground(b.at),b.at.y)
		else:
			b.actor.at=b.at
			var shift_xz:=b.at-b.start
			b.actor.node.position+=Vector3(shift_xz.x,g.ground(b.at)-g.ground(b.start),shift_xz.y)
