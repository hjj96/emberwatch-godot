extends SceneTree
# Boots the real title/Normal session; inputs use its usual attack and E bindings.
var failures:=PackedStringArray()
var captures:=""
var pass_count:=0

func _initialize() -> void: call_deferred("_run")

func check(ok:bool,text:String) -> void:
	if ok: pass_count+=1
	else:
		failures.append(text)
		push_error(text)

func key(g:Node3D, code:Key, shift:=false) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=true
	event.shift_pressed=shift
	g._unhandled_input(event)

func step(g:Node3D, seconds:float) -> void:
	for k in ceili(seconds/.0167): g.tick(.0167,Vector2.ZERO)

func swing(g:Node3D,yaw:float) -> void:
	g.yaw=yaw
	var click:=InputEventMouseButton.new()
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=true
	g._unhandled_input(click)
	click.pressed=false
	g._input(click)
	step(g,.46)

func grab(name:String) -> void:
	if captures=="" or DisplayServer.get_name()=="headless": return
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(captures.path_join(name+".png"))==OK,"save "+name)

func look(g:Node3D,site:Dictionary,dir:Vector2) -> void:
	var base:=ground_vec(g,site.at)
	var target:=base+Vector3.UP*.79
	var eye:=base+Vector3(dir.x*5.7,4.0,dir.y*5.7)
	for angle in [0.42,-.42,0.0,1.05,-1.05,1.60,-1.60,PI]:
		var d:=dir.rotated(angle)
		var proposal:=base+Vector3(d.x*5.7,4.0,d.y*5.7)
		var clear:=true
		for i in range(2,20):
			var test:=target.lerp(proposal,float(i)/20.0)
			var q:=Vector2(test.x,test.z)
			if g._blocked(q,q,test.y-g.ground(q),.48,"",false):
				clear=false
				break
		if clear:
			eye=proposal
			break
	g.cam.position=eye
	g.cam.look_at(target,Vector3.UP)
	g.actor.position=ground_vec(g,g.position_xz)
	g.garrison.tick(.01)
	g._update_hud()

func ground_vec(g:Node3D,at:Vector2) -> Vector3:
	return Vector3(at.x,g.ground(at),at.y)

func near(g:Node3D,site:Dictionary) -> Vector2:
	for i in range(16):
		var at:Vector2=site.at+Vector2.RIGHT.rotated(i*TAU/16)*1.80
		if g._blocked(at,at,0.0,.38,"",false): continue
		if absf(g.ground(at)-g.ground(site.at))>.54: continue
		if not g.guarded_treasure._site_near(at).is_empty(): return at
	return Vector2.INF

func clear_attack_origin(g:Node3D,foe:Dictionary) -> Vector2:
	var target:Vector2=foe.at
	for i in range(16):
		var at:=target+Vector2.RIGHT.rotated(i*TAU/16)*2.46
		if g._blocked(at,at,0.0,.39,"",false): continue
		if absf(g.ground(at)-g.ground(target))>.55: continue
		if g.guarded_treasure._clear(at,target): return at
	return Vector2.INF

