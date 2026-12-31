extends SceneTree
## Real Frontier trees, combat contact timing, clear former rock sites and no rewards.
const AIM = preload("res://tests/aim_fixture.gd")
const STEP := 1.0/60.0
var errors := 0
var g: Node3D
var siege: Node3D

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		push_error("Scenery / "+label)

func finish_swing() -> void:
	for i in ceili((g.attack_at-g.now)/STEP)+1: g.tick(STEP,Vector2.ZERO)

func swing() -> void:
	check(g.attack(""),"could not start swing")
	finish_swing()

func hero(id: String) -> void:
	var row: Dictionary = g.resources[id]
	var at := Vector2(row.x,row.z)
	g.position_xz = at + Vector2.UP*1.85
	g.yaw = 0.0
	var hp := int(row.hp)
	check(g._blocked(at,at,0.0,.2,"",false),id+" missing solid")
	swing()
	check(row.hp==hp,id+" hit behind hero")
	g.yaw = PI
	g.position_xz = at + Vector2.UP*4
	swing()
	check(row.hp==hp,id+" hit out of reach")
	g.position_xz = at + Vector2.UP*1.85
	for i in hp:
		check(g.attack(""),id+" missed attack")
		g.tick(STEP,Vector2.ZERO)
		check(int(row.hp)==hp-i,id+" early damage")
		finish_swing()
		check(int(row.hp)==hp-i-1,id+" missed or repeated contact")
	check(not g._blocked(at,at,0.0,.2,"",false),id+" stale collision")
	check(g.build.harvest_obstruction(at,at,.1,true).is_empty(),id+" stale build blocker")
	if DisplayServer.get_name()=="headless": check(not g.meshes[id].visible,id+" stale mesh")
	swing()
	check(row.hp==0,id+" negative durability")
	row.hp = hp
	g._restore_resource(id)

func forest() -> void:
	# The nearby woodline and distant gate groves both use MultiMesh slots.
	for id in [g.raid_forest.clearing.front(),g.raid_forest.groves.front().trees.front()]:
		var row: Dictionary = g.resources[id]
		var p := Vector2(row.x,row.z)
		var height: float = minf(.5,row.hit_height*.5)
		var start: Vector3 = siege._world(p+Vector2.UP*1.1,height)
		var end: Vector3 = siege._world(p,height)
		for i in int(row.hp):
			var shot := {}
			check(siege.tower_blocked(start,end,"test", "",shot) and shot.has("stopped_at"),id+" missed batch")
		check(row.hp==0 and not g._blocked(p,p,0,.1,"",false),id+" retained solid")

func tower(id: String, kind: String, forge := false) -> void:
	var cover: Dictionary = g.resources[id]
	var at := Vector2(cover.x,cover.z)
	var origin := at+Vector2.UP*6.5
	var target := at+Vector2.DOWN*(1.15 if kind=="catapult" else 2.2)
	var row := {"x":origin.x,"z":origin.y,"yaw":0.0,"planned_mount":false,"type":kind}
	var combat: Node3D = g.battle_forge.combat
	if forge: row.merge({"forge_id":7,"forge_board":".F..B....","forge_alternate":false})
	g.build._finish_ground(row,false)
	g.build.invalidate_index()
	if forge: combat.fit_model(row)
	siege.elapsed = 3.0
	siege._turrets(STEP)
	siege.heavy.tick(STEP)
	combat.tick()
	check(not row.has("last_shot"),kind+" targeted scenery")
	siege._spawn({"portal":0,"type":"orc","x":target.x,"z":target.y,"hp":1000})
	var foe: Dictionary = siege.enemies.back()
	foe.at = target
	if kind=="catapult":
		# Catapults only fire on a cluster.
		siege.spawn_index+=1
		siege._spawn({"portal":0,"type":"orc","x":target.x+.3,"z":target.y,"hp":1000})
	var hp := int(cover.hp)
	for i in hp+1:
		siege.elapsed += 4.0
		check(AIM.wait_for_shot(siege,row,STEP),kind+" failed to target enemy")
		check(int(cover.hp)==hp-i,kind+" damage at launch")
		# Resolve only the shot under test. A fire ballista can reload
		# before the catapult's 0.72 s flight window has elapsed.
		for j in 46:
			siege.elapsed += STEP
			siege.arcade_volley.tick(STEP)
			siege.heavy.tick(STEP)
			combat.tick()
			if forge and combat.pending.is_empty(): break
		check(int(cover.hp)==maxi(0,hp-i-1),kind+" cover damage")
		# The fire ballista marks its target, while ordinary shots take HP.
		var contact: bool=foe.get("forge_burn",0.0)>siege.elapsed if forge else foe.hp<1000
		check(contact==(i==hp),kind+" shot passed cover or missed clear lane")
		if forge: check(foe.hp==1000,"fire mark caused direct damage")
	check(not g._blocked(at,at,0.0,.2,"",false),id+" retained collision after shot")
	check(siege.arcade_volley.promised.is_empty(),"stale reservation")
	cover.hp = hp
	g._restore_resource(id)
	combat.reset()
	row.node.queue_free()
	for enemy in siege.enemies: enemy.node.queue_free()
	siege.enemies.clear()
	g.build.records.clear()
	g.build.invalidate_index()

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	g = fort.session
	g.updating = false
	siege = g.siege
	check(g.field_stones.sources.is_empty(),"loose throwing stones on Frontier")
	check(g.terrain.find_children("Field stone*","Node3D",true,false).is_empty(),"baked throwing stone on Frontier")
	for stone: Node3D in g.field_stones.get_children():
		check(not stone.visible,"visible throwing stone at spawn")
	var reserve: float = g.arcade_horde.sections
	var stock: Dictionary = g.stock.duplicate()
	var bag: Dictionary = g.bag.duplicate()
	# Keep the real opening scouts out of the axe/cover fixtures. The shorter
	# countdown now finishes during the first sequence of tree swings.
	g.arcade_horde.auto_spawn=false
	hero("tree-0")
	hero("tree-1")
	g.arcade_horde.auto_spawn=true
	check(siege.begin(),"start wave")
	tower("tree-0","turret")
	tower("tree-0","cannon")
	tower("tree-0","turret",true)
	tower("tree-0","catapult")
	forest()
	var original:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/frontier-live.json"))
	var rock: Dictionary = original.resources.filter(func(row): return row.id=="rock-0").front()
	var at := Vector2(rock.x,rock.z)
	check(not g.resources.has(rock.id) and not g._blocked(at,at,0,.1,"",false),"rock site still blocked")
	var hit := {}
	check(siege.projectile_clear(siege._world(at+Vector2.UP*3,.7),siege._world(at+Vector2.DOWN*3,.7),"","",0.,false,hit),"shot hit removed rock")
	check(g.arcade_horde.sections==reserve and g.stock==stock and g.bag==bag and g.experience.xp==0 and siege.kills==0,"unearned rewards")
	print("SCENERY Frontier contact, cover and inventory errors=",errors)
	fort.queue_free()
	await process_frame
	quit(1 if errors else 0)
