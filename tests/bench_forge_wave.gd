extends SceneTree
## godot --disable-vsync --fixed-fps 60 --resolution 1600x900 --path . --script res://tests/bench_forge_wave.gd
## Compare the same seed and placements on one machine. Measure real frame times,
## not the simulated dt. Do not mix headless simulation costs with GPU timings.
const LAYOUT := [
	[63,-6,-4], [64,-6,0], [65,-6,6], [57,-2,-4], [61,0,10], [45,-2,6],
	[19,4,-4], [55,0,-8], [50,4,10], [62,-4,-10], [47,6,0], [59,6,6],
]
const DT := 1.0/60
const WARMUP := 120

func _initialize() -> void:
	_run.call_deferred()

func _prepare(g: Node3D) -> bool:
	var forge: Node = g.battle_forge
	g.updating = false
	g.recover_at = 99999
	g.position_xz = Vector2(-1,1)
	g.siege.wave = 8
	for cell in LAYOUT:
		var id: int = cell[0]
		var point := Vector2(cell[1],cell[2])
		var layout: String = forge.combat.rules.catalog[id].grid.replace("*","P")
		forge.hand = forge._count(layout)
		forge._submit(layout,id,false)
		forge.place(point,0)
		if not forge.pending.is_empty() or not g.build.records.values().any(
			func(r): return r.get("forge_id",0)==id and Vector2(r.x,r.z)==point):
			push_error("Cannot reproduce layout for #%d at %s" % [id,point])
			return false
	return g.build.records.size() == LAYOUT.size()

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	var gpu := DisplayServer.get_name() != "headless"
	var success := true
	for map in [preload("res://scenes/main_mode.gd").MAP_ID]:
		seed(54398)
		fort._open_live(map,"arcade_horde")
		var g: Node3D = fort.session
		if not _prepare(g):
			quit(1)
			return
		var b: Node = g.siege
		b.begin()
		var wave_size: int = b.opening.queue.size()
		var peak := 0
		var frames := PackedFloat64Array()
		var total := 0.0
		var slow := 0
		var steps := 0
		var before := Time.get_ticks_usec()
		g._update_view(DT,true)
		for k in 7200:
			g.tick(DT,Vector2.ZERO)
			if gpu:
				g._update_view(DT)
				g._update_hud()
			peak = maxi(peak,b.enemies.size())
			if gpu or k%30 == 0: await process_frame
			var cur := Time.get_ticks_usec()
			if k >= WARMUP and gpu:
				var ms := (cur-before)*.001
				frames.append(ms)
				total += ms
				if ms > 1000.0/60: slow += 1
			before = cur
			steps = k+1
			if b.phase != "wave": break
		print("WAVE ",map," wave=8 intended=",wave_size," spawned=",b.spawn_index,
			" max_alive=",peak," kills=",b.kills," fire=",b.fire," phase=",b.phase," steps=",steps)
		if b.phase != "prep" or b.fire <= 0 or wave_size <= 0 or b.spawn_index != wave_size or b.kills < wave_size:
			push_error("Incomplete assault on "+map)
			success = false
		if not frames.is_empty():
			frames.sort()
			var n := frames.size()
			print("TIMING ",map," n=",n," mean=",snappedf(total/n,.01),
				" p50=",snappedf(frames[int(.5*n)],.01)," p95=",snappedf(frames[int(.95*n)],.01),
				" p99=",snappedf(frames[int(.99*n)],.01)," >16.67=",slow)
		fort._leave_live()
		await process_frame
	quit(0 if success else 1)