func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="): captures=arg.trim_prefix("--capture=")
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id in ["compact","frontier"]:
		fort._open_live(map_id)
		var g:Node3D=fort.session
		g.set_physics_process(false)
		await process_frame
		g._set_play_focus(true)
		var system:Node3D=g.guarded_treasure
		check(is_instance_valid(system) and system.sites.size()==2,map_id+" two actual Normal sites")
		if not is_instance_valid(system):
			quit(1)
			return
		var initial_stock:Dictionary=g.stock.duplicate()
		var forest:Node3D=g.raid_forest
		var encroached:=0
		for id in forest.trees+forest.outcrops:
			var row:Dictionary=g.resources[id]
			if forest._treasure_reserved(Vector2(row.x,row.z)): encroached+=1
		check(encroached==0,map_id+" generated trees/quarry do not occupy chest or sentry footprints")
		for site:Dictionary in system.sites:
			var id:String=site.id
			var approach:=near(g,site)
			check(approach.is_finite(),id+" reachable chest")
			if not approach.is_finite(): continue
			check(Vector2(site.at).length()>16.0,id+" outside yard")
			for portal:Dictionary in g.data.meta.portals:
				check(Vector2(site.at).distance_to(Vector2(portal.x,portal.z))>12.5,id+" away from portal")
			g.position_xz=approach
			step(g,.08)
			look(g,site,Vector2(site.at).direction_to(approach))
			var coins:int=g.progress.coins
			var bag:Dictionary=g.bag.duplicate()
			check(system.hint(approach).contains("Стражи:"),id+" actual locked hint")
			key(g,KEY_F)
			check(not site.claimed and g.bag==bag and g.progress.coins==coins,id+" F locked")
			for foe:Dictionary in site.guards:
				var pos:Vector2=foe.home
				check(not g._blocked(pos,pos,0.0,.30,"",false),id+" guards have noncolliding posts "+String(foe.id))
			await grab(id+"-01-guarded")
			if id in ["pine-cairn","watchfort"]:
				var first:Dictionary=site.guards[0]
				var near_foe:=Vector2.INF
				for i in range(16):
					var p:Vector2=first.at+Vector2.RIGHT.rotated(i*TAU/16)*1.35
					if not g._blocked(p,p,0.0,.37,"",false) and system._clear(p,first.at) and absf(g.ground(p)-g.ground(first.at))<.55:
						near_foe=p
						break
				check(near_foe.is_finite(),id+" walk up to guard")
				if near_foe.is_finite():
					g.position_xz=near_foe
					var hp:int=g.hp
					step(g,.19)
					check(g.hp==hp,id+" no instant hit before windup")
					step(g,.48)
					check(g.hp<hp,id+" actual skeleton wound in prep")
					g.position_xz=Vector2(0,6)
					var after:int=g.hp
					step(g,3.9)
					check(g.hp==after,id+" cannot hit hero back in camp")
					for guard:Dictionary in site.guards:
						check(Vector2(guard.at).distance_to(site.at)<=system.LEASH,id+" strict leash")
			for foe:Dictionary in site.guards:
				var attempts:=0
				while foe.hp>0 and attempts<5:
					var stance:=clear_attack_origin(g,foe)
					check(stance.is_finite(),id+" axe stance")
					if not stance.is_finite(): break
					g.position_xz=stance
					var to:Vector2=g.position_xz.direction_to(foe.at)
					if attempts==0 and foe==site.guards[0]:
						var before:int=foe.hp
						swing(g,system._bearing(-to))
						check(foe.hp==before,id+" no hit facing away")
						stance=clear_attack_origin(g,foe)
						if not stance.is_finite(): break
						g.position_xz=stance
						to=g.position_xz.direction_to(foe.at)
					swing(g,system._bearing(to))
					attempts+=1
				check(foe.hp==0,id+" guard defeated by live axe")
			g.position_xz=approach
			g.message_until=-1
			look(g,site,Vector2(site.at).direction_to(approach))
			check(system.hint(approach).begins_with("F"),id+" live prompt unlocks")
			if id in ["pine-cairn","watchfort"]: await grab(id+"-02-unsealed")
			key(g,KEY_F,true)
			check(not site.claimed,id+" shift-F doesn't take loot")
			key(g,KEY_F)
			check(site.claimed and g.progress.coins==coins+int(site.reward.coins),id+" claim pays correct coins")
			for r in ["wood","stone","shard"]: check(g.bag[r]==int(bag[r])+int(site.reward.get(r,0)),id+" reward to bag "+r)
			check(g.stock==initial_stock,id+" separate from shared stock")
			key(g,KEY_F)
			check(g.progress.coins==coins+int(site.reward.coins) and g.events.filter(func(x):return x.kind=="treasure_claim" and x.id==id).size()==1,id+" anti-duplicate")
			check(g.siege.phase=="prep" and g.siege.enemies.is_empty() and g.siege.kills==0,id+" isolate from siege")
			if id in ["pine-cairn","watchfort"] and captures!="":
				await create_timer(.87).timeout
				g._say("Клад забран · "+system._loot(site))
				g._update_hud()
				g.guarded_treasure.tick(.0167)
				await grab(id+"-03-open")
		var prepared:int=g.events.filter(func(e):return e.kind=="treasure_claim").size()
		g.siege.phase="wave"
		g.guarded_treasure.tick(.1)
		g.siege.phase="prep"
		g.guarded_treasure.tick(.1)
		check(system.sites.all(func(s):return s.claimed and system._alive(s)==0) and g.events.filter(func(e):return e.kind=="treasure_claim").size()==prepared,map_id+" no loot/guards reset between waves")
		var chest:Dictionary=g.data.meta.chest
		g.position_xz=Vector2(chest.x,chest.z)
		var wood:int=g.stock.wood
		key(g,KEY_F)
		check(g.bag.wood==0 and g.stock.wood>=wood,map_id+" usual deposit still works")
		print("TREASURE ",map_id," checks=",pass_count," errors=",failures.size())
		fort._leave_live()
		await process_frame
		fort._open_live(map_id)
		var restarted:Node3D=fort.session.guarded_treasure
		check(restarted.sites.all(func(s):return not s.claimed and restarted._alive(s)==s.guards.size()),map_id+" new run brings new expedition")
		fort._leave_live()
		await process_frame
		for mode in ["creator","fort_test","orc_tide"]:
			fort._open_live(map_id,mode,true)
			check(not is_instance_valid(fort.session.guarded_treasure),map_id+" "+mode+" unchanged")
			fort._leave_live()
			await process_frame
	print("TREASURE SUMMARY checks=",pass_count," errors=",failures.size())
	quit(0 if failures.is_empty() else 1)
