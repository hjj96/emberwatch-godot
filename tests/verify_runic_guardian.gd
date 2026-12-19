extends SceneTree
var failures:=0
func _initialize() -> void: call_deferred("_run")

func check(ok:bool, message:String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _run() -> void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for id in ["compact","frontier"]:
		fort._open_live(id)
		var g:Node3D=fort.session
		g.set_physics_process(false)
		await process_frame
		var system:Node3D=g.guarded_treasure
		var found:Array=[]
		for s:Dictionary in system.sites:
			for enemy:Dictionary in s.guards:
				if enemy.runic: found.append([s,enemy])
		check(found.size()==1,id+" exactly one rare guardian")
		if found.size()!=1: continue
		var site:Dictionary=found[0][0]
		var foe:Dictionary=found[0][1]
		var actor:Node3D=foe.node
		for clip in [&"Idle",&"Walk",&"CrossStrike",&"GroundSlam",&"HitReact",&"Collapse"]:
			check(actor.player.has_animation(clip),id+" clip "+clip)
		var start:Vector2=foe.at
		var attack:=Vector2.INF
		for i in range(32):
			var p:=start+Vector2.RIGHT.rotated(i*TAU/32)*1.58
			if not g._blocked(p,p,0.0,.38,"",false) and absf(g.ground(p)-g.ground(start))<.55 and system._clear(p,start):
				attack=p
				break
		check(attack.is_finite(),id+" reachable approach")
		if not attack.is_finite(): continue
		g.position_xz=attack
		site.alert=true
		var health:int=g.hp
		actor.tick(system,site,foe,attack,.02)
		check(actor.state==&"CrossStrike" and g.hp==health,id+" clear windup")
		g.now=actor.impact_at-.01
		actor.tick(system,site,foe,attack,.02)
		check(g.hp==health,id+" no early damage")
		g.now=actor.impact_at+.01
		actor.tick(system,site,foe,attack,.02)
		var after:int=g.hp
		check(after<health,id+" strike hits on beat")
		g.now+=.02
		actor.tick(system,site,foe,attack,.02)
		check(g.hp==after,id+" strike pays once")
		g.now=actor.ready_at+.10
		actor.tick(system,site,foe,attack,.02)
		check(actor.state==&"GroundSlam",id+" next attack uses slam")
		g.now=actor.impact_at+.01
		g.air=.71
		actor.tick(system,site,foe,attack,.02)
		check(g.hp==after,id+" jump dodges the slam")
		g.air=0
		g.now=actor.ready_at+.10
		actor.tick(system,site,foe,attack,.02)
		check(actor.state==&"CrossStrike",id+" third windup starts")
		system._damage(site,foe,25,attack,&"heavy")
		check(actor.state==&"HitReact" and not is_finite(actor.impact_at),id+" heavy hit interrupts")
		for enemy:Dictionary in site.guards:
			system._damage(site,enemy,500,attack)
		check(actor.state==&"Collapse" and system._alive(site)==0,id+" death animation and unlock")
		check(g.siege.enemies.is_empty() and g.siege.kills==0,id+" no siege contamination")
		print("RUNIC_GUARDIAN ",id," clips=6 cross_hit=true slam_dodged=true")
		fort._leave_live()
		await process_frame
	quit(1 if failures>0 else 0)
