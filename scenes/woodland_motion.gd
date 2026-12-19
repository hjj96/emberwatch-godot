extends RefCounted
## Purely additive. No orders, root transform, feet or collisions are written.
## Uses the resource trunk registry, never foliage, stumps or rock colliders.
const CELL := 2.8
const RANGE := 2.10
const FAR := 38.0 * 38.0
const UP := Vector2.UP

class Trunk:
	var resource: Dictionary
	var at: Vector2
	var base_y: float
	var clearance: float
	var bark: float
	var art: Node3D
	var ready := false

	func _init(row: Dictionary, point: Vector2, width: float) -> void:
		resource=row
		at=point
		clearance=width

	func visible(game: Node3D) -> bool:
		if int(resource.hp)<=0: return false
		if not ready:
			ready=true
			var id: String=resource.id
			base_y=game.ground(at)
			if game.meshes.has(id):
				art=game.meshes[id]
				# Narrow waist radius under the lower boughs, not the much
				# larger collision hull used to preserve player footing.
				var scale:=art.global_basis.get_scale()
				bark=.211*.5*(scale.x+scale.z)
				base_y=art.global_position.y
			else:
				var slot: Dictionary=game.data.slots.get(id,{})
				var parts: Array=slot.get("parts",[])
				if parts.is_empty(): return false
				var bit: Array=parts[0]
				art=game.batches.get(bit[0])
				if not is_instance_valid(art): return false
				var packed: Array=game.batch_matrices.get(bit[0],[])
				if int(bit[1])*16+15>=packed.size():
					art=null
					return false
				var scaled: Transform3D=art.global_transform*game._matrix(packed,int(bit[1])*16)
				var axes:=scaled.basis.get_scale()
				bark=(.211 if String(bit[0])=="RaidForestSpruce" else .93)*.5*(axes.x+axes.z)
				base_y=scaled.origin.y-(0.0 if String(bit[0])=="RaidForestSpruce" else axes.y*.5)
		return is_instance_valid(art) and art.is_visible_in_tree() and bark>.07

class Grove:
	var cells: Dictionary={}
	var offers:=0
	var visits:=0

	func add(shape: Array, rows: Dictionary) -> void:
		if shape[6]==null: return
		var id: String=shape[6]
		if not rows.has(id) or rows[id].type!="tree": return
		var p:=Vector2(shape[0],shape[1])
		# Survey once per registered round trunk, in the same source as
		# navigation/harvesting. Runtime woods use the exact same entry.
		if not p.is_equal_approx(Vector2(shape[2],shape[3])): return
		var row:=Trunk.new(rows[id],p,float(shape[4]))
		for x in range(floori((p.x-RANGE)/CELL),floori((p.x+RANGE)/CELL)+1):
			for z in range(floori((p.y-RANGE)/CELL),floori((p.y+RANGE)/CELL)+1):
				var key:=Vector2i(x,z)
				if not cells.has(key): cells[key]=[]
				cells[key].append(row)

	func candidates(at: Vector2) -> Array:
		return cells.get(Vector2i(floori(at.x/CELL),floori(at.y/CELL)),[])

	func near(at: Vector2) -> bool:
		return cells.has(Vector2i(floori(at.x/CELL),floori(at.y/CELL)))

var seed: int
var actor: Node3D
var parts: Dictionary
var free_hand: Node3D
var hand_root: Node3D
var hand_rest: Vector3
var last := Vector2.INF
var velocity := Vector2.ZERO
var probe_at := 0.0
var tree: Trunk
var spent: Trunk
var cooldown := 0.0
var side := 1.0
var brushing := false
var tool_side := false
var weight := 0.0
var reach := 0.0
var squeeze := 0.0
var gap_width := INF
var max_width := 1.48
var passage_side := 1.0
var passage_axis := Vector2.ZERO
var passage_a: Trunk
var passage_b: Trunk
var passages := 0
var peak := Vector3.INF
var touching := false
var contacts := 0
var allow_hand: bool
var near_range := 1.06
var chest: Node3D
var weapon: Node3D
var prior_free := Vector3.ZERO
var prior_body := Vector3.ZERO
var prior_tool := Vector3.ZERO
var applied := 0

