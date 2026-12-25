extends SceneTree
## Inspect the positions handed to the renderer before any contact correction.
var errors:=0
var game: Node3D
var raid: Node3D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error(why)

func spacing(first: int) -> void:
	for i in range(first,raid.enemies.size()):
		var foe: Dictionary=raid.enemies[i]
		var at: Vector2=foe.at
		check(at.is_equal_approx(Vector2(foe.node.position.x,foe.node.position.z)),"mismatched render position")
		check(not game._blocked(at,at,0.0,foe.stats.radius,"",false),"spawned inside solid "+foe.id)
		for j in i:
			var peer: Dictionary=raid.enemies[j]
			if absf(foe.lift-peer.lift)>=1.32: continue
			check(at.distance_to(peer.at)+.001>=foe.crowd_radius+peer.crowd_radius,
				"spawn overlap %s / %s" % [foe.id,peer.id])

func packs(wave: int) -> void:
	raid.wave=wave
	check(raid.begin(),"wave start")
	var groups:={}
	for row: Dictionary in raid.opening.queue:
		groups.get_or_add(row.raid_pack,[]).append(row)
	var members:=0
	# Stress the most crowded dispatch by admitting a pack in the same frame.
	for packet in groups:
		for entry in groups[packet]:
			raid._spawn(entry)
			raid.spawn_index+=1
			members+=1
		check(raid.enemies.size()==groups[packet].size(),"missing pack members")
		spacing(0)
		for foe: Dictionary in raid.enemies:
			var site: Dictionary=game.raid_forest.gates[foe.raid.gate]
			check(game.raid_forest._link(foe.at,site.neck,foe.stats.radius),"no route out of gate")
			foe.node.queue_free()
		raid.enemies.clear()
	check(members==raid.opening.queue.size() and members>0,"empty dispatch")
	print("SPAWN wave=",wave," count=",members)

func lab() -> void:
	var panel: Node=game.engineering
	var n:int=panel.lab.spawn(0,0,100)
	check(n==100,"F3 batch")
	if not n: return
	spacing(0)
	var first: Vector2=raid.enemies.front().at
	var more:int=panel.lab.spawn(4,1,50)
	check(more==50 and raid.spawn_index==0,"F3 should not consume the queue")
	check(raid.enemies.front().at==first,"moved an existing actor")
	spacing(n)
	print("SPAWN F3 count=",n+more)

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for wave in [1,10,0]:
		fort._open_live()
		game=fort.session
		game.set_physics_process(false)
		raid=game.siege
		if wave: packs(wave)
		else: lab()
		fort._leave_live()
		await process_frame
	print("CROWD SPAWN errors=",errors)
	quit(1 if errors else 0)
