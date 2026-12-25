extends SceneTree
## Verify real ballista combat timing and visuals' authoritative recoil event.
const AIM = preload("res://tests/aim_fixture.gd")
var failed := false
func _initialize() -> void: _run.call_deferred()

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in [preload("res://scenes/main_mode.gd").MAP_ID]:
		fort.menu.mode_buttons["arcade_horde"].pressed.emit()
		var g: Node3D=fort.session
		g.updating=false
		var b: Node3D=g.siege
		var slot: Dictionary={}
		for p in [Vector2(4,4),Vector2(-4,4),Vector2(4,-4),Vector2(-4,-4),Vector2(6,4)]:
			g.position_xz = p + Vector2.DOWN*2.7
			var plan: Dictionary = g.build.snap("turret",p,0)
			if g.build._placement(plan,"",false)!="": continue
			g.build._finish_ground(plan,false)
			slot=plan
			break
		if slot.is_empty(): push_error(map_id+" has no tower slot"); failed=true; continue
		var fired:=Vector2(slot.x,slot.z)
		var aim:=Vector2.INF
		var near_wall: Dictionary
		var far_wall: Dictionary
		# Two walls of the same height cross the lane. The elevated bolt
		# passes over the first and would strike the one nearest the orc.
		for i in 4:
			var axis:=Vector2.RIGHT.rotated(TAU*i/4)
			var side:=axis.orthogonal()
			var candidate:=fired+axis*8+side
			near_wall=g.build.snap("wall",fired+axis*2+side,(i+1)%2)
			far_wall=g.build.snap("wall",fired+axis*6+side,(i+1)%2)
			if g.build._placement(near_wall,"",false)!="" or g.build._placement(far_wall,"",false)!="": continue
			var muzzle: Vector3=b.ForgeMotion.muzzle(slot,fired.direction_to(candidate))
			var target: Vector3=b._world(candidate,.93)
			if not g._blocked(candidate,candidate,0,.40) and b.projectile_clear(muzzle,target,slot.id):
				aim=candidate
				break
		if not aim.is_finite(): push_error(map_id+" has no visible line"); failed=true; continue
		g.build._finish_ground(near_wall,false)
		g.build._finish_ground(far_wall,false)
		b.begin()
		b._spawn({"portal":0,"type":"orc","x":aim.x,"z":aim.y,"hp":100})
		var enemy: Dictionary=b.enemies.back()
		var blocked: bool=b._target(slot).is_empty()
		blocked=blocked and not AIM.wait_for_shot(b,slot,.016) and b.arcade_volley.bolts.is_empty() and b.arcade_volley.remaining(enemy)==enemy.hp
		if not blocked:
			push_error("Ballista targeted through the far wall")
		var removed: bool=b.dismantle(far_wall)
		var chosen: Dictionary=b._target(slot)
		var ok: bool=blocked and removed and not chosen.is_empty() and chosen.id==enemy.id
		ok=ok and AIM.wait_for_shot(b,slot,.016) and enemy.hp==100 and b.arcade_volley.bolts.size()==1
		b.arcade_volley.tick(.03)
		ok=ok and enemy.hp==100
		for i in 30:
			b.elapsed+=.016
			b.arcade_volley.tick(.016)
			if enemy.hp<100: break
		ok=ok and enemy.hp==80 and enemy.has("axe_recoil") and b.arcade_volley.bolts.is_empty() and slot.ammo==6 and near_wall.hp>0
		var hit: Dictionary=g.events.back()
		ok=ok and hit.kind=="arcadeBoltHit" and hit.target==enemy.id
		print("ARCADE VOLLEY ",map_id," damage=",100-enemy.hp," recoil=",enemy.has("axe_recoil")," ammo=",slot.ammo," ok=",ok)
		if not ok: failed=true
		fort._leave_live()
		await process_frame
	quit(1 if failed else 0)