func setup(rig: Node3D, joints: Dictionary, lane: int, spare := true) -> void:
	actor=rig
	parts=joints
	seed=lane
	allow_hand=spare
	if parts.has("BodyPivot"): chest=parts.BodyPivot[0]
	if parts.has("HandR"): weapon=parts.HandR[0]
	if parts.has("HandL"):
		free_hand=parts.HandL[0]
		hand_root=free_hand.get_parent_node_3d()
		hand_rest=parts.HandL[1]
		near_range=clampf(.76+absf(hand_rest.x)*hand_root.global_basis.get_scale().x,1.13,1.52)
		# Reachable width varies with each model's actual scale. At the
		# wider end simply brush one trunk rather than faking a corridor.
		var hand_span:=absf(hand_rest.x)*hand_root.global_basis.get_scale().x
		max_width=clampf(hand_span*2.0+.52,1.32,1.70)


# Two small side shelves avoid a second spatial lookup or all-pairs scan.
# Pick at most two near tips on each flank; compare at most four pairings.
func _scan(game: Node3D, nearby: Array, at: Vector2, axis: Vector2, speed: float, now: float) -> void:
	var grove: Grove=game.woodland
	grove.offers+=1
	var best: Trunk
	var score:=INF
	var one: Trunk
	var two: Trunk
	var other: Trunk
	var fourth: Trunk
	var first_rank:=INF
	var second_rank:=INF
	var other_rank:=INF
	var fourth_rank:=INF
	var forward_span:=clampf(.46+speed*.185,.67,1.47)
	for row: Trunk in nearby:
		grove.visits+=1
		var to:=row.at-at
		var ahead:=axis.dot(to)
		if ahead<-.19 or ahead>forward_span: continue
		var signed:=axis.cross(to)
		var flank:=absf(signed)
		if flank<maxf(.42,row.clearance+.16) or flank>near_range: continue
		if row==spent and now<cooldown: continue
		if not row.visible(game): continue
		var candidate:=flank+.16*absf(ahead)
		if candidate<score:
			score=candidate
			best=row
		var merit:=flank-row.bark+.36*absf(ahead-.32)
		if signed>=0.0:
			if merit<first_rank:
				two=one
				second_rank=first_rank
				one=row
				first_rank=merit
			elif merit<second_rank:
				two=row
				second_rank=merit
		else:
			if merit<other_rank:
				fourth=other
				fourth_rank=other_rank
				other=row
				other_rank=merit
			elif merit<fourth_rank:
				fourth=row
				fourth_rank=merit
	if not best: return
	var new_opening:=false
	if one and other and not passage_a:
		var pair_rank:=INF
		var mate:Trunk
		var pair:Trunk
		for i in 2:
			var a:=one if i==0 else two
			if not a: continue
			for j in 2:
				var b:=other if j==0 else fourth
				if not b: continue
				var diff:=b.at-a.at
				var along:=absf(axis.dot(diff))
				var width:=absf(axis.cross(diff))-a.bark-b.bark
				# Opposite sides alone are not a bottleneck: stems must
				# overlap at the shoulders in the direction of travel.
				if along>.82 or width>max_width or width<.61: continue
				var middle:=(a.at+b.at)*.5-at
				var rank:=width+along*.32+absf(axis.dot(middle)-.34)*.29
				if rank<pair_rank:
					pair_rank=rank
					pair=a
					mate=b
		if pair:
			new_opening=true
			passage_a=pair
			passage_b=mate
			passage_axis=axis
			gap_width=absf(axis.cross(pair.at-mate.at))-pair.bark-mate.bark
			var home:=hand_root.to_global(hand_rest)
			var free:=Vector2(home.x-at.x,home.z-at.y)
			# Dedicate the spare hand to the single reachable rail. The
			# weapon shoulder rotates back; neither hand is reassigned
			# when the corridor changes sides across consecutive frames.
			var spare:=pair if free.dot(pair.at-at)>free.dot(mate.at-at) else mate
			var armed:=mate if spare==pair else pair
			var lead:=pair if axis.dot(pair.at-at)<axis.dot(mate.at-at) else mate
			var pivot:=armed if absf(axis.dot(pair.at-mate.at))<.32 else lead
			var lateral:=Vector2.RIGHT.rotated(-actor.rotation.y)
			passage_side=1.0 if lateral.dot(pivot.at-at)>=0 else -1.0
			best=spare if allow_hand else armed
			passages+=1
	if not tree or new_opening:
		_choose(best,at)

func _choose(best:Trunk,at:Vector2)->void:
	tree=best
	var delta:=tree.at-at
	var lateral:=Vector2.RIGHT.rotated(-actor.rotation.y)
	side=1.0 if lateral.dot(delta)>=0.0 else -1.0
	var home:=hand_root.to_global(hand_rest)
	var free:=Vector2(home.x-at.x,home.z-at.y)
	tool_side=free.dot(delta)<=.09
	brushing=allow_hand and not tool_side
	if seed>=0 and posmod(seed*7,11)==2: brushing=false

