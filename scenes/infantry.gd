extends RefCounted
## One route, animation clock and attack order per squad. The other ranks
## have their own positions, wounds and XP. The route and missile target belong
## to the squad, even if a surviving soldier has to take the lead.

# Non-negative slots index visible followers in foe.formation.
const AREA := -2
const POINT := -1
const MAIN = preload("res://scenes/main_mode.gd")
# Widen both the marching files and their reservation grid. Otherwise
# squads converging at a gate would simply fill the new gaps.
const SPACING := 1.35
# Keep the space allocated to each marcher when the mesh gets smaller.
# Combat and navigation use the actual body, independent of this formation.
const MARCH_SPACING := SPACING * maxf(1., .80 / MAIN.ACTOR_SCALE)
const PITCH_MIN := 1.15 * SPACING
const THINK := .14
const MAX_CORRECTION := .52
var health := PackedInt32Array()
var slots := PackedVector2Array()
var velocity := PackedVector2Array()
var next_order := 0.0
var heading: Vector2
var last: Vector2
var drift := PackedVector2Array()
var member_hp: int
var reward_left: int

func deploy(raid: Node3D, foe: Dictionary, count: int) -> void:
	foe.initial_units=count
	foe.units=count
	member_hp=foe.hp
	foe.hp*=count
	reward_left=foe.reward
	heading=foe.march_axis
	next_order=raid.elapsed+THINK*fposmod(float(foe.march_id)*.618034,1.)
	last=foe.at
	var pitch:=maxf(PITCH_MIN,foe.body_radius*2.18*MARCH_SPACING)
	var column:=heading.orthogonal()
	var positions:=PackedVector2Array()
	for i in count-1:
		# Two shoulders, then staggered lines of three, tapering at the rear.
		var rank: int=(i+1)/3
		var offset:=float([0,1,-1][(i+1)%3]) + .22*sin(foe.march_id*3.7+i*2.8)
		var depth:=rank+.39*absf(offset)+.14*cos(foe.march_id+i*2.3)
		var slot:=Vector2(offset,depth)*pitch
		slots.append(slot)
		health.append(member_hp)
		velocity.append(Vector2.ZERO)
		drift.append(Vector2.ZERO)
		var spawn:=last+column*slot.x-heading*slot.y
		if blocked(raid.g,foe,spawn):
			spawn=last
		positions.append(spawn)
	foe.formation=positions

func blocked(g: Node3D, foe: Dictionary, p: Vector2) -> bool:
	if maxf(absf(p.x),absf(p.y))>=g.data.meta.limit: return true
	if foe.lift>1.: return false
	var r:=float(foe.stats.radius)
	return p.distance_squared_to(g.position_xz)<pow(g.MAIN.HERO_BODY+r,2) or g._blocked(p,p,0.,r,"",false)

# One-metre bins cover the interaction of the two widest ranks.
static func _clearance(foe: Dictionary) -> float:
	return clampf(float(foe.body_radius)+.09,.34,.50)

static func _cell(at: Vector2) -> Vector2i:
	return Vector2i((at/SPACING).round())

# Reserve shoulders in a sparse grid once per order, not once per frame.
# At a busy gate, spread into the adjacent files and then form deeper ranks.
# Stagger orders over the interval instead of planning 2,000 new places
# on a single tick. Expiry in siege time releases cells even after a kill.
static func spread(raid: Node3D, taken: Dictionary[Vector2i,float]) -> void:
	var now: float=raid.elapsed
	# Formations on crossing paths can claim different goals while walking
	# through each other. Sample one body per metre for local avoidance.
	var ground: Dictionary[Vector2i,Vector3]={}
	var air: Dictionary[Vector2i,Vector3]={}
	for foe: Dictionary in raid.enemies:
		if foe.hp<=0: continue
		taken[_cell(foe.at)]=now+THINK
		var size:=_clearance(foe)
		var at: Vector2=foe.at
		var nearby:=air if foe.lift>=1.32 else ground
		nearby[Vector2i(at.round())]=Vector3(at.x,at.y,size)
		if foe.has("squad"):
			for p: Vector2 in foe.formation:
				nearby[Vector2i(p.round())]=Vector3(p.x,p.y,size)
	for foe: Dictionary in raid.enemies:
		if foe.hp>0 and foe.has("squad") and now>=foe.squad.next_order:
			foe.squad._steer(raid.g,foe,taken,now,air if foe.lift>=1.32 else ground)

