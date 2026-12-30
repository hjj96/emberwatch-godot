extends RefCounted
## Plan the mover's own displacement. Every half-plane includes zero:
## a neighbour can constrain a step, never initiate one or push from behind.
const CELL := 2.4
const NO_PEERS := []
var cells: Dictionary={}
var cell_size:=CELL
var _widest:=0.0
var normals:=PackedVector2Array()
var ceilings:=PackedFloat64Array()

func begin(enemies: Array) -> void:
	cells.clear()
	_widest=0.0
	for e: Dictionary in enemies:
		_widest=maxf(_widest,float(e.crowd_radius))
	cell_size=maxf(CELL,2.0*_widest+.42)
	for e: Dictionary in enemies:
		if e.hp<=0 or e.has("gust"): continue
		var pos: Vector2=e.at
		var key:=Vector2i((pos/cell_size).floor())
		if not cells.has(key): cells[key]=[]
		cells[key].append(e)
		e.walk_origin=pos

# The contact solver can alternate between a tiny sideways slide and zero.
# Face the intended route at a standstill and the actual step at walking
# speed. Limit only marching turns, before both rigs' existing yaw easing.
static func facing(foe: Dictionary, intended: Vector2, step: Vector2, dt: float) -> Vector2:
	var speed:=step.length()/maxf(dt,.001)
	var travel:=intended
	if speed>=.65:
		travel=step.normalized()
	elif speed>.10:
		travel=intended.slerp(step.normalized(),smoothstep(.10,.65,speed))
	var along:=Vector2.UP.rotated(-float(foe.node.rotation.y))
	if foe.family=="guardian": along=-along
	var arc:=lerpf(.26,.57,smoothstep(.10,1.65,speed))
	if foe.body_radius>.48: arc*=.82
	# Long legs trace a much wider arc for the same change of heading.
	arc=minf(arc,.38/maxf(foe.silhouette_radius,.1))
	# The two legacy heavy rigs step around a wide diagonal or a pair
	# of stone boots. Allow the time to transfer support before turning further.
	if foe.family=="brute": arc=minf(arc,.17)
	elif foe.family=="guardian": arc=minf(arc,.21)
	var angle:=along.angle_to(travel)
	return travel if absf(angle)<=arc else along.rotated(signf(angle)*arc)

func plan(foe: Dictionary, from: Vector2, wish: Vector2, dt: float) -> Vector2:
	var speed:=wish.length()
	if speed<.00001: return Vector2.ZERO
	var cell:=Vector2i((from/cell_size).floor())
	var radius: float=foe.crowd_radius
	var lift: float=foe.lift
	var body: float=foe.body_radius
	var origin2:=from.length_squared()
	# Filter before reading neighbours' dictionaries. The grid fits two
	# of the widest bodies, but a small mover cannot reach that far.
	var reach:=radius+_widest+.42
	var reach2:=reach*reach
	var axis:=wish/speed
	if foe.point<foe.route.size() and not foe.has("bypass_heading"):
		var heading:=from.direction_to(foe.route[foe.point])
		if heading.dot(axis)>.7: axis=heading
	var side:=Vector2(-axis.y,axis.x)
	var steer:=0.0
	var pace:=1.0
	normals.clear()
	ceilings.clear()
	for z in range(cell.y-1,cell.y+2):
		for x in range(cell.x-1,cell.x+2):
			for peer: Dictionary in cells.get(Vector2i(x,z),NO_PEERS):
				var pos: Vector2=peer.at
				var diff:=pos-from
				var d2:=diff.length_squared()
				if d2>reach2 or d2<.00000001: continue
				var range_sum:=radius+float(peer.crowd_radius)
				if d2>(range_sum+.42)*(range_sum+.42) or absf(lift-peer.lift)>=1.32 or peer.hp<=0: continue
				if is_same(foe,peer): continue
				var d:=sqrt(d2)
				var n:=diff/d
				var ahead:=axis.dot(n)
				var hard:=body+float(peer.body_radius)+.045
				var gap:=maxf(0.0,d-hard)
				# Reserve room for the actor nearer the objective to turn.
				# The next rank brakes early instead of wedging both shoulders.
				var follows:=origin2>pos.length_squared()
				var other: Vector2=peer.get("walk_velocity",Vector2.ZERO)
				if follows:
					var room:=gap-(.20 if hard<1.0 else .31)
					var bound:=maxf(0.0,other.dot(n))*dt*.95+maxf(0.0,room)*dt*9.0
					gap=minf(gap,bound)
				if gap<speed:
					normals.append(n)
					ceilings.append(gap)
				if ahead<-.25: continue
				var across:=side.dot(n)
				if d<range_sum:
					steer-=across*clampf((range_sum-d)*2.8,0.0,.62)
				if ahead>.35 and d<range_sum+.34:
					var approach:=maxf(0.0,other.dot(n))*dt+maxf(0.0,d-range_sum)*dt*6.0
					var closing:=clampf(ahead-approach/speed,0.0,1.0)
					pace=minf(pace,1.0-.1*closing*closing)
	var step:=(axis+side*clampf(steer,-.56,.56)).normalized()*speed*pace
	return clip(step,axis)

# Closest allowed velocity on the boundary of each violated plane, clipped
# against all earlier planes. Zero is always feasible, even inside a queue.
func clip(wish: Vector2, axis: Vector2) -> Vector2:
	var step:=wish
	for i in normals.size():
		var n:=normals[i]
		var max_dot:=ceilings[i]
		if step.dot(n)<=max_dot+.000001: continue
		var origin:=n*max_dot
		var tangent:=n.orthogonal()
		var high:=sqrt(maxf(0.0,wish.length_squared()-max_dot*max_dot))
		var low:=-high
		for j in i:
			var denom:=tangent.dot(normals[j])
			var room:=ceilings[j]-origin.dot(normals[j])
			if denom>.000001: high=minf(high,room/denom)
			elif denom<-.000001: low=maxf(low,room/denom)
		step=origin+tangent*clampf(wish.dot(tangent),low,high)
	if step.dot(axis)<.00001: return Vector2.ZERO
	return step

func straight(wish: Vector2) -> Vector2:
	var ratio:=1.0
	for i in normals.size():
		var along:=wish.dot(normals[i])
		if along>ceilings[i]: ratio=minf(ratio,ceilings[i]/along)
	return wish*ratio