func _gate(game:Node3D,at:Vector2,axis:Vector2,coasting:float)->float:
	if not passage_a: return 0.0
	if not passage_a.visible(game) or not passage_b.visible(game):
		_leave_gate()
		return 0.0
	var valid:=axis.dot(passage_axis)
	var mid:=(passage_a.at+passage_b.at)*.5-at
	var when:=passage_axis.dot(mid)
	if when<-.94 or mid.length_squared()>RANGE*RANGE or valid<.08:
		_leave_gate()
		return 0.0
	var ahead:=1.0-smoothstep(.15,1.46,when)
	var behind:=smoothstep(-.86,-.27,when)
	var centered:=1.0-smoothstep(.24,.62,absf(passage_axis.cross(mid)))
	var width:=lerpf(.72,1.0,1.0-smoothstep(max_width-.52,max_width,gap_width))
	return ahead*behind*centered*width*coasting*smoothstep(.22,.80,valid)

func _leave_gate()->void:
	passage_a=null
	passage_b=null
	passage_axis=Vector2.ZERO

func unapply_position() -> void:
	# The enemy rig's ordinary animation interpolates its *previous* joint
	# positions. Remove our last additive result first so it never feeds
	# itself back via the next frame's swing or extends the palm twice.
	if applied&1: free_hand.position=prior_free
	if applied&2: chest.position=prior_body
	if applied&4: weapon.position=prior_tool
	applied=0

func cancel(at: Vector2, now: float) -> void:
	last=at
	velocity=Vector2.ZERO
	if tree:
		spent=tree
		cooldown=now+.58
	tree=null
	weight=0.0
	reach=0.0
	squeeze=0.0
	brushing=false
	_leave_gate()
	touching=false
	peak=Vector3.INF

