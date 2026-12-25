extends Node
## Реальный кадр Frontier. Размер волны меняется только в тестовой сессии.
## Запуск с графикой, --disable-vsync res://tests/horde_benchmark.tscn -- 200 250 300
const STEP := 1.0 / 60.0

func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	call_deferred("_run")

func _report(pop: int, phase: String, frames: Array, ticks: Array) -> void:
	if frames.is_empty():
		push_error("No measured frames for %s (%d)" % [phase, pop])
		return
	frames.sort()
	ticks.sort()
	var n := frames.size()
	var total := 0.0
	var late := 0
	for ms: float in frames:
		total += ms
		if ms > 1000.0 * STEP: late += 1
	print("BENCH %s n=%d samples=%d avg_fps=%.1f tick_ms=%.2f frame_ms=%.2f p95=%.2f p99=%.2f max=%.2f late=%d" % [
		phase, pop, n, n * 1000.0 / total, ticks[n / 2], frames[n / 2],
		frames[int(n * .95)], frames[int(n * .99)], frames[-1], late])

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var samples := 0
	for opt in args:
		if opt.begins_with("--frames="): samples = maxi(0, int(opt.trim_prefix("--frames=")))
	var root := get_tree().root
	var headless := DisplayServer.get_name() == "headless"
	if headless:
		printerr("GPU measurements require a rendered window")
		get_tree().quit(2)
		return
	var arena := args.has("--arena")
	var frontline := args.has("--frontline")
	var player_view := args.has("--player-view")
	var fx := args.has("--impact-fx")
	var trace := args.has("--trace")
	var fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await get_tree().process_frame
	fort.menu.hide()
	print("ARGS ", args)
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", root.size, " headless=", headless, " debug=", OS.is_debug_build(), " scale=", root.scaling_3d_scale, " msaa=", root.msaa_3d)
	if not Array(args).any(func(a: String) -> bool: return a.is_valid_int()): args.append_array(PackedStringArray(["200", "250", "300"]))
	for arg in args:
		if not arg.is_valid_int(): continue
		var pop := int(arg)
		if pop <= 0: continue
		seed(42)
		var g = load("res://scenes/live.gd").new()
		fort.add_child(g)
		g.open("frontier", fort.cam, true, "arcade_horde", fort.sun, fort.viewport_lighting.environment)
		g.updating = false
		g.distance = 10.0
		g.yaw = 0.0
		g.pitch = .36
		if args.has("--overview"):
			g.distance = 46.0
			g.pitch = 1.12
		g.stock.merge({"wood":100, "stone":100, "shard":100}, true)
		g.progress.camp_level = 3
		if frontline:
			for loc in [Vector2(4,4), Vector2(-4,4), Vector2(4,-4), Vector2(-4,-4)]:
				var id: int = [1,2,3,1][g.build.records.size()]
				g.battle_forge.grant_card(id)
				g.battle_forge.place_card(id,loc)
		if frontline and g.build.records.size()!=4:
			push_error("Expected four active towers, got %d"%g.build.records.size())
			get_tree().quit(2)
			return
		if player_view:
			g.position_xz = Vector2(0,8)
			g.pitch = .25
		g._update_view(STEP, true)
		for i in 12: await get_tree().process_frame
		if args.has("--raid"): g.siege.wave = 11
		if not g.siege.begin():
			get_tree().quit(2)
			return
		if args.has("--sustain") or arena or player_view: g.siege.fire = 10000000
		print("MAP ", g.map_id, " wave=", g.siege.wave, " buildings=", g.build.records.values().map(func(r): return r.type), " kernel=", g.siege.get("horde_kernel") != null, " batch=", g.siege.get("horde_render") != null)
		var plan: Dictionary = g.siege.opening
		var authored: Array = plan.queue.duplicate(true)
		if frontline: authored = g.arcade_horde.plan(g.arcade_horde.PRESSURE.PEAK_WAVE).queue
		plan.queue.clear()
		plan.cap = pop
		for j in pop:
			var entry := {"type":"runner", "startAt":.3 + float(j) / pop * 3.84, "portal":j % 4, "rank":int(j / 4), "march":true}
			if frontline:
				# Use the peak roster. Keep the fixture's starting ring instead of
				# portal/forest waypoints, so every actor is in view at once.
				var original: Dictionary = authored[j % authored.size()]
				for key in ["type","bestiary","threat","archer","thrower","mage","bone","palette"]:
					if original.has(key): entry[key] = original[key]
			elif args.has("--raid"):
				entry = authored[j % authored.size()].duplicate(true)
				entry.raid_pack += int(j / authored.size()) * 1000
				entry.startAt = .3 + float(j) / pop * 3.84
			elif args.has("--mixed"):
				match j % 20:
					0: entry.type = "champion"
					3: entry.type = "brute"
					7: entry.type = "flyer"
					9, 14: entry.bone = true
					2, 4, 6, 8, 10, 12, 16, 18: entry.type = "orc"
			if player_view:
				# Pitch and distance remain within the regular gameplay limits.
				entry.x = (float(j%20)-9.5)*1.02
				entry.z = -7.0 - float(j/20)*1.10
			elif arena:
				var angle := TAU * float(j % 32) / 32.0 + float(j / 32) * .18
				var point := Vector2(cos(angle), sin(angle)) * (9.0 + 1.50 * float(j / 32))
				entry.x = point.x
				entry.z = point.y
			if args.has("--durable"): entry.hp = 10000
			plan.queue.append(entry)
		var frames := []
		var ticks := []
		var spawn_frames := []
		var spawn_ticks := []
		var peak := 0
		var visible := 0
		var all_visible_samples := 0
		var min_alive := pop
		var calls := 0
		var state := []
		var slow := []
		var worst := [0.0]
		var first_full := -1
		var prev := Time.get_ticks_usec()
		var total := 1200 if args.has("--raid") else 780 if args.has("--contact") else 600
		if samples > 0: total = 250 + samples
		var min_visible := pop
		for i in total:
			var start := Time.get_ticks_usec()
			g.tick(STEP, Vector2.ZERO)
			if fx and i % 3 == 0 and not g.siege.enemies.is_empty():
				for k in 3:
					var pick: int = (i * 7 + k * 17) % g.siege.enemies.size()
					g._chips(g.siege.enemies[pick].at, "stone" if k % 2 == 0 else "wood")
			var tick_ms := float(Time.get_ticks_usec() - start) * .001
			g._update_view(STEP)
			if arena and not player_view:
				g.cam.fov = 52.0
				g.cam.position = Vector3(0, 49, 31)
				g.cam.look_at(Vector3.ZERO)
			g.build.preview()
			g._update_hud()
			var pre_render := Time.get_ticks_usec()
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			var ms := float(now - prev) * .001
			prev = now
			if g.siege.phase != "wave": break
			var alive: int = g.siege.enemies.size()
			peak = maxi(peak, alive)
			if alive == pop and first_full == -1: first_full = i
			if i >= 18 and (ms > worst[0] or ms > STEP * 1000.0):
				var timing := [ms, i, alive, tick_ms, (pre_render - start) * .001, (now - pre_render) * .001]
				if ms > worst[0]: worst = timing
				if trace and ms > STEP * 1000.0 and slow.size() < 15: slow.append(timing)
			if i >= 250:
				frames.append(ms)
				ticks.append(tick_ms)
				min_alive = mini(min_alive, alive)
			elif i >= 18:
				spawn_frames.append(ms)
				spawn_ticks.append(tick_ms)
			if i % 60 == 59 or i == total - 1:
				var count := 0
				for foe in g.siege.enemies:
					state.append([foe.at, foe.hp, foe.family, foe.node.rotation])
					if foe.hp > 0 and g.cam.is_position_in_frustum(foe.node.global_position + Vector3.UP * .75): count += 1
				visible = maxi(visible, count)
				if i>=250: min_visible = mini(min_visible, count)
				if count == pop: all_visible_samples += 1
				calls = maxi(calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
				if args.has("--capture") and i==total-1 and OS.has_environment("EMBER_TEST_DIR"):
					root.get_texture().get_image().save_png(OS.get_environment("EMBER_TEST_DIR").path_join("crowd.png"))
				prev = Time.get_ticks_usec()
		print("WORST [ms, frame, alive, tick, script, render] ", worst, " first_full=", first_full)
		if trace: print("TRACE ", slow)
		if frontline:
			print("FRONTLINE min_visible=", min_visible, " bestiary=", g.siege.enemies.filter(func(e): return e.has("bestiary")).size(), " damage=", g.siege.enemies.reduce(func(v,e): return v+10000-e.hp,0) if args.has("--durable") else -1)
			if frames.size()!=total-250 or min_alive!=pop or ((arena or player_view) and min_visible!=pop):
				push_error("Incomplete measured population or missing frames")
				get_tree().quit(3)
				return
		print("ACTIVE ", min_alive, "..", peak, " visible_sample=", visible, " all_visible_samples=", all_visible_samples, " draws=", calls, " kills=", g.siege.kills, " fire=", g.siege.fire, " checksum=", hash(state))
		_report(pop, "spawn", spawn_frames, spawn_ticks)
		_report(pop, "wave", frames, ticks)
		g.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	fort.queue_free()
	for i in 12: await get_tree().process_frame
	get_tree().quit()
