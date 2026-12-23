extends SceneTree
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> void:
	if not ok:
		errors+=1
		push_error(what)

func victim(raid:Node,kind:String,at:Vector2) -> Dictionary:
	raid._spawn({"type":kind,"portal":0,"hp":1,"x":at.x,"z":at.y})
	raid.spawn_index+=1
	return raid.enemies.back()

func run() -> void:
	var game:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for map in ["compact","frontier"]:
		game._open_live(map,"arcade_horde")
		var g:Node3D=game.session
		g.set_physics_process(false)
		g._set_play_focus(true)
		var mode:Node=g.arcade_horde
		var raid:Node=g.siege
		raid.begin()
		var site:=Vector2(4,4)
		g.position_xz=site+Vector2.DOWN*2
		for i in 3:
			victim(raid,"orc",site)
			raid.axe(0.0)
		check(mode.drops.size()==1 and g.progress.coins==18,"three orcs / deferred credit")
		if mode.drops.is_empty(): continue
		check(mode.drops[0].at==site and mode.drops[0].value==1,"drop position")
		g._update_view(.025,true)
		g._update_hud()
		await process_frame
		g.position_xz=site
		g.tick(.025,Vector2.ZERO)
		check(g.progress.coins==19 and mode.drops.is_empty(),"pickup")
		g.position_xz=Vector2(1,6)
		game._live_key(g,KEY_3)
		check(g.build.selected=="wall","wall selection")
		var wall_id:String=mode.place("wall",Vector2(1,4))
		check(wall_id!="" and g.progress.coins==10,"wall price")
		if wall_id=="": continue
		check(mode.place("wall",Vector2(1,4))=="" and g.progress.coins==10,"invalid wall charged")
		var wall:Dictionary=g.build.records[wall_id]
		repair(game,g,wall)
		g.progress.coins=100
		var tower_id:String=mode.place("turret",site)
		if tower_id=="":
			check(false,"tower placement")
			continue
		var tower:Dictionary=g.build.records[tower_id]
		repair(game,g,tower)
		var before:int=g.progress.coins
		var enemy:=victim(raid,"champion",site+Vector2.DOWN*3)
		raid._shot(tower,enemy,false)
		for i in 30: raid.arcade_volley.tick(.025)
		check(enemy.hp==0 and mode.drops.size()==1 and mode.drops[0].value==4,"tower credit")
		mode.coin_lifetime=.1
		var ally:=Vector2(6,6)
		enemy=victim(raid,"champion",ally+Vector2.UP)
		g.garrison._land({"at":ally,"post":ally,"look":Vector2.UP,"target":enemy,"weapon":"hammer","swing":{},"id":"guard"})
		check(enemy.hp==0 and mode.drops.size()==2 and g.progress.coins==before,"guard credit")
		g.now+=.2
		mode.collect()
		check(mode.drops.size()==1 and g.progress.coins==before,"expiry")
		g.position_xz=site+Vector2.DOWN*3
		mode.collect()
		mode.collect()
		check(mode.drops.is_empty() and g.progress.coins==before+4,"single payout")
		enemy=victim(raid,"champion",ally)
		raid._damage(enemy,5,ally)
		raid.fire=0
		g.tick(.025,Vector2.ZERO)
		check(mode.drops.is_empty(),"cleanup")
		game._open_live(map,"arcade_horde")
		check(game.session.arcade_horde.drops.is_empty() and game.session.progress.coins==18,"reset")
		print("Economy ",map," errors=",errors)
	quit(1 if errors else 0)

func repair(game:Node3D,g:Node3D,row:Dictionary) -> void:
	g.position_xz=Vector2(row.x,row.z)+Vector2.DOWN*1.7
	row.hp=int(row.max_hp/2)
	var hp:int=row.hp
	var fee:int=g.arcade_horde.repair_cost(row)
	g.progress.coins=fee-1
	check(g.build.repair_hint().contains("Не хватает"),"repair hint")
	game._live_key(g,KEY_J)
	check(row.hp==hp and g.progress.coins==fee-1,"unaffordable repair")
	g.progress.coins=fee+2
	check(g.build.repair_hint().contains("Доступно"),"affordable hint")
	game._live_key(g,KEY_J)
	game._live_key(g,KEY_J)
	check(row.hp==row.max_hp and g.progress.coins==2,"repeat repair")
	row.hp=0
	game._live_key(g,KEY_J)
	check(row.hp==0 and g.progress.coins==2,"ruin")
	row.hp=row.max_hp