func apply(game: Node3D, at: Vector2, dt: float, now: float, clear: bool) -> void:
	if not clear:
		if tree or weight>.001 or squeeze>.001 or last!=at: cancel(at,now)
		return
	if dt<=0.0: return
	applied=0
	var offset:=at-last if last.is_finite() else Vector2.ZERO
	last=at
	if offset.length_squared()>maxf(.68,dt*11.4)**2:
		cancel(at,now)
		return
	var actual:=offset/maxf(.001,dt)
	velocity=velocity.lerp(actual,1.0-exp(-dt*26.0))
	var speed:=velocity.length()
	var axis:=velocity.normalized()
	var facing:=UP.rotated(-actor.rotation.y)
	var coasting:=smoothstep(.31,1.15,speed)*smoothstep(.26,.65,facing.dot(axis))
	if is_instance_valid(free_hand) and coasting>.04 and now>=probe_at and squeeze<.15 and (not tree or (not passage_a and weight<.13 and reach<.07)):
		probe_at=now+.080+float(posmod(seed*37,9))*.009
		var local: Array=game.woodland.candidates(at)
		if not local.is_empty(): _scan(game,local,at,axis,speed,now)
	var corridor:=_gate(game,at,axis,coasting)
	var envelope:=0.0
	var palm:=0.0
	var touch:=Vector3.INF
	if tree:
		if not tree.visible(game):
			# Withdraw straight away; the torso can settle separately.
			spent=tree
			tree=null
			reach=0.0
			peak=Vector3.INF
			touching=false
	if tree:
		var delta:=tree.at-at
		var ahead:=axis.dot(delta)
		var across:=absf(axis.cross(delta))
		var clearance:=1.0-smoothstep(near_range-.11,near_range+.24,across)
		var opening:=1.0-smoothstep(.22,clampf(.58+speed*.145,.84,1.46),ahead)
		var trailing:=smoothstep(-.89,-.30,ahead)
		envelope=opening*trailing*clearance*coasting
		if brushing and envelope>.03 and is_instance_valid(free_hand):
			# Hand samples a sliding surface point. Lead with the eyes; the
			# palm takes over near the side of the trunk, never past the back.
			var dir:=(-delta+axis*clampf(ahead*.49+.10,-.27,.41)).normalized()
			var hand_scale:=hand_root.global_basis.get_scale().x
			var edge:=tree.at+dir*(tree.bark+.148*hand_scale)
			var home:=hand_root.to_global(hand_rest)
			var aim_y:=clampf(home.y+.105*hand_scale,tree.base_y+.40,tree.base_y+1.00)
			touch=Vector3(edge.x,aim_y,edge.y)
			var travel:=hand_root.to_local(touch)-hand_rest
			var span:=1.0-smoothstep(.61,.78,travel.length())
			palm=(1.0-smoothstep(.14,.83,ahead))*smoothstep(-.58,-.18,ahead)*span*clearance*coasting
			if facing.dot(axis)<.72: palm*=smoothstep(.51,.72,facing.dot(axis))
		if ahead<-.91 or delta.length_squared()>RANGE*RANGE or (coasting<.03 and speed<.24) or (palm<=.003 and across>near_range+.20):
			spent=tree
			cooldown=now+.82
			tree=null
			if coasting<.03: _leave_gate()
	weight=lerpf(weight,envelope,1.0-exp(-dt*(21.0 if envelope>weight else 13.0)))
	squeeze=lerpf(squeeze,corridor,1.0-exp(-dt*(19.0 if corridor>squeeze else 11.8)))
	reach=lerpf(reach,palm,1.0-exp(-dt*(29.0 if palm>reach else 22.0)))
	if weight<.003 and reach<.003 and squeeze<.003:
		peak=Vector3.INF
		touching=false
		return
	if touch.is_finite(): peak=touch
	# Keep the world anchor only while the palm is in range; recovery
	# returns to base gait, so passing a trunk never tugs the rig backward.
	if is_instance_valid(free_hand) and peak.is_finite() and reach>.001:
		prior_free=free_hand.position
		applied|=1
		var goal:=hand_root.to_local(peak)
		free_hand.position=free_hand.position.lerp(hand_rest+(goal-hand_rest).limit_length(.75),clampf(reach*1.24,0.0,1.0))
		var local:=signf(hand_rest.x)
		free_hand.rotation+=Vector3(-.25,-local*.72,-local*.48)*reach
		var on_bark:=tree!=null and touch.is_finite() and palm>.58 and free_hand.global_position.distance_squared_to(touch)<.07*.07
		if on_bark and not touching: contacts+=1
		touching=on_bark
	else: touching=false
	if squeeze>.003 and is_instance_valid(free_hand) and allow_hand:
		if not applied&1:
			prior_free=free_hand.position
			applied|=1
		var inwards:=-signf(hand_rest.x)
		var tuck:=squeeze*(1.0-smoothstep(.16,.67,reach))
		free_hand.position+=Vector3(inwards*.24,.09,.13)*tuck
		free_hand.rotation+=Vector3(-.25,inwards*.31,-inwards*.49)*tuck
	var head: Array=parts.get("HeadPivot",[])
	var sign_around:=side*weight*(1.0-.82*squeeze)
	if is_instance_valid(chest):
		prior_body=chest.position
		applied|=2
		var local_x:=chest.get_parent_node_3d().global_basis.x.normalized().dot(Vector3(-facing.y,0,facing.x))
		var away:=sign_around*signf(local_x)
		var lead:=passage_side*signf(local_x)*squeeze
		# Single trunks get a small lean. Two close stems need a
		# distinct quarter-turn and compact, centered shoulder fold.
		chest.rotation.y+=away*.37+lead*.99
		chest.rotation.z+=away*.20+lead*.12
		chest.rotation.x+=weight*.092+squeeze*.144
		chest.position+=Vector3(-away*.105-lead*.043,-.083*weight-.087*squeeze,-.03*weight+.073*squeeze)
		if not head.is_empty():
			var eyes: Node3D=head[0]
			eyes.rotation.y-=away*(.65-.24*reach)+lead*.91
			eyes.rotation.z-=away*.17+lead*.10
			eyes.rotation.x+=.12*reach-.071*weight-squeeze*.085
	if (tool_side or squeeze>.003) and is_instance_valid(weapon):
		prior_tool=weapon.position
		applied|=4
		# Weapon remains palmed; on that flank draw it closer to the ribs,
		# never point it at the tree or animate it as an attacking strike.
		var inward: float=-signf(float(parts.HandR[1].x))
		var tuck:=weight*float(tool_side)*(1.0-.46*squeeze)
		weapon.position+=Vector3(inward*.24,.046,-.16)*tuck+Vector3(inward*.37,.12,.17)*squeeze
		weapon.rotation+=Vector3(-.39,inward*.28,inward*.52)*squeeze
		weapon.rotation.z+=inward*.275*tuck
