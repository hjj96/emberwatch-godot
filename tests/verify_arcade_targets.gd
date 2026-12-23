extends SceneTree
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,what:String) -> void:
	if not ok:
		errors+=1
		push_error(what)

func run() -> void:
	var game:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for map in ["compact","frontier"]:
		game._open_live(map,"arcade_horde")
		var g:Node3D=game.session
		g.updating=false
		var raid:Node=g.siege
		raid.begin()
		raid.opening.queue=[]
		raid._spawn({"portal":0,"type":"orc","x":4,"z":9,"hp":1000})
		var foe:Dictionary=raid.enemies.back()
		foe.goal=Vector2.ZERO
		g.position_xz=Vector2(-1,5)
		for i in 12: g.tick(.025,Vector2.ZERO)
		check(foe.at.length()<Vector2(4,9).length() and not foe.has("siege_target"),"hearth")
		g.progress.coins=100
		var near_id:String=g.arcade_horde.place("turret",Vector2(4,4))
		var far_id:String=g.arcade_horde.place("turret",Vector2(-4,4))
		if near_id=="" or far_id=="":
			check(false,"placement")
			continue
		var near:Dictionary=g.build.records[near_id]
		var far:Dictionary=g.build.records[far_id]
		raid._shot(far,foe,false)
		raid._shot(near,foe,false)
		var targets:RefCounted=g.arcade_horde.targets
		g.now+=.3
		targets.budget=10
		check(targets.guide(foe) and foe.siege_target.id==near_id,"nearest attacker")
		targets.release(foe)
		for i in 4: targets.owners["%s/%d"%[near_id,i]]="occupied"
		g.now+=1
		check(targets.guide(foe) and foe.siege_target.id==far_id,"full tower")
		far.hp=0
		g.now+=1
		check(not targets.guide(foe) and foe.goal==Vector2.ZERO,"hearth fallback")
		targets.owners.clear()
		g.now+=1
		check(targets.guide(foe),"free slot")
		# Let the orc recover from both bolts without repeated knockback.
		raid._shot(near,foe,false)
		near.last_shot=raid.elapsed+6.0
		for i in 240:
			g.tick(.025,Vector2.ZERO)
			if near.hp<near.max_hp: break
		check(near.hp<near.max_hp,"reached and hit tower")
		print(map," tower hp=",near.hp," errors=",errors)
	quit(1 if errors else 0)
