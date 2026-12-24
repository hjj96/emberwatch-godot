extends SceneTree
## Tests pooled 3D geometry without a GPU, using actual forge launches.
## In graphical runs pass -- --captures=<absolute folder> to save the frames.
var errors: Array[String] = []
var output := ""
var peak := 0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures=") and DisplayServer.get_name() != "headless":
			output = arg.trim_prefix("--captures=")
			DirAccess.make_dir_recursive_absolute(output)
	_run.call_deferred()

func _check(ok: bool,what: String) -> void:
	if not ok:
		errors.append(what)
		push_error(what)

func _run() -> void:
	var game: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var checked := 0
	for map in ["compact","frontier"]:
		game._open_live(map,"arcade_horde" if map=="compact" else "normal")
		var g: Node3D = game.session
		g.updating = false
		var b: Node3D = g.siege
		var f: Node = g.battle_forge
		var combat: Node3D = f.combat
		var fx: Node3D = combat.fx
		if not fx.visible_fx: fx.setup(combat,true)
		b.begin()
		g.canvas.hide()
		var base := Vector2(-4,4)
		g.position_xz = base+Vector2(-2.2,-.25)
		g._update_view(.1,true)
		g.companion.visible = false
		var center: Vector3 = b._world(base+Vector2(3.9,0),1.5)
		var cam: Camera3D = g.cam
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 9.0
		cam.position = center+Vector3(-1,7,11)
		cam.look_at(center)
		for recipe in combat.rules.patterns:
			var id := int(recipe.row.id)
			if id <= 3: continue
			var key := str(id)+("a" if recipe.alternate else "")
			var layout: String = recipe.row.grid.replace("*","P")
			for card in "BKPIMFYL": f.hand[card] = 20
			f.original_rig = ""
			f._submit(layout,id,recipe.alternate)
			f.place(base,0)
			_check(not g.build.records.is_empty(),"place "+key+" "+map)
			if g.build.records.is_empty(): continue
			var rig: Dictionary = g.build.records.values()[0]
			b.elapsed = 3.0
			rig.forge_cycle = 1
			for i in 4:
				b.spawn_index = i
				var p := base+Vector2(6+i*.97,0 if i==0 else .63*(1 if i%2 else -1))
				b._spawn({"portal":0,"type":"orc","x":p.x,"z":p.y,"hp":1000})
			combat.launch(rig,b.enemies[0])
			rig.last_shot = 9999
			var shown := 0
			var detached := id in [51,52,53,54,55,56,61,62]
			var loaded: Node3D = rig.node.find_child("Payload",true,false)
			if id == 63:
				var horn: Dictionary = fx.clips[fx.Layer.FLIGHT][0]
				_check(horn.wave_end.is_equal_approx(b._world(combat.pending[0].aim,.68)),"wrong horn front "+map)
				_check(horn.fault[-1].is_equal_approx(b._world(combat.pending[1].aim,.11)),"wrong fissure end "+map)
				_check(is_equal_approx(horn.delay,.58) and is_equal_approx(combat.pending[1].at-b.elapsed,1.06),"horn timing "+map)
			# Latest possible expiry is the monolith's collapse and dust,
			# after a .58 s throw, 3 seconds upright and .38 s of debris.
			for i in 88:
				b.elapsed += .05
				g.now += .05
				combat.tick()
				fx._process(.05)
				var size := 0
				for pool: MultiMesh in fx.batches:
					size += pool.visible_instance_count
				peak = maxi(peak,size)
				if size > 0: shown += 1
				if detached and i == 0:
					_check(loaded != null and not loaded.visible,"loaded + flying "+key)
					var copy: MeshInstance3D = fx.get_node_or_null("FlyingPayload")
					_check(copy != null and copy.visible,"missing payload "+key)
					if copy and id in [61,62]:
						_check(copy.global_basis.get_scale().is_equal_approx(loaded.global_basis.get_scale()),"scale "+key)
				if id == 56 and i == 3:
					var snow: Dictionary = fx.clips[fx.Layer.FLIGHT][0]
					var ball: Vector3 = snow.model.position
					var lane: Vector2 = snow.shot.origin.lerp(snow.shot.aim,.20/.48)
					_check(Vector2(ball.x,ball.z).is_equal_approx(lane),"snowball drift "+map)
					_check(snow.shot.has("rider") and snow.shot.rider.at.distance_to(lane) < 1.13,"passenger timing "+map)
				if not output.is_empty():
					var frame := 1
					if rig.type == "catapult" or id in [24,32,42,45,56,61,62]: frame = 5
					if id in [17,19,27,30,31,41,43,47,55,57,58,63,64,65]: frame = 7
					if i == (frame if map == "compact" else 14):
						await RenderingServer.frame_post_draw
						root.get_texture().get_image().save_jpg(output.path_join(map+key+".jpg"),.93)
			_check(shown >= 2,"no visible sequence "+key)
			_check(fx.skipped == 0,"saturated "+key)
			if id == 18:
				# Missed blades persist until the next volley or dismantling.
				_check(fx.is_processing(),"blade vanished in a quiet lane "+key)
				rig.hp = 0
				for i in 2:
					b.elapsed += .11
					combat.tick()
					fx._process(.11)
			_check(not fx.is_processing(),"effect outlived strike "+key)
			if detached: _check(loaded.visible,"reload "+key)
			combat.reset()
			_check(not fx.shade or not fx.shade.visible,"stale eclipse")
			for foe in b.enemies: foe.node.queue_free()
			b.enemies.clear()
			rig.node.queue_free()
			g.build.records.clear()
			g.build.invalidate_index()
			checked += 1
			await process_frame
		for legend in [63,64,65]:
			_stress(b,fx,map,legend)
		game._leave_live()
		await process_frame
	print("FORGE FX checked=",checked," peak=",peak," failures=",errors.size())
	quit(0 if errors.is_empty() else 1)

func _stress(b: Node3D,fx: Node3D,map: String,legend: int) -> void:
	var kind := str(legend)+" "+map
	for i in 12:
		var dir := Vector2.RIGHT.rotated(TAU*i/12.0)
		fx.warning(dir*3.0,dir*22.0,Color.GOLD,.58,legend)
	for i in 33:
		b.elapsed += .05
		fx._process(.05)
		if i == 10:
			_check(fx.clips[fx.Layer.FLIGHT].size() == 12,"lost shot "+kind)
			if legend == 63: _check(fx.count[fx.Shape.ROD] >= 12*12,"lost fault geometry "+map)
			if legend == 64: _check(fx.count[fx.Shape.ORB] >= 12*17,"lost tentacles "+map)
			if legend == 65: _check(fx.shade.visible and fx.shade.color.a < .4,"stacked darkness "+map)
			var pause: PackedInt32Array = fx.count.duplicate()
			fx._process(.5)
			_check(fx.count == pause,"animated through pause "+map)
	_check(fx.skipped == 0,"capped 12 shots "+kind)
	_check(fx.get_child_count() < 15,"unbounded nodes "+map)
	fx.clear()
