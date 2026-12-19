extends Node
## Реальный кадр Обороны. Размер волны меняется только в тестовой сессии.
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
	var fx := args.has("--impact-fx")
	var trace := args.has("--trace")
	var fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await get_tree().process_frame
	fort.menu.hide()
	fort.toolbar.hide()
	print("ARGS ", args)
	print("DEVICE ", RenderingServer.get_video_adapter_name(), " ", root.size, " headless=", headless, " debug=", OS.is_debug_build())
	if not Array(args).any(func(a: String) -> bool: return a.is_valid_int()): args.append_array(PackedStringArray(["200", "250", "300"]))
	for arg in args:
		if not arg.is_valid_int(): continue
		var pop := int(arg)
		if pop <= 0: continue
		seed(42)
		var g = load("res://scenes/live.gd").new()
		fort.add_child(g)
		g.open("frontier" if args.has("--frontier") else "compact", fort.cam, true, "normal", fort.sun, fort.viewport_lighting.environment)
		g.updating = false
		g.distance = 10.0
		g.yaw = 0.0
		g.pitch = .36
		if args.has("--overview"):
			g.distance = 46.0
			g.pitch = 1.12
		g.stock.merge({"wood":100, "stone":100, "shard":100}, true)
		g.progress.camp_level = 3
		for loc in [Vector2(4,-6), Vector2(-4,-6), Vector2(8,4), Vector2(-8,4), Vector2(6,4), Vector2(-6,4), Vector2(8,-4), Vector2(-8,-4)]:
			if g.build.records.size() >= 4: break
			var bp = g.build.stake_blueprint("turret" if loc.y < 0 else "catapult", loc, 0)
			if bp != "": g.build.contribute_blueprint(bp, g.stock, 100)
		g._update_view(STEP, true)
		for i in 12: await get_tree().process_frame
		if args.has("--raid"): g.siege.wave = 11
		if not g.siege.begin():
			get_tree().quit(2)
			return
		if args.has("--sustain") or arena: g.siege.fire = 10000000
		print("MAP ", g.map_id, " wave=", g.siege.wave, " buildings=", g.build.records.values().map(func(r): return r.type), " kernel=", g.siege.get("horde_kernel") != null, " batch=", g.siege.get("horde_render") != null)
		var plan: Dictionary = g.siege.opening
		var authored: Array = plan.queue.duplicate(true)
		plan.queue.clear()
		plan.cap = pop
		for j in pop:
			var entry := {"type":"runner", "startAt":.3 + float(j) / pop * 3.84, "portal":j % 4, "rank":int(j / 4), "march":true}
			if args.has("--raid"):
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
			if arena:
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
		for i in total:
			var start := Time.get_ticks_usec()
			g.tick(STEP, Vector2.ZERO)
			if fx and i % 3 == 0 and not g.siege.enemies.is_empty():
				for k in 3:
					var pick: int = (i * 7 + k * 17) % g.siege.enemies.size()
					g._chips(g.siege.enemies[pick].at, "stone" if k % 2 == 0 else "wood")
			var tick_ms := float(Time.get_ticks_usec() - start) * .001
			g._update_view(STEP)
			if arena:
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
				if count == pop: all_visible_samples += 1
				calls = maxi(calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
				prev = Time.get_ticks_usec()
		print("WORST [ms, frame, alive, tick, script, render] ", worst, " first_full=", first_full)
		if trace: print("TRACE ", slow)
		print("ACTIVE ", min_alive, "..", peak, " visible_sample=", visible, " all_visible_samples=", all_visible_samples, " draws=", calls, " kills=", g.siege.kills, " fire=", g.siege.fire, " checksum=", hash(state))
		_report(pop, "spawn", spawn_frames, spawn_ticks)
		_report(pop, "wave", frames, ticks)
		g.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	fort.queue_free()
	for i in 12: await get_tree().process_frame
	get_tree().quit()
