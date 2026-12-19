extends SceneTree
## Compare the same ten actors using the full original hierarchy and the
## optimized one. No gameplay or asset changes. Run with a graphics device.
const STEP := 1.0 / 60.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	seed(42)
	var fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort.menu.hide()
	fort.toolbar.hide()
	var game = load("res://scenes/live.gd").new()
	fort.add_child(game)
	game.open("compact", fort.cam, true, "normal")
	game.updating = false
	game._update_view(STEP, true)
	var s = game.siege
	var kernel = s.horde_kernel
	var batch = s.horde_render
	var actors := []
	var originals := []
	var error := 0.0
	var types := ["runner", "orc", "runner", "orc", "runner", "orc", "champion", "brute", "flyer", "runner"]
	for i in types.size():
		var entry := {"type":types[i], "bone":i == 9, "portal":0, "rank":i}
		s.spawn_index = i
		s._spawn(entry)
		actors.append(s.enemies[-1])
		s.horde_kernel = null
		s.horde_render = null
		s._spawn(entry)
		originals.append(s.enemies[-1])
		s.horde_kernel = kernel
		s.horde_render = batch
	for frame in 175:
		s.elapsed = frame * STEP
		var forward := Vector2.RIGHT if frame < 60 else Vector2.DOWN
		var distance := .046 if frame < 142 else 0.0
		for i in types.size():
			var a: Dictionary = actors[i]
			var b: Dictionary = originals[i]
			for actor in [a, b]:
				if frame == 0: actor.at = Vector2((i - 2.5) * 1.73 - 2.76, -7.0) if i < 6 else Vector2((i - 7.5) * 2.73 - 2.76, -10.0)
				if frame == 15 or frame == 137: s._swing_cue(actor, s.elapsed, s.elapsed + .23, s.elapsed + .48)
				if frame == 93: actor.impact_cue = Vector3(s.elapsed, .58, -.21)
				actor.stun = .1 if frame >= 93 and frame < 99 else 0.0
				actor.at += forward * distance
				s._pose(actor, forward, distance, STEP)
			for key in a.parts:
				var p: Node3D = a.parts[key][0]
				var q: Node3D = b.parts[key][0]
				error = maxf(error, p.global_position.distance_to(q.global_position))
				error = maxf(error, p.rotation.distance_to(q.rotation))
	print("RIG max_position_or_rotation_error=", error, " native=", kernel != null, " batch=", batch != null)
	var failed := error > .0001
	if kernel:
		for i in [0, 1, 6, 7, 9]:
			if not actors[i].has("native_gait"): failed = true
	if DisplayServer.get_name() != "headless":
		fort.cam.global_position = Vector3(0, 3.2, 2.7)
		fort.cam.look_at(Vector3(0, .9, -3.2))
		game.camp_life.set_process(false) # Hold the fire at the same instant in the image pair.
		var pictures := []
		for accelerated in [false, true]:
			for foe in originals: foe.node.visible = not accelerated
			for foe in actors: foe.node.visible = accelerated
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			pictures.append(shot)
			if OS.has_environment("EMBER_TEST_DIR"):
				shot.save_png(OS.get_environment("EMBER_TEST_DIR").path_join("optimized.png" if accelerated else "original.png"))
		if batch:
			var grouped := 0
			for skin in batch.skins.values(): grouped += skin.actors.size()
			if grouped < 9: failed = true
			print("Batched actors ", grouped)
		var metrics: Dictionary = pictures[0].compute_image_metrics(pictures[1], false)
		print("IMAGE ", metrics)
		failed = failed or metrics.mean > 1.0 # Image metrics use 8-bit channel values (0..255).
	game.queue_free()
	fort.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)
