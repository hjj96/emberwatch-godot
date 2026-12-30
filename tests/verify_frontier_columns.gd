extends SceneTree
## Exercise the live forest, pathfinder and collision solver. No towers in
## this fixture: kills before the measurement radius would bias the timing.
const MAIN = preload("res://scenes/main_mode.gd")
const PRESSURE = preload("res://scenes/arcade_pressure.gd")
const STEP := .025
const RADIUS := 19.0
var camera: Camera3D
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures+=1
	push_error("Frontier columns / "+message)

func _start(wave: int) -> Node3D:
	seed(28)
	var game:=preload("res://scenes/live.gd").new()
	root.add_child(game)
	game.open(MAIN.MAP_ID,camera,false)
	game._set_play_focus(true)
	game.set_physics_process(false)
	game.arcade_horde.route_seed=28
	game.siege.wave=wave
	check(game.siege.begin(),"wave "+str(wave))
	return game

func _arrival(wave: int) -> void:
	var game:=_start(wave)
	var raid: Node3D=game.siege
	var start: float=raid.elapsed
	var arrived: Dictionary={}
	var lines: Array=[[],[],[]]
	var fronts: Dictionary={}
	for i in 960:
		game.tick(STEP,Vector2.ZERO,true)
		for foe: Dictionary in raid.enemies:
			if arrived.has(foe.id) or foe.at.length_squared()>RADIUS*RADIUS: continue
			if not foe.has("raid") or not foe.raid.has("approach_seconds"): continue
			var row: Dictionary=foe.raid
			if row.startAt>start+PRESSURE.DISPATCH_WINDOW: continue
			arrived[foe.id]=true
			var line:=PRESSURE._line(row)
			lines[line].append(raid.elapsed-start)
			if line==0: fronts[row.portal]=true
		if i%100==99: await process_frame
	# Entry times are recorded in tick order. Average the two middle
	# observations when the line has an even number of fighters.
	var times: Array[float]=[]
	var counts: Array[int]=[]
	for line: Array in lines:
		var n:=line.size()
		counts.append(n)
		if n: times.append(snappedf((line[(n-1)/2]+line[n/2])*.5,.01))
	print("APPROACH wave=",wave," at=",RADIUS," medians=",times," roads=",fronts.size()," samples=",counts)
	check(fronts.size()==4,"missing vanguard, wave "+str(wave))
	check(times.size()==3 and times[0]<times[1] and times[1]<times[2],"live arrival order "+str(times))
	game.queue_free()
	await process_frame

func _crowded_gate() -> void:
	var game:=_start(14)
	var raid: Node3D=game.siege
	var entry: Dictionary=raid.opening.queue.front()
	# Use one oversized collision core to fill the entire gate. The retry
	# must preserve the fighter, road and XP and must never count a skip.
	var blocker: Dictionary=entry.duplicate()
	check(raid._spawn(blocker),"blocker")
	var peer: Dictionary=raid.enemies.back()
	peer.id="gate-blocker"
	peer.body_radius=8.0
	peer.crowd_radius=8.0
	var original: Dictionary=entry.duplicate()
	game.tick(STEP,Vector2.ZERO,true)
	check(raid.spawn_index==0 and raid.enemies.size()==1,"occupied gate lost the first fighter")
	check(entry.gate!=original.gate and entry.gate%4==original.portal,"occupied gate kept the same road")
	original.gate=entry.gate
	check(original==entry,"retry changed the roster")
	peer.node.queue_free()
	raid.enemies.clear()
	for i in 8: game.tick(STEP,Vector2.ZERO,true)
	check(raid.spawn_index>0 and raid.enemies.size()==raid.spawn_index,"retry failed or duplicated a fighter")
	if not raid.enemies.is_empty():
		var spawned: Dictionary=raid.enemies.front()
		# The approach controller is already varying raid_pace.
		var dispatched: Dictionary=spawned.raid.duplicate()
		dispatched.raid_pace=spawned.raid_base_pace
		check(dispatched==entry,"retry at alternative gate")
	game.queue_free()
	await process_frame

func _boss_routes() -> void:
	var game:=_start(13)
	var raid: Node3D=game.siege
	game.arcade_horde.auto_spawn=false
	var forest: Node3D=game.raid_forest
	for gate in forest.gates.size():
		var lane: Dictionary=forest.gates[gate]
		var start: Vector2=forest.CLEARINGS.gate_start(gate,game.data.meta.limit)
		check(lane.start.is_equal_approx(start) and lane.path.size()==2,"reserved entrance "+str(gate))
		var exit_point: Vector2=lane.path[-1]
		check(exit_point.length()<=forest.CLEARINGS.RADIUS+1.1 and forest._link(start,exit_point,forest.WIDTH),
			"blocked outer road "+str(gate))
	# Send all campaign bosses over their actual approaches at once. Include
	# the former dead end on the east side as a separate clearance check.
	var watch: Dictionary={}
	for wave in range(7,24,2):
		var plan: Dictionary=game.arcade_horde.plan(wave)
		for row: Dictionary in plan.queue:
			if row.threat!=6: continue
			check(row.gate==PRESSURE.LEAD_GATES[row.portal],"boss gate "+row.bestiary)
			check(raid._spawn(row),"boss spawn "+row.bestiary)
			watch[raid.enemies.back().id]=row.bestiary
			raid.spawn_index+=1
	var east: Dictionary=raid.opening.queue[0].duplicate()
	east.merge({"portal":2,"gate":18,"raid_slot":0,"raid_lane":0.0,"raid_hook":0.0},true)
	check(raid._spawn(east),"blocked eastern gate")
	watch[raid.enemies.back().id]="east"
	check(watch.size()==10,"nine bosses and eastern detachment")
	for i in 2400:
		game.tick(STEP,Vector2.ZERO,true)
		for foe: Dictionary in raid.enemies:
			if foe.at.length_squared()<=RADIUS*RADIUS: watch.erase(foe.id)
		if watch.is_empty(): break
		if i%100==99: await process_frame
	check(watch.is_empty(),"no contact in 60 s "+str(watch))
	game.queue_free()
	await process_frame

func _run() -> void:
	camera=Camera3D.new()
	root.add_child(camera)
	await _crowded_gate()
	await _boss_routes()
	await _arrival(14)
	await _arrival(24)
	camera.queue_free()
	await process_frame
	print("FRONTIER COLUMNS failures=",failures)
	quit(int(failures>0))
