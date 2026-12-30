extends RefCounted
## Choose a free slot before the first frame, without moving the group already
## on the field. Only a scheduled pack or an F3 batch asks for this behaviour.
const GATE_RANGE := 4.5
const LAB_RANGE := 13.0

static func place(g: Node3D, foe: Dictionary, forest: Dictionary) -> Vector2:
	var origin: Vector2=foe.at
	var range_m:=LAB_RANGE if foe.has("lab") else GATE_RANGE
	var near:=PackedVector4Array()
	for peer: Dictionary in g.siege.enemies:
		if peer.hp<=0 or absf(foe.lift-peer.lift)>=1.32: continue
		var spacing: float=foe.crowd_radius+peer.crowd_radius
		if origin.distance_squared_to(peer.at)>pow(range_m+spacing,2): continue
		var contact: float=foe.body_radius+peer.body_radius
		near.append(Vector4(peer.at.x,peer.at.y,spacing*spacing,contact*contact))
	if g.hp>0 and absf(foe.lift-g.air)<1.32:
		var gap:=pow(foe.silhouette_radius+g.MAIN.HERO_BODY,2)
		near.append(Vector4(g.position_xz.x,g.position_xz.y,gap,gap))
	var end: Vector2=forest.get("neck",foe.goal)
	var pad:=maxf(.52,foe.stats.radius)
	if _room(origin,near)==2 and not g._blocked(origin,origin,0,pad,"",false):
		return origin

	# Try the shoulders first, then stagger the next ranks. A tight mouth
	# may sacrifice the extra air gap but never the solid collision core.
	var side:=origin.direction_to(end).orthogonal()
	if side.is_zero_approx(): side=Vector2.RIGHT
	if foe.march_id%2: side=-side
	var fallback:=Vector2.INF
	var step:=clampf(foe.crowd_radius*1.1,.65,1.0)
	for ring in range(1,ceili(range_m/step)+1):
		var radius:=minf(ring*step,range_m)
		for j in 6*ring:
			var angle:=PI*(float(j/2)/(3*ring)+float(j%2))
			var at:=origin+side.rotated(angle)*radius
			var room:=_room(at,near)
			if room==0 or (room==1 and fallback.is_finite()): continue
			if forest.is_empty():
				if not g.raid_forest._clear(at,pad): continue
			elif not g.raid_forest._link(at,end,pad): continue
			fallback=at
			if room==2: break
		if fallback.is_finite() and _room(fallback,near)==2: break
	if not fallback.is_finite(): return Vector2.INF
	foe.at=fallback
	foe.node.position=g.siege._world(fallback,0.0)
	foe.node.rotation.y=g.siege._yaw(fallback.direction_to(end))
	return fallback

# Only compare candidates to actors close enough to affect the search.
static func _room(at: Vector2, near: PackedVector4Array) -> int:
	var room:=2
	for peer in near:
		var d:=at.distance_squared_to(Vector2(peer.x,peer.y))
		if d<peer.w: return 0
		if d<peer.z: room=1
	return room
