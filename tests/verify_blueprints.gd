extends SceneTree

var failures: PackedStringArray=[]
func _initialize() -> void: call_deferred("_run")
func check(ok: bool, why: String) -> void:
	if not ok: failures.append(why)

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in ["compact","frontier"]:
		fort._open_live(map_id)
		var g: Node3D=fort.session
		g.updating=false
		var b: Node3D=g.build
		var at:=Vector2(1,-8)
		g.position_xz=at+Vector2.DOWN*2.35
		# A vacant second seat must not block a plan or its completion.
		g.crew.at=at
		var inventory: Dictionary=g.stock.duplicate()
		var old_slots: Dictionary=b.items.duplicate()
		var old_coll: bool=b.blocking(at+Vector2.DOWN*.6,at,.1,.33,false)
		var plan: String=b.stake_blueprint("wall",at,0)
		check(plan!="",map_id+": wall could not be staked")
		if plan=="":
			fort._leave_live()
			continue
		var draft: Dictionary=b.blueprints[plan]
		check(g.stock==inventory and b.items==old_slots and b.records.is_empty(),map_id+": draft created live topology or charged resources")
		check(not old_coll and not b.blocking(at+Vector2.DOWN*.6,at,.1,.33,false),map_id+": ghost blocks movement")
		check(b.stake_blueprint("wall",at,0)=="",map_id+": overlapping blueprint")
		var bag: Dictionary={"wood":8,"stone":8}
		check(not b.blueprint_action(at+Vector2.DOWN*5.0,bag),map_id+": far interaction")
		check(b.blueprint_action(g.position_xz,bag) and bag.wood==7 and int(draft.paid.wood)==1,map_id+": partial transfer")
		check(b.records.is_empty() and draft.paint.albedo_color.a>.30,map_id+": partial transfer finished early or did not show visual progress")
		# Last part is delivered while the player stands inside the footprint.
		# The final validator rejects the solid until the player steps away.
		g.position_xz=at
		check(b.contribute_blueprint(plan,bag,8)==3 and b.blueprints.has(plan) and b.records.is_empty(),map_id+": readiness ignored occupied footprint")
		g.position_xz=at+Vector2.DOWN*2.35
		check(b._complete_blueprint(plan) and not b._complete_blueprint(plan),map_id+": complete exactly once")
		check(b.records.size()==1 and int(b.records.values()[0].hp)==220 and bag.wood==6 and bag.stone==6,map_id+": model/cost")
		check(b.blocking(at+Vector2.DOWN*.6,at,.1,.33,false),map_id+": completed wall lacks collision")
		check(b.stake_blueprint("wall",at,0)=="",map_id+": overlap with finished wall")
		check(g.stock==inventory and b.items==old_slots,map_id+": secondary charge")
		# Stack structural plans on the exact native snapped floor datum.
		g.progress.camp_level=3
		var spot:=Vector2.INF
		for p in [Vector2(8,4),Vector2(-8,4),Vector2(6,4),Vector2(8,0),Vector2(-8,0),Vector2(6,-4),Vector2(-6,-4)]:
			g.position_xz=p+Vector2.DOWN*2.5
			if b._blueprint_reason(b.snap("frame",p,0))=="":
				spot=p
				break
		check(spot!=Vector2.INF,map_id+": no legal two-storey test location")
		if spot!=Vector2.INF:
			g.position_xz=spot+Vector2.DOWN*2.5
			var kit:= {"wood":80,"stone":80}
			for level in [1,2]:
				b.storeys.story=level
				for kind in ["frame","deck"]:
					var part: String=b.stake_blueprint(kind,spot,0)
					check(part!="",map_id+": cannot stake "+kind+" "+str(level))
					if part!="": check(b.contribute_blueprint(part,kit,9)>0 and not b.blueprints.has(part),map_id+": cannot complete "+kind+" "+str(level))
			b.mounts.enabled=true
			var turret: String=b.stake_blueprint("turret",spot,0)
			check(turret!="",map_id+": elevated draft rejected")
			if turret!="":
				b.storeys.story=1
				b.mounts.enabled=false
				check(b.contribute_blueprint(turret,kit,10)==7 and not b.blueprints.has(turret),map_id+": mount did not survive changing selected floor")
				var rig: Dictionary=b.records.values()[-1]
				check(rig.type=="turret" and absf(float(rig.get("mount_y",-99))-b.storeys.datum-2*b.storeys.HEIGHT)<.01,map_id+": wrong artillery elevation")
		print("BLUEPRINT ",map_id," completed=",b.records.size()," pending=",b.blueprints.size())
		fort._leave_live()
		await process_frame
	for failure in failures: push_error(failure)
	quit(0 if failures.is_empty() else 1)