# Project the planned step away from occupied shoulders, keeping its
# tangential motion. Correct only this marcher, within its normal budget.
static func _avoid(p: Vector2, wish: Vector2, size: float, nearby: Dictionary[Vector2i,Vector3]) -> Vector2:
	var center:=Vector2i(p.round())
	var step:=wish.limit_length(MAX_CORRECTION)
	for y in range(center.y-1,center.y+2):
		for x in range(center.x-1,center.x+2):
			var peer: Vector3=nearby.get(Vector2i(x,y),Vector3.ZERO)
			if peer.z==0.: continue
			var diff:=p-Vector2(peer.x,peer.y)
			var d2:=diff.length_squared()
			if d2<.00001 or d2>1.: continue
			var d:=sqrt(d2)
			var away:=diff/d
			var minimum:=(size+peer.z-d)*.7
			step+=away*maxf(0.,minimum-away.dot(step))
	return step.limit_length(MAX_CORRECTION)

func _steer(g: Node3D, foe: Dictionary, taken: Dictionary[Vector2i,float], now: float, nearby: Dictionary[Vector2i,Vector3]) -> void:
	next_order=now+THINK
	var positions: PackedVector2Array=foe.formation
	var size:=_clearance(foe)
	var side:=heading.orthogonal()
	var at: Vector2=foe.at
	var forward:=heading*minf(.55*MAIN.MOVE_SPEED_SCALE,float(foe.stats.speed)*THINK)
	# Start with the previous file so that small changes of heading don't
	# reshuffle the ranks. After each turn ease the formation back together.
	for i in positions.size():
		var p:=positions[i]
		var slot:=slots[i]
		var base:=at+side*slot.x-heading*slot.y
		var sign_x:=1.0 if slot.x>=0 else -1.0
		var aim:=base
		var cell:=_cell(base)
		if taken.get(cell,-1.)>now or blocked(g,foe,base):
			for j in 18:
				var offset:=drift[i] if j==0 else Vector2(sign_x*float(j%5),float(j/5))*PITCH_MIN
				var candidate:=base+side*offset.x-heading*offset.y
				var key:=_cell(candidate)
				if taken.get(key,-1.)<=now and not blocked(g,foe,candidate):
					aim=candidate
					cell=key
					drift[i]=offset
					break
		else: drift[i]=Vector2.ZERO
		taken[cell]=next_order
		# Approach the reserved place gradually. Fold back behind the
		# point when a wall or a tree interrupts the direct path.
		var correction:=_avoid(p,aim-p,size,nearby)*MAIN.MOVE_SPEED_SCALE
		if blocked(g,foe,p+forward+correction):
			correction=(at-p).limit_length(.4)*MAIN.MOVE_SPEED_SCALE
			if blocked(g,foe,p+forward+correction):
				correction=-forward
		velocity[i]=correction/THINK

func advance(foe: Dictionary, dt: float) -> void:
	if slots.is_empty(): return
	var positions: PackedVector2Array=foe.formation
	var at: Vector2=foe.at
	var motion:=at-last
	last=at
	if motion.length_squared()>.00001:
		heading=heading.rotated(clampf(heading.angle_to(motion),-dt*3.,dt*3.))
	for i in slots.size():
		positions[i]+=motion+velocity[i]*dt
	foe.formation=positions

# The raid owns the total hit points (for target reservations and shields).
# A heal can only fill wounded slots; it cannot award a second kill.
func heal(foe: Dictionary, amount: int) -> void:
	for i in health.size():
		var gain:=mini(member_hp-health[i],amount)
		health[i]+=gain
		amount-=gain
		if amount<=0: break
	foe.hp=mini(foe.hp,member_hp*foe.units)

# The point fighter owns the balance of the shared health pool.
func body_hp(foe: Dictionary, slot: int) -> int:
	if slot>=0: return health[slot]
	var hp:=int(foe.hp)
	for value in health: hp-=value
	return hp

func _nearest(positions: PackedVector2Array, contact: Vector2) -> int:
	var nearest:=0
	var distance:=INF
	for i in positions.size():
		var d:=positions[i].distance_squared_to(contact)
		if d<distance:
			distance=d
			nearest=i
	return nearest

func hit(raid: Node3D, foe: Dictionary, amount: int, contact: Vector2, slot:=AREA) -> void:
	if amount<0:
		heal(foe,-amount)
		return
	var positions: PackedVector2Array=foe.formation
	while amount>0 and not health.is_empty():
		var index:=slot if slot>=0 else _nearest(positions,contact)
		var at:=positions[index]
		if slot==POINT:
			if body_hp(foe,POINT)>0: return
			# Keep the replacement's position and HP. The fallen point
			# fighter awards an orb and a death effect at the contact.
			at=foe.at
			foe.at=positions[index]
			last=foe.at
			foe.node.position=raid._world(foe.at,foe.lift)
		else:
			var hurt:=mini(amount,health[index])
			health[index]-=hurt
			amount-=hurt
			if health[index]>0: break
		var xp:=reward_left/int(foe.units)
		reward_left-=xp
		foe.units-=1
		health.remove_at(index)
		positions.remove_at(index)
		slots.remove_at(index)
		velocity.remove_at(index)
		drift.remove_at(index)
		raid.casualty(foe,at,xp)
		if slot!=AREA: break
	foe.formation=positions
	if foe.hp==0: foe.units=0
