extends Node3D
## Native rehearsal and visual parity inspector. Combat results are recorded
## from v430, not fabricated by a simplified combat implementation.

var arena: Node3D
var cam: Camera3D
var catalog: Node3D
var models: Dictionary = {}
var walls: Dictionary = {}
var foes: Dictionary = {}
var missing_families: Dictionary = {}
var replay: Dictionary
var frames: Array
var map_id := ""
var play := false
var clock := 0.0
var cursor := 0
var held_right := false
var menu: Control
var toolbar: VBoxContainer
var title_label: Label
var track: HSlider
var dragging := false
var home: Transform3D
var viewport_lighting: WorldEnvironment
var sun: DirectionalLight3D
var restored_batches := 0
const LIVE = preload("res://scenes/live.gd")
var session: Node3D

func _ready() -> void:
	var smoke := OS.get_cmdline_user_args().has("--verify")
	catalog = load("res://assets/enemy-cast.glb").instantiate()
	_index_cast(catalog)
	_create_lighting()
	_create_ui()
	if OS.get_cmdline_user_args().has("--verify-orc-motion") or OS.get_cmdline_user_args().has("--capture-orc-motion"):
		preload("res://tests/orc_pose_qa.gd").run.call_deferred(self,OS.get_cmdline_user_args().has("--capture-orc-motion"))
	elif OS.get_cmdline_user_args().has("--verify-orc-tide") or OS.get_cmdline_user_args().has("--capture-orc-tide"):
		preload("res://tests/orc_tide.gd").run.call_deferred(self,OS.get_cmdline_user_args().has("--capture-orc-tide"))
	elif OS.get_cmdline_user_args().has("--verify-siege-hud"):
		verify_siege_hud()
	elif OS.get_cmdline_user_args().has("--verify-title-menu"):
		verify_title_menu.call_deferred()
	elif OS.get_cmdline_user_args().has("--verify-hero-rescue"):
		verify_hero_rescue()
	elif OS.get_cmdline_user_args().has("--verify-garrison"):
		verify_garrison()
	elif OS.get_cmdline_user_args().has("--verify-crew-repair"):
		verify_crew_repair()
	elif OS.get_cmdline_user_args().has("--verify-crew-focus"):
		verify_crew_focus()
	elif OS.get_cmdline_user_args().has("--verify-crew-load"):
		verify_crew_load()
	elif OS.get_cmdline_user_args().has("--verify-siege-rifts"):
		verify_siege_rifts()
	elif OS.get_cmdline_user_args().has("--verify-siege-ambience"):
		verify_siege_ambience()
	elif OS.get_cmdline_user_args().has("--verify-siege-audio"):
		verify_siege_audio()
	elif OS.get_cmdline_user_args().has("--verify-local-two"):
		verify_local_two()
	elif OS.get_cmdline_user_args().has("--verify-creator-save"):
		verify_creator_save()
	elif OS.get_cmdline_user_args().has("--verify-creator-reset"):
		verify_creator_reset()
	elif OS.get_cmdline_user_args().has("--verify-wall-support"):
		verify_wall_support()
	elif OS.get_cmdline_user_args().has("--verify-intermission"):
		verify_intermission()
	elif OS.get_cmdline_user_args().has("--verify-hex-flight"):
		verify_hex_flight()
	elif OS.get_cmdline_user_args().has("--verify-crowd-front"):
		verify_crowd_front()
	elif OS.get_cmdline_user_args().has("--verify-breach-repair"):
		verify_breach_repair()
	elif OS.get_cmdline_user_args().has("--verify-bat-hunt"):
		verify_bat_hunt()
	elif OS.get_cmdline_user_args().has("--verify-hero-boulder"):
		verify_hero_boulder()
	elif OS.get_cmdline_user_args().has("--verify-throwers"):
		verify_throwers()
	elif OS.get_cmdline_user_args().has("--verify-field-stones"):
		verify_field_stones()
	elif OS.get_cmdline_user_args().has("--verify-boulder"):
		verify_boulder()
	elif OS.get_cmdline_user_args().has("--verify-fort-test"):
		verify_fort_test()
	elif OS.get_cmdline_user_args().has("--verify-creator"):
		verify_creator()
	elif OS.get_cmdline_user_args().has("--verify-traps"):
		verify_traps()
	elif OS.get_cmdline_user_args().has("--verify-upgrades"):
		verify_upgrades()
	elif OS.get_cmdline_user_args().has("--verify-mounts"):
		verify_mounts()
	elif OS.get_cmdline_user_args().has("--verify-storeys"):
		verify_storeys()
	elif OS.get_cmdline_user_args().has("--verify-rune"):
		verify_rune()
	elif OS.get_cmdline_user_args().has("--verify-crew"):
		verify_crew()
	elif OS.get_cmdline_user_args().has("--verify-campaign"):
		verify_campaign()
	elif OS.get_cmdline_user_args().has("--verify-siege"):
		verify_siege()
	elif OS.get_cmdline_user_args().has("--verify-build"):
		verify_build()
	elif OS.get_cmdline_user_args().has("--verify-live"):
		verify_live()
	elif smoke:
		verify()
	else:
		menu.reopen()

func _index_cast(node: Node) -> void:
	if String(node.name).begins_with("Foe_"):
		models[String(node.name).trim_prefix("Foe_")] = node
	for child in node.get_children():
		_index_cast(child)

func _create_lighting() -> void:
	viewport_lighting = preload("res://scenes/fort_atmosphere.gd").new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#99a8ad")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d6dfdd")
	env.ambient_light_energy = 0.66
	viewport_lighting.environment = env
	add_child(viewport_lighting)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-49, -30, 0)
	sun.light_color = Color("#ffdfae")
	sun.light_energy = 0.94
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55
	sun.shadow_opacity = .88
	add_child(sun)
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.far = 275
	cam.current = true
	add_child(cam)

func _create_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	menu = preload("res://scenes/title_menu.gd").new()
	canvas.add_child(menu)
	menu.setup()
	menu.launch_requested.connect(_open_live)
	toolbar = VBoxContainer.new()
	toolbar.position = Vector2(28, 22)
	toolbar.add_theme_constant_override("separation", 9)
	canvas.add_child(toolbar)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 22)
	title_label.add_theme_color_override("font_shadow_color", Color("#16131a"))
	title_label.add_theme_constant_override("shadow_offset_x", 2)
	title_label.add_theme_constant_override("shadow_offset_y", 2)
	toolbar.add_child(title_label)
	var buttons := HBoxContainer.new()
	toolbar.add_child(buttons)
	for row in [["Осада / пауза", _toggle], ["Сначала", _rewind], ["Меню", _show_menu]]:
		var b := Button.new()
		b.text = row[0]
		b.pressed.connect(row[1])
		buttons.add_child(b)
	track = HSlider.new()
	track.custom_minimum_size.x = 385
	track.step = 0.04
	track.value_changed.connect(_seek)
	track.drag_started.connect(func() -> void: dragging = true)
	track.drag_ended.connect(func(_changed: bool) -> void: dragging = false)
	toolbar.add_child(track)
	var help := Label.new()
	help.text = "WASD: камера  ·  ПКМ: обзор  ·  Колесо: приблизить  ·  R: исходный ракурс"
	help.add_theme_color_override("font_shadow_color", Color.BLACK)
	help.add_theme_constant_override("shadow_offset_x", 1)
	help.add_theme_constant_override("shadow_offset_y", 2)
	toolbar.add_child(help)
	toolbar.hide()

func _close_live() -> void:
	if is_instance_valid(session):
		cam.projection=Camera3D.PROJECTION_PERSPECTIVE
		if session.creator: session.creator.auto_save()
		if is_instance_valid(session.day_cycle): session.day_cycle.reset_lighting()
		if is_instance_valid(session.arcade_horde): session.arcade_horde.restore_light()
		remove_child(session)
		session.queue_free()
		session = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _open_live(id: String, mode := "normal", staged := false) -> void:
	_close_live()
	if is_instance_valid(arena):
		remove_child(arena)
		arena.queue_free()
		arena = null
	map_id = ""
	play = false
	toolbar.hide()
	session = LIVE.new()
	add_child(session)
	session.return_to_menu.connect(_leave_live)
	session.restart_fort.connect(_restart_fort.bind(session,id),CONNECT_DEFERRED)
	session.open(id,cam,true,mode,sun,viewport_lighting.environment)
	menu.hide()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if mode in ["orc_tide","arcade_horde"] else Input.MOUSE_MODE_CAPTURED
	if mode in ["fort_test","orc_tide"]:
		session.fort_test.staged=staged
		if not staged: _start_fort_entry.call_deferred(session)

func _start_fort_entry(requester: Node3D) -> void:
	if not is_instance_valid(requester) or requester!=session or not requester.fort_test: return
	requester.siege.begin()

func _restart_fort(staged: bool, requester: Node3D, id: String) -> void:
	if is_instance_valid(requester) and requester==session and requester.arcade_horde:
		_open_live(id,"arcade_horde")
		return
	# Two input events from a departing session must not reopen it or reset
	# the newly loaded scenario. Esc between request and dispatch wins.
	if not is_instance_valid(requester) or requester!=session or not requester.fort_test: return
	_open_live(id,"orc_tide" if requester.fort_test.orc_tide else "fort_test",staged)

func _leave_live() -> void:
	_close_live()
	menu.reopen()

func _open_map(id: String) -> void:
	_close_live()
	if is_instance_valid(arena):
		remove_child(arena)
		arena.queue_free()
	walls.clear()
	foes.clear()
	missing_families.clear()
	map_id = id
	replay = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + id + ".json"))
	frames = replay.frames
	arena = Node3D.new()
	add_child(arena)
	for part in ["scene", "fort", "heroes"]:
		var path := "res://assets/%s-%s.glb" % [id, part]
		var gltf_path := "res://assets/%s-%s.gltf" % [id, part]
		if ResourceLoader.exists(gltf_path):
			path = gltf_path
		var instance: Node = load(path).instantiate()
		arena.add_child(instance)
		if part == "fort":
			_index_buildings(instance)
	_restore_batches()
	preload("res://scenes/meadow.gd").apply(arena,id)
	var q: Array = replay.meta.camera.quat
	var p: Array = replay.meta.camera.pos
	cam.global_transform = Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3])), Vector3(p[0], p[1], p[2]))
	# Three.js declares vertical FOV; use vertical FOV even when the window is resized.
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.fov = float(replay.meta.camera.fov)
	home = cam.global_transform
	track.min_value = 0.0
	track.max_value = float(frames[-1].t)
	_rewind()
	menu.hide()
	toolbar.show()

func _restore_batches() -> void:
	preload("res://scenes/map_palette.gd").restore_world(arena)
	restored_batches = 0
	var by_name := {}
	for node in arena.find_children("NativeBatch_*", "MeshInstance3D", true, false):
		by_name[String(node.name)] = node
	for row in replay.instanceSets:
		if not by_name.has(row.key):
			continue
		var marker: MeshInstance3D = by_name[row.key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = row.colors != null
		batch.mesh = marker.mesh
		var array: Array = row.matrices
		batch.instance_count = int(array.size() / 16.0)
		for j in batch.instance_count:
			var i := j * 16
			var x := Vector3(array[i], array[i + 1], array[i + 2])
			var y := Vector3(array[i + 4], array[i + 5], array[i + 6])
			var z := Vector3(array[i + 8], array[i + 9], array[i + 10])
			batch.set_instance_transform(j, Transform3D(Basis(x, y, z), Vector3(array[i + 12], array[i + 13], array[i + 14])))
			if batch.use_colors:
				batch.set_instance_color(j, Color(row.colors[j * 3], row.colors[j * 3 + 1], row.colors[j * 3 + 2]))
		var inst := MultiMeshInstance3D.new()
		inst.name = row.key + "_instances"
		inst.multimesh = batch
		preload("res://scenes/map_palette.gd").restore_batch_colors(inst, row.matrices)
		inst.transform = marker.transform
		marker.get_parent().add_child(inst)
		marker.hide()
		restored_batches += 1

func _index_buildings(node: Node) -> void:
	if String(node.name).begins_with("Build_"):
		walls[String(node.name).trim_prefix("Build_")] = node
	for child in node.get_children():
		_index_buildings(child)

func _toggle() -> void:
	if map_id.is_empty() or menu.visible:
		return
	if clock >= float(frames[-1].t):
		_rewind()
	play = not play

func _rewind() -> void:
	play = false
	clock = 0.0
	cursor = 0
	track.set_value_no_signal(0.0)
	_draw_frame()

func _show_menu() -> void:
	play = false
	menu.reopen()
	toolbar.hide()

func _seek(value: float) -> void:
	if frames.is_empty():
		return
	clock = value
	cursor = 0
	_draw_frame()

func _draw_frame() -> void:
	while cursor + 1 < frames.size() and float(frames[cursor + 1].t) <= clock:
		cursor += 1
	var f: Dictionary = frames[cursor]
	var lost := {}
	for id in f.lost:
		lost[str(id)] = true
	for id in walls:
		walls[id].visible = not lost.has(id)
	var active := {}
	var following := {}
	var weight := 0.0
	if cursor + 1 < frames.size():
		var second: Dictionary = frames[cursor + 1]
		weight = clampf((clock - float(f.t)) / maxf(float(second.t) - float(f.t), 0.01), 0.0, 1.0)
		for next in second.foes:
			following[str(next[0])] = next
	for row in f.foes:
		var id := str(row[0])
		var key := str(row[8])
		if not models.has(key):
			missing_families[key] = true
			continue
		active[id] = true
		if not foes.has(id):
			var instance: Node3D = models[key].duplicate(0)
			arena.add_child(instance)
			foes[id] = instance
		var node: Node3D = foes[id]
		var future: Array = following.get(id, row)
		node.position = Vector3(row[3], row[4], row[5]).lerp(Vector3(future[3], future[4], future[5]), weight)
		node.rotation.y = lerp_angle(-float(row[6]), -float(future[6]), weight)
	for id in foes.keys():
		if not active.has(id):
			foes[id].queue_free()
			foes.erase(id)
	var clock_label := "%d:%02d" % [int(clock) / 60, int(clock) % 60]
	title_label.text = "%s  ·  Запись v430  ·  %s  ·  Появилось %d / %d" % [map_id.capitalize(), clock_label, int(f.spawn), int(replay.meta.total)]
	if cursor == frames.size() - 1:
		var stats: Array = replay.result.stats
		title_label.text = "%s  ·  Остановлено %s  ·  Потеряно построек: %s  ·  %s" % [map_id.capitalize(), stats[0][1], stats[2][1], stats[-1][1]]

func _process(delta: float) -> void:
	if map_id.is_empty() or menu.visible:
		return
	if play and not dragging:
		clock = minf(clock + delta, float(frames[-1].t))
		track.set_value_no_signal(clock)
		_draw_frame()
		if cursor == frames.size() - 1:
			play = false
	var direction := Vector3.ZERO
	var basis := cam.global_transform.basis
	if Input.is_physical_key_pressed(KEY_W): direction -= basis.z
	if Input.is_physical_key_pressed(KEY_S): direction += basis.z
	if Input.is_physical_key_pressed(KEY_A): direction -= basis.x
	if Input.is_physical_key_pressed(KEY_D): direction += basis.x
	if direction.length_squared() > 0.001:
		cam.position += direction.normalized() * (16.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 7.0) * delta

func _unhandled_input(event: InputEvent) -> void:
	if map_id.is_empty() or menu.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE: _toggle()
			KEY_R: cam.global_transform = home
			KEY_ESCAPE: _show_menu()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			held_right = event.pressed
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam.position -= cam.global_transform.basis.z * 1.2
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam.position += cam.global_transform.basis.z * 1.2
	if event is InputEventMouseMotion and held_right and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		cam.rotation.y -= event.relative.x * 0.003
		cam.rotation.x = clampf(cam.rotation.x - event.relative.y * 0.003, -1.50, 1.50)

func verify() -> void:
	var failed := false
	for id in ["compact", "frontier"]:
		_open_map(id)
		var present := 0
		var maximum := 0
		for f in frames:
			maximum = maxi(maximum, f.foes.size())
			for row in f.foes:
				if not models.has(str(row[8])): missing_families[str(row[8])] = true
				else: present += 1
		_seek(float(frames[-1].t))
		var hidden := 0
		for wall in walls.values():
			if not wall.visible: hidden += 1
		var result_ok: bool = restored_batches == replay.instanceSets.size() and restored_batches > 0 and walls.size() == 82 and maximum >= 30 and present > 0 and missing_families.is_empty() and int(frames[-1].spawn) == 96 and hidden == int(replay.result.stats[2][1])
		failed = failed or not result_ok
		print("PORT ", id, " buildings=", walls.size(), " peak=", maximum, " spawned=", int(frames[-1].spawn), " lost=", hidden, " batches=", restored_batches, "/", replay.instanceSets.size(), " cast_missing=", missing_families.keys(), " ok=", result_ok)
	get_tree().quit(1 if failed else 0)

func _exit_tree() -> void:
	if is_instance_valid(catalog):
		catalog.free()

func verify_live() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/web-v430.json"))
	var failures: Array = []
	for example in golden.cases:
		var id := String(example.map).to_lower()
		var g := LIVE.new()
		add_child(g)
		g.open(id,cam,false)
		if g.meshes.is_empty() or g.batches.size()!=g.data.instanceSets.size() or not is_instance_valid(g.actor) or g.motion_keys.size()!=6:
			failures.append(id+": scene, batches or actor pivots")
		var spawn: Vector2 = g.position_xz
		for i in range(25): g.tick(.02,Vector2.DOWN,true)
		if g.position_xz.distance_to(spawn)<3.35: failures.append(id+": real movement")
		g.jump()
		var apex := 0.0
		var jump_start: Vector2 = g.position_xz
		for i in range(70):
			g.tick(.02,Vector2.DOWN if i<17 else Vector2.ZERO,true)
			apex=maxf(apex,g.air)
		if not is_equal_approx(g.air,0.0) or apex<1.6 or apex>1.8 or jump_start.distance_to(g.position_xz)<1.9:
			failures.append(id+": running jump / landing")
		for example_tree in example.harvest:
			var root: Dictionary = g.resources[example_tree.input.targetId]
			var at := Vector2(root.x,root.z)
			g.position_xz = at+Vector2(1.9,0)
			g.pace = Vector2.ZERO
			for i in range(30): g.tick(.02,Vector2.LEFT)
			if g.position_xz.distance_to(at)<.66 or g.position_xz.distance_to(at)>1.25:
				failures.append(id+": standing tree collision "+str(g.position_xz.distance_to(at)))
			g.position_xz=at+Vector2(2.4,0)
			g.pace=Vector2.ZERO
			var result := []
			var expected: Array = example_tree.hitHp
			for i in expected.size():
				if not g.attack(root.id): failures.append(id+": attack was rejected")
				g.tick(.05,Vector2.ZERO)
				if int(root.hp)!=int(expected[i])+1: failures.append(id+": applies damage before contact")
				for j in range(29): g.tick(.02,Vector2.ZERO)
				result.append(int(root.hp))
			if result!=expected.map(func(v: Variant) -> int: return int(v)):
				failures.append(id+": hp sequence "+str(result))
			if g.stock!=example_tree.after.stock or g.bag!=example_tree.after.bag or g.events.back()!=example_tree.event:
				failures.append(id+": exact harvest payout / event "+str(g.events))
			if g.meshes.has(root.id) and g.meshes[root.id].visible:
				failures.append(id+": harvested tree still visible")
			for i in range(55): g.tick(.02,Vector2.LEFT)
			if g.position_xz.x>at.x-.75: failures.append(id+": felled tree still blocks path")
		g.position_xz=Vector2(g.data.meta.chest.x,g.data.meta.chest.z+2.0)
		var wood := int(g.stock.wood)
		if not g.deposit() or g.bag.wood!=0 or g.stock.wood!=wood+4 or g.deposit():
			failures.append(id+": deposit or duplicate deposit")
		print("LIVE ",id," scene_batches=",g.batches.size()," harvest=",g.events," apex=",apex)
		remove_child(g)
		g.free()
	for error in failures:
		push_error(error)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_build() -> void:
	var golden: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/web-v430.json"))
	var failures: Array = []
	for example in golden.cases:
		var id := String(example.map).to_lower()
		_open_live(id)
		var g: Node3D = session
		g.updating=false
		var b: Node3D = g.build
		var opener: Array = example.opener
		var fence_at := Vector2(opener[0].input.x,opener[0].input.z)
		var tower_at := Vector2(opener[3].input.x,opener[3].input.z)
		var start_stock: Dictionary = g.stock.duplicate()
		if b.place("fence",fence_at,0)!="" or g.stock!=start_stock:
			failures.append(id+": out-of-range placement spent materials")
		g.position_xz=fence_at+Vector2.DOWN*2.7
		var input := InputEventKey.new()
		input.physical_keycode=KEY_2
		input.pressed=true
		g.updating=true
		g._unhandled_input(input)
		g.updating=false
		g._update_view(.016,true)
		b.preview()
		if b.selected!="fence" or not is_instance_valid(b.ghost) or not b.ghost.visible or b.overlay.mesh==null:
			failures.append(id+": menu path failed to render preview")
		var fence_id: String = b.place("fence",fence_at,0)
		if fence_id.is_empty() or g.stock!=opener[0].economy.stock or b.items.fence!=1:
			failures.append(id+": starter fence and inventory")
		if not b.fortify(fence_id) or not b.records.has(fence_id) or b.records[fence_id].type!="wall" or b.records[fence_id].hp!=opener[1].piece.hp or g.stock!=opener[1].economy.stock:
			failures.append(id+": exact wall upgrade and stock")
		b.items.wall=1
		var blocked: String = b.place("wall",fence_at,0)
		if blocked!="" or b.items.wall!=opener[2].wallKitsAfter or b.records.size()!=opener[2].pieceCount or g.stock!=opener[2].economy.stock:
			failures.append(id+": overlapping placement not atomic")
		if b.place("turret",tower_at,0)!="":
			failures.append(id+": built without a kit")
		g.position_xz=fence_at+Vector2.DOWN*1.72
		g.pace=Vector2.ZERO
		g.jump()
		for i in 55: g.tick(.02,Vector2.UP,true)
		if g.position_xz.y<fence_at.y+.52:
			failures.append(id+": sprint/jump passed through stone wall")
		g.position_xz=Vector2(g.data.meta.workbench.x,g.data.meta.workbench.z+1.4)
		g.pace=Vector2.ZERO
		if not b.craft("turret") or g.stock!=opener[3].economy.stock:
			failures.append(id+": exact ballista craft cost")
		g.position_xz=tower_at+Vector2.DOWN*2.7
		var rig_id: String=b.place("turret",tower_at,0)
		if rig_id.is_empty() or b.items.turret!=0 or b.records[rig_id].ammo!=6 or g.stock!=opener[3].economy.stock:
			failures.append(id+": ballista inventory or ammo")
		var rotated: Dictionary=b.snap("wall",Vector2(-1,7),1)
		if posmod(int(rotated.x),2)!=0 or posmod(int(rotated.z),2)!=1:
			failures.append(id+": wrong rotated wall grid")
		var result := []
		for row in b.records.values(): result.append([row.type,row.x,row.z,row.hp,row.ammo])
		print("BUILD ",id," fort=",result," stock=",g.stock)
		_leave_live()
	for failure in failures: push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func _live_key(g: Node3D, code: int) -> void:
	var key := InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	g.updating=true
	g._unhandled_input(key)
	# Legacy battle tests exercise raid internals after Enter. Advance the
	# real dusk here, not in gameplay input and not by bypassing the gate.
	if code==KEY_ENTER and is_instance_valid(g.day_cycle):
		for step in 2:
			if g.day_cycle.phase not in [&"dusk",&"dawn"]: break
			g.day_cycle.tick(g.day_cycle.seconds_left()+.001)
	g.updating=false

func verify_siege() -> void:
	var failures := []
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		# Put two already damaged panels on the northern approach to exercise a breach.
		var walls_by_id := {}
		for x in [-1,1]:
			var at := Vector2(x,-8)
			g.position_xz=at+Vector2.DOWN*2.7
			var key: String=b.place("fence",at,0)
			if not key.is_empty():
				walls_by_id[key]=b.records[key]
				walls_by_id[key].hp=4
		if walls_by_id.size()!=2: failures.append(id+": legal pre-wave wall placement")
		g.position_xz=Vector2(g.data.meta.workbench.x,g.data.meta.workbench.z+1.4)
		var made: bool=b.craft("turret")
		var pos := Vector2(4,-6)
		g.position_xz=pos+Vector2.DOWN*2.6
		var rig_id: String=b.place("turret",pos,0)
		if not made or rig_id=="": failures.append(id+": legal ballista placement")
		_live_key(g,KEY_ENTER)
		if raid.phase!="wave" or raid.first_rig!=rig_id: failures.append(id+": Enter did not start live wave")
		if rig_id=="":
			_leave_live()
			continue
		var rig: Dictionary=b.records[rig_id]
		_live_key(g,KEY_Q)
		if rig.ammo!=6 or raid.first_shot: failures.append(id+": early volley spent ammo")
		var prev := {}
		var pass_before := false
		var cross_after := false
		var contacted := false
		for i in 5600:
			# Wait until the first actual target enters range, then use the player input.
			if not raid.first_shot and not raid._target(rig).is_empty():
				_live_key(g,KEY_Q)
				_live_key(g,KEY_Q)
				if rig.ammo!=5: failures.append(id+": manual volley/duplicate cost")
			g.tick(.02,Vector2.ZERO)
			for foe in raid.enemies:
				var before: Vector2=prev.get(foe.id,foe.at)
				var after: Vector2=foe.at
				prev[foe.id]=after
				for row in walls_by_id.values():
					if before.y>=float(row.z) or after.y<float(row.z): continue
					# Test the position at the actual plane crossing, not a lane
					# the foe may have re-entered after walking around a flank.
					var cross_x := lerpf(before.x,after.x,inverse_lerp(before.y,after.y,float(row.z)))
					if absf(cross_x-float(row.x))>.75: continue
					if int(row.hp)>0: pass_before=true
					else: cross_after=true
			if raid.phase!="wave": break
		var shots: Array=g.events.filter(func(e): return e.kind=="shoot")
		var broken: Array=g.events.filter(func(e): return e.kind=="breach")
		contacted=g.events.any(func(e): return e.kind=="raidHit")
		if shots.size()<2 or shots[0].firstVolleyBy!="host" or shots[0].hp_before!=30 or shots[0].hp_after!=0 or shots[1].firstVolleyBy!="":
			failures.append(id+": live first volley or follow-up automatic fire")
		if not contacted or broken.is_empty() or pass_before or not cross_after: failures.append(id+": intact wall/crossing after breach")
		if raid.spawn_index!=400 or raid.fire==300: failures.append(id+": queue or damage to actual hearth")
		print("SIEGE ",id," phase=",raid.phase," spawns=",raid.spawn_index," shots=",shots.size()," broken=",broken.size()," crossing=",cross_after," wall_clipping=",pass_before," fire=",raid.fire)
		_leave_live()
		_verify_active_siege(id,failures)
	for failure in failures: push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_active_siege(id: String, failures: Array) -> void:
	_open_live(id)
	var g: Node3D=session
	g.updating=false
	var b: Node3D=g.build
	var raid: Node3D=g.siege
	g.position_xz=Vector2(g.data.meta.workbench.x,g.data.meta.workbench.z+1.4)
	b.craft("turret")
	var pos := Vector2(4,-6)
	g.position_xz=pos+Vector2.DOWN*2.6
	var rig_id: String=b.place("turret",pos,0)
	if rig_id=="":
		failures.append(id+": active test ballista")
		_leave_live()
		return
	var rig: Dictionary=b.records[rig_id]
	_live_key(g,KEY_ENTER)
	# This checks manual axe defence and auto fire with a single ballista.
	# Keep the original 18-actor training scale for that mechanic. The
	# complete surrounding assault is tested in verify_siege and verify_campaign.
	var north: Array=raid.opening.queue.filter(func(e): return e.gate==0)
	raid.opening.queue=north.slice(0,18)
	var target_time := -1.0
	for i in 1900:
		g.tick(.02,Vector2.ZERO)
		if target_time<0 and not raid._target(rig).is_empty(): target_time=raid.elapsed
		if raid.first_shot: break
	if not raid.first_shot or rig.ammo!=5 or target_time<0 or absf(raid.elapsed-target_time-2.65)>.03:
		failures.append(id+": automatic fallback near an operator")
	# Aim and strike through the same mouse handler used by the game. Enemy
	# positions remain fully simulated. Start the defender inside the yard.
	g.position_xz=Vector2(0,-3.9)
	for i in 3900:
		var action := InputEventMouseButton.new()
		action.button_index=MOUSE_BUTTON_LEFT
		action.pressed=true
		var nearest := {}
		var distance := 3.18
		for e in raid.enemies:
			if e.hp<=0: continue
			var gap: float=g.position_xz.distance_to(e.at)
			if gap<distance:
				distance=gap
				nearest=e
		if not nearest.is_empty() and g.now>=g.attack_at:
			var dir: Vector2=g.position_xz.direction_to(nearest.at)
			g.yaw=-atan2(dir.x,-dir.y)
			g._update_view(.016,true)
			g.updating=true
			g._unhandled_input(action)
			action.pressed=false
			g._input(action)
			g.updating=false
		g.tick(.02,Vector2.ZERO)
		if raid.phase!="wave": break
	var hits: Array = g.events.filter(func(e): return e.kind=="axeHit")
	# A watch assist may leave the first runner below its original 30 HP.
	if hits.is_empty() or hits[0].damage!=29 or hits[0].hp!=maxi(0,int(hits[0].hp_before)-29):
		failures.append(id+": live axe contact or host damage")
	if raid.phase!="prep" or raid.wave!=2 or raid.kills!=18 or raid.fire<=0 or raid.last_clear.wave!=1: failures.append(id+": an actively defended wave should be winnable")
	print("DEFENDED ",id," phase=",raid.phase," axe_hits=",hits.size()," killed=",raid.kills," fire=",raid.fire)
	_leave_live()

func verify_campaign() -> void:
	var failures := []
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		if raid.fire!=300: failures.append(id+": max hearth on first load")
		var pos := Vector2(4,-6)
		g.position_xz=Vector2(g.data.meta.workbench.x,g.data.meta.workbench.z+1.4)
		b.craft("turret")
		var pre_bolts: Dictionary=g.stock.duplicate()
		_live_key(g,KEY_T)
		if int(b.items.bolts)!=12 or g.stock.wood!=pre_bolts.wood-1 or g.stock.stone!=pre_bolts.stone-1:
			failures.append(id+": actual ammo craft cost")
		g.position_xz=pos+Vector2.DOWN*2.6
		var rig_id: String=b.place("turret",pos,0)
		if rig_id.is_empty():
			failures.append(id+": campaign test ballista")
			_leave_live()
			continue
		var rig: Dictionary=b.records[rig_id]
		_live_key(g,KEY_T)
		if int(rig.ammo)!=18 or int(b.items.bolts)!=0: failures.append(id+": reload was not manual/atomic")
		rig.hp=70
		_live_key(g,KEY_J)
		if int(rig.hp)!=119 or int(b.items.repair)!=0: failures.append(id+": repair kit consumption")
		# Use stock pre/post to check exactly-once rewards while advancing
		# full production queues. Damage injection is a test-only speed-up.
		var sizes := []
		var bat_low := false
		var bat_pivot := false
		var spider_pivots := 0
		var kinds := {}
		for round in [1,2,3,4,6,9,65]:
			if int(raid.wave)!=round:
				# Jump to independently selected seeds only after 1→2→3→4.
				if round<=4: failures.append(id+": sequential wave stopped before "+str(round))
				raid.wave=round
			var before: Dictionary=g.stock.duplicate()
			var event_index: int=g.events.size()
			_live_key(g,KEY_ENTER)
			var expected: int=raid.opening.queue.size()
			if expected!=400: failures.append(id+": production horde count "+str(round))
			var observed := 0
			for i in 5600:
				g.tick(.025,Vector2.ZERO)
				observed=maxi(observed,raid.enemies.size())
				for foe in raid.enemies:
					kinds[foe.family]=true
					if foe.family=="flyer":
						bat_pivot=bat_pivot or foe.parts.has("WingL") and foe.parts.has("WingR")
						bat_low=bat_low or float(foe.lift)<.55
						if round==2 and float(foe.lift)>.55: continue
					if foe.family=="brute":
						spider_pivots=maxi(spider_pivots,foe.parts.keys().filter(func(k): return String(k).begins_with("Leg")).size())
					raid._damage(foe,999,Vector2(0,-12))
				if raid.phase!="wave": break
			var reference: Dictionary=raid._supplies(round)
			if raid.phase!="prep" or raid.wave!=round+1 or raid.last_clear.wave!=round or raid.kills!=expected:
				failures.append(id+": queue/transition wave "+str(round))
				break
			if g.stock.wood!=before.wood+reference.wood or g.stock.stone!=before.stone+reference.stone or g.stock.shard!=before.shard+reference.shard:
				failures.append(id+": clear reward wave "+str(round))
			var log_rows: Array=g.events.slice(event_index)
			# The hearth dive descends to .42 m. A direct dive at the host
			# connects at .63 m and can be intercepted in the same tick.
			if round==2 and log_rows.any(func(e): return e.kind=="batHuntEnd" and e.hit):
				bat_low=true
			var finals: Array=log_rows.filter(func(e): return e.kind=="waveCleared")
			var openings: Array=log_rows.filter(func(e): return e.kind=="portalOpen")
			if finals.size()!=1 or openings.size()!=4 or observed>int(raid._wave_plan(round).cap):
				failures.append(id+": real front/cap/completion wave "+str(round))
			sizes.append(expected)
		if not bat_low or not bat_pivot or spider_pivots!=8 or not kinds.has("bone") or not kinds.has("mage") or not kinds.has("champion"):
			failures.append(id+": diverse enemy types or authored limb pivots not exercised "+str(kinds)+" bat "+str(bat_low)+"/"+str(bat_pivot)+" legs "+str(spider_pivots))
		print("CAMPAIGN ",id," waves=",sizes," families=",kinds.keys()," bat_dive=",bat_low," wings=",bat_pivot," spider_legs=",spider_pivots)
		if id=="frontier": _verify_reinforcement_budget(g,failures)
		_leave_live()
	for failure in failures: push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_reinforcement_budget(g: Node3D, failures: Array) -> void:
	var raid: Node3D=g.siege
	raid.wave=6
	_live_key(g,KEY_ENTER)
	var peak := 0
	# Lower only the diagnostic limit so we can exercise the paused dispatcher
	# with the real wave queue, even when the regular wave allows all 400.
	raid.opening.cap=84
	for frame in 1250:
		g.tick(.02,Vector2.ZERO)
		peak=maxi(peak,raid.enemies.size())
		if raid.departure_delay>.28: break
	var sent: int=raid.spawn_index
	var index: int=g.events.size()
	var queued: int=raid.opening.queue.size()-sent
	var refill := mini(4,queued)
	var open_seats: int=int(raid.opening.cap)-raid.enemies.size()
	if raid.departure_delay<=0 or peak!=int(raid.opening.cap) or sent>=raid.opening.queue.size() or raid.phase!="wave":
		failures.append("Frontier: late live budget never applied")
		return
	# Free four actual simulation entities and confirm the same queue resumes,
	# with no more enemies than the capacity at any point.
	for i in 4: raid._damage(raid.enemies[i],999,Vector2.ZERO)
	for frame in 95:
		g.tick(.02,Vector2.ZERO)
		peak=maxi(peak,raid.enemies.size())
	var fresh: Array=g.events.slice(index)
	var arrivals: Array=fresh.filter(func(e): return e.kind=="spawn")
	var fallen: int=fresh.filter(func(e): return e.kind=="foeDown").size()
	var spawned:=arrivals.size()
	if spawned<refill or spawned>mini(queued,open_seats+fallen) or raid.spawn_index!=sent+spawned or peak>int(raid.opening.cap):
		failures.append("Frontier: cap dropped or duplicated its paused reinforcements")
	for i in spawned:
		var id_expected: String="w%d-foe-%d"%[raid.wave,sent+i+1]
		var portal: String=g.data.meta.portals[int(raid.opening.queue[sent+i].portal)].id
		if arrivals[i].id!=id_expected or arrivals[i].portal!=portal:
			failures.append("Frontier: resumed queue skipped an ID or changed portal")
	print("LATE_CAP frontier wave=6 peak=",peak," stalled_at=",sent," resumed=",spawned," real_kills=",fallen," hold=",raid.departure_delay)

func verify_crew() -> void:
	var failures := []
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var ai: Node3D=g.crew
		var start: Vector2=ai.at
		var leg_saw := false
		for i in 105:
			g.tick(.02,Vector2.LEFT)
			var foot: Array=ai.parts.FootL
			leg_saw=leg_saw or foot[0].position.distance_to(foot[1])>.055
		if start.distance_to(ai.at)<1.50 or not leg_saw:
			failures.append(id+": original guest model did not visibly follow on foot")
		for x in [-1,1]:
			var at := Vector2(x,-8)
			g.position_xz=at+Vector2.DOWN*2.7
			if b.place("fence",at,0).is_empty():
				failures.append(id+": legal wall missing for detour")
		# Reset only the actors to the identical preflight fixture: same
		# ground, camera-to-command input, and mandatory collision path.
		ai.at=Vector2(1,-5.35)
		ai.pace=Vector2.ZERO
		g.position_xz=Vector2(3.9,-4.9)
		g.pace=Vector2.ZERO
		var post := Vector2(1,-10)
		cam.position=Vector3(3.0,6.1,-3.9)
		cam.look_at(Vector3(post.x,g.ground(post),post.y))
		_live_key(g,KEY_B)
		if ai.order.is_empty() or post.distance_to(ai.order.point)>.32 or ai.route.size()<2:
			failures.append(id+": in-game guard command did not route around wall")
		var overlap := false
		for i in 280:
			g.tick(.02,Vector2.ZERO)
			overlap=overlap or b.blocking(ai.at,ai.at,0.0,.29,false)
			if ai.mode=="holding": break
		if overlap or ai.mode!="holding" or ai.at.distance_to(post)>.66:
			failures.append(id+": guard did not visibly reach the post without clipping")
		_live_key(g,KEY_B)
		if not ai.order.is_empty(): failures.append(id+": repeated B did not release a manual order")
		# Scale remaining HP for this breach fixture to the reduced damage
		# of the northern attackers. The real wave must still open the gap.
		for panel in b.records.values():
			if panel.type=="fence": panel.hp=3
		g.position_xz=Vector2(3.3,1.9)
		ai.at=Vector2(2.7,-4.6)
		ai.pace=Vector2.ZERO
		_live_key(g,KEY_ENTER)
		for i in 4800:
			g.tick(.02,Vector2.ZERO)
			if g.siege.phase!="wave": break
		var log: Array=g.events
		var auto: Array=log.filter(func(e): return e.kind=="crewPost" and e.auto and e.breach!="")
		var hits: Array=log.filter(func(e): return e.kind=="crewCover")
		if hits.is_empty() or not hits.all(func(e):return e.after>=1 and e.before-e.after<=10) or not hits.any(func(e):return e.shove):
			failures.append(id+": companion cover did not connect, shove or respect nonlethal rule")
		if auto.is_empty() or not log.any(func(e): return e.kind=="breach" and e.target==auto[0].breach):
			failures.append(id+": real breached wall did not dispatch companion")
		print("CREW ",id," moving_foot=",leg_saw," intact_wall_overlap=",overlap," support=",hits.size()," auto_breach_orders=",auto.size())
		_leave_live()
		_verify_crew_flank(id,failures)
	for failure in failures: push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_crew_flank(id: String, failures: Array) -> void:
	_open_live(id)
	var g: Node3D=session
	g.updating=false
	g.siege.wave=2
	g.position_xz=Vector2(2.5,-4.75)
	_live_key(g,KEY_ENTER)
	var warned := -1
	var sent := -1
	for i in 1800:
		g.tick(.02,Vector2.ZERO)
		warned=g.events.find_custom(func(e): return e.kind=="flankWarning" and e.portal=="west")
		sent=g.events.find_custom(func(e): return e.kind=="crewPost" and e.auto and e.front==1)
		if sent>=0 and warned>=0: break
	if warned<0 or sent<=warned: failures.append(id+": companion did not respond to actual second front warning")
	print("CREW_FRONT ",id," warning_event=",warned," followed=",sent)
	_leave_live()

func _rune_fixture(g: Node3D, at: Vector2, kind := "champion") -> Dictionary:
	g.siege._spawn({"type":kind,"portal":0})
	var foe: Dictionary=g.siege.enemies.back()
	foe.id+=":probe-%d"%g.siege.enemies.size()
	foe.at=at
	foe.goal=at
	foe.stun=300.0
	return foe

func _rune_tap(g: Node3D) -> void:
	var action := InputEventMouseButton.new()
	action.button_index=MOUSE_BUTTON_LEFT
	action.pressed=true
	g.updating=true
	g._unhandled_input(action)
	action.pressed=false
	g._input(action)
	g.updating=false

func verify_rune() -> void:
	var failures := []
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var r: Node3D=g.rune_hammer
		var raid: Node3D=g.siege
		var fx: Node3D=r.feedback
		fx.make_visuals()
		var w := Vector2(g.data.meta.workbench.x,g.data.meta.workbench.z+1.4)
		g.position_xz=w
		_live_key(g,KEY_5)
		if r.made: failures.append(id+": hammer forged before first wave")
		_live_key(g,KEY_ENTER)
		var first_purse:int=raid.opening.queue.size()
		for i in 1900:
			g.tick(.02,Vector2.ZERO)
			for foe in raid.enemies:
				if foe.hp>0: raid._damage(foe,999,Vector2.ZERO)
			if raid.phase!="wave": break
		if raid.wave!=2 or raid.kills!=first_purse or g.progress.coins!=first_purse: failures.append(id+": native night-one purse")
		g.position_xz=Vector2(0,-3.9)
		var supplies: Dictionary=g.stock.duplicate()
		_live_key(g,KEY_P)
		if g.progress.camp_level!=2 or g.progress.coins!=first_purse-1 or g.stock.wood!=supplies.wood-2 or g.stock.stone!=supplies.stone-1:
			failures.append(id+": actual camp spend")
		g.position_xz=w
		supplies=g.stock.duplicate()
		_live_key(g,KEY_5)
		_live_key(g,KEY_U)
		if not r.made or not r.rune or not r.carried.visible or r.axe_mesh.visible or g.stock.wood!=supplies.wood-2 or g.stock.stone!=supplies.stone-4 or g.stock.shard!=supplies.shard-1:
			failures.append(id+": forge/engrave spend and display")
		# Isolate fictional motion contacts without waiting for the west
		# patrol to cross the large map. The input and simulation are live.
		g.position_xz=Vector2(0,-5.7)
		g.yaw=0.0
		_live_key(g,KEY_ENTER)
		raid.spawn_index=raid.opening.queue.size()
		# The 0.95 m lightning spacing fits orcs, not overlapping champions.
		var out: Dictionary=_rune_fixture(g,Vector2(0,-8.25),"orc")
		var inbound: Dictionary=_rune_fixture(g,Vector2(1.45,-8.3),"orc")
		var arc_one := _rune_fixture(g,Vector2(-1.0,-8.25),"orc")
		var arc_two := _rune_fixture(g,Vector2(-1.95,-8.25),"orc")
		var node_count: int=r.carried.find_children("*","MeshInstance3D",true,false).size()
		_live_key(g,KEY_C)
		_live_key(g,KEY_C)
		if r.flight.get("phase","")!="out" or r.carried.visible or not r.thrown.visible or node_count<2:
			failures.append(id+": original model or early recall gate")
		for i in 16: g.tick(.02,Vector2.ZERO)
		var outgoing_readable: bool=fx.trail_stage=="out" and fx.links[0].visible and fx.links[0].material_override==fx.metal
		var clock_scale := Engine.time_scale
		var before_call: int=r.charge
		g.position_xz=Vector2(2.28,-5.7)
		_live_key(g,KEY_C)
		var retrace: Array[Vector2]=[]
		var returning_readable:=false
		for i in 50:
			g.tick(.02,Vector2.ZERO)
			if r.flight.is_empty(): break
			retrace.append(Vector2(r.flight.at.x,r.flight.at.z))
			returning_readable=returning_readable or fx.trail_stage=="back" and fx.links[0].visible and fx.links[0].material_override==fx.return_ink
		if not outgoing_readable or not returning_readable or fx.cue_tag!="catch" or fx.live_bursts.is_empty() or fx.links.any(func(n): return n.visible):
			failures.append(id+": out/back trail and catch burst did not follow live flight")
		if float(fx.pose_cue(g.now+.06))<=0.0 or float(fx.pose_cue(g.now+.30))!=0.0 or Engine.time_scale!=clock_scale:
			failures.append(id+": catch pose failed to recover or altered world clock")
		var hits: Array = g.events.filter(func(e): return e.kind=="runeHit")
		var out_hits: Array=hits.filter(func(e): return e.tag=="out")
		var back_hits: Array=hits.filter(func(e): return e.tag=="back")
		var arcs: Array=hits.filter(func(e): return e.tag=="arc")
		var recall: bool=g.events.any(func(e): return e.kind=="runeTurn" and e.manual)
		if out_hits.is_empty() or out_hits[0].target!=out.id or out_hits[0].requested!=29 or before_call!=17 or r.charge!=17:
			failures.append(id+": actual outward hits and one-only charge")
		if not recall or not r.flight.is_empty() or not r.carried.visible or r.thrown.visible or retrace.size()<3 or back_hits.size()!=1 or back_hits[0].target!=inbound.id or back_hits[0].requested!=17:
			failures.append(id+": manual curved return and catch")
		if arcs.size()!=2 or arcs[0].target!=arc_one.id or arcs[0].requested!=13 or arcs[1].target!=arc_two.id or arcs[1].requested!=8:
			failures.append(id+": chained rune damage")
		# Charge only on real contact. Use heavy targets so charge can be
		# checked at full 26 per strike instead of runner HP overkill.
		for foe in raid.enemies:
			foe.at=Vector2(11,-12)
			foe.stun=300.0
			foe.push=Vector2.ZERO
		g.position_xz=Vector2(0,-5.7)
		g.yaw=0.0
		var heavy := _rune_fixture(g,Vector2(0,-7.4))
		_live_key(g,KEY_H)
		if r.empowered(): failures.append(id+": undercharged activation")
		for tap in 4:
			for i in 38: g.tick(.02,Vector2.ZERO)
			heavy.at=Vector2(0,-7.4)
			heavy.hp=218
			heavy.stun=300.0
			heavy.push=Vector2.ZERO
			_rune_tap(g)
			for i in 10: g.tick(.02,Vector2.ZERO)
		if fx.cue_tag!="melee" or fx.live_bursts.size()>fx.MAX_BURSTS:
			failures.append(id+": melee impact cue missing or not bounded")
		if int(r.charge)!=100: failures.append(id+": qualifying hits did not fill meter")
		# Exercise the authored lightning geometry as well, even under the
		# headless renderer. No visual or FPS claim comes from this test.
		r.core=r._color(Color.WHITE)
		r.ink=r._color(Color.SKY_BLUE)
		var nodes_before: int=r.get_child_count()
		_live_key(g,KEY_H)
		if r.get_child_count()<nodes_before+6: failures.append(id+": storm spoke meshes")
		if not r.empowered() or r.charge!=0 or absf(r.speed()-1.17)>.001:
			failures.append(id+": God Mode duration/speed or charge consumption")
		var ends: float=r.thunder_end
		var start: float=g.now
		for i in 40: g.tick(.02,Vector2.ZERO)
		heavy.at=Vector2(0,-7.4)
		heavy.hp=218
		heavy.stun=300.0
		heavy.push=Vector2.ZERO
		_rune_tap(g)
		for i in 11: g.tick(.02,Vector2.ZERO)
		var last: Dictionary=g.events.filter(func(e): return e.kind=="runeHit").back()
		if last.requested!=56 or r.charge!=0 or absf(ends-start-7.0)>.001:
			failures.append(id+": God Mode hit multiplier")
		for i in 330: g.tick(.02,Vector2.ZERO)
		if r.empowered() or r.speed()!=1.0: failures.append(id+": God Mode did not expire")
		print("RUNE ",id," original_meshes=",node_count," out=",out_hits.size()," return=",back_hits.size()," arcs=",arcs.size()," meter=100 damage=",last.requested)
		_verify_rune_wall(g,failures)
		_leave_live()
	for failure in failures: push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func _verify_rune_wall(g: Node3D, errors: Array) -> void:
	var r: Node3D=g.rune_hammer
	var raid: Node3D=g.siege
	r.charge=0
	g.position_xz=Vector2(1,-5.3)
	g.yaw=0.0
	g.pace=Vector2.ZERO
	var fence_id: String=g.build.place("fence",Vector2(1,-8),0)
	if fence_id.is_empty() or not g.build.fortify(fence_id):
		errors.append(g.map_id+": test wall placement")
		return
	var extra := _rune_fixture(g,Vector2(1,-9.6))
	var hp: int=extra.hp
	_live_key(g,KEY_C)
	for i in 95: g.tick(.02,Vector2.ZERO)
	if extra.hp!=hp or r.charge!=0 or not r.flight.is_empty(): errors.append(g.map_id+": miss or wall generated damage/charge")
	raid.wave=4
	var cash: int=g.progress.coins
	var drop := _rune_fixture(g,Vector2(3.2,-4.7),"runner")
	raid._damage(drop,999,Vector2.ZERO)
	if g.progress.coins!=cash or g.progress.piles.is_empty(): errors.append(g.map_id+": late kill bypassed physical coin")
	g.position_xz=Vector2(3.25,-4.71)
	for i in 25: g.tick(.02,Vector2.ZERO)
	if g.progress.coins!=cash+1 or not g.progress.piles.is_empty():
		errors.append(g.map_id+": pickup was lost or double-counted")

func verify_storeys() -> void:
	var golden: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/web-v430.json"))
	var failures: Array=[]
	for example in golden.cases:
		var id := String(example.map).to_lower()
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var v: Node3D=b.storeys
		var c: Dictionary=example.collapse
		var first: Dictionary=c.placements[0].input
		var origin := Vector2(first.x,first.z)
		g.position_xz=origin+Vector2(-3,0)
		var initial: Dictionary=g.stock.duplicate()
		if b.place("frame",origin,0)!="" or g.stock!=initial:
			failures.append(id+": placed at locked camp or spent")
		g.progress.camp_level=3 # jump to the isolated late-game golden fixture
		g.stock.merge({"wood":80,"stone":80},true)
		# Match the test site's cleared footing, leaving the rest of the map live.
		for resource in g.resources.values():
			if Vector2(resource.x,resource.z).distance_to(origin+Vector2(0,4))<1.83: resource.hp=0
		v.story=2
		if b.place("frame",origin,0)!="" or g.stock.wood!=80:
			failures.append(id+": floated an unsupported upper frame")
		var matched := {}
		for row in c.placements:
			var claim: Dictionary=row.input
			var kind := "edge_wall" if claim.kind=="wall" else str(claim.kind)
			v.story=int(claim.story)
			_live_key(g,int({"frame":KEY_6,"edge_wall":KEY_7,"deck":KEY_8,"stairs":KEY_9}[kind]))
			if b.selected!=kind: failures.append(id+": binding "+kind)
			var place_id: String=b.place(kind,Vector2(claim.x,claim.z),int(claim.turn))
			if place_id=="":
				failures.append(id+": cannot place "+str(row.id)+" "+str(claim)+" "+g.message)
			matched[row.id]=place_id
		if matched.values().has(""): continue
		# Approach the lower deck from ground without test repositioning the foot.
		var lower_xz := origin+Vector2(0,4)
		var lower_stair_at := lower_xz+Vector2(0,2)
		for resource in g.resources.values():
			if Vector2(resource.x,resource.z).distance_to(lower_stair_at)<1.9: resource.hp=0
		v.story=1
		var ground_stair: String=b.place("stairs",lower_stair_at,0)
		if ground_stair=="": failures.append(id+": first floor stair "+g.message)
		var ground_price: Dictionary=g.stock.duplicate()
		if ground_price.wood!=62 or ground_price.stone!=70: failures.append(id+": first stair price")
		var base: Dictionary=b.records[matched[c.placements[1].id]]
		var high: Dictionary=b.records[matched[c.placements[3].id]]
		var lower: Dictionary=b.records[matched[c.placements[5].id]]
		var stair: Dictionary=b.records[matched[c.placements[6].id]]
		var row1: Dictionary=b.records[matched[c.placements[0].id]]
		var edge: Dictionary=b.records[matched[c.placements[7].id]]
		if not is_equal_approx(row1.top,edge.top) or not is_equal_approx(float(high.top)-float(base.top),1.89):
			failures.append(id+": storey and wall heights diverged")
		var paid: Dictionary=g.stock.duplicate()
		v.story=1
		if b.place("deck",origin,0)!="" or g.stock!=paid: failures.append(id+": occupied deck charged twice")
		if g.stock.wood!=62 or g.stock.stone!=70: failures.append(id+": exact materials "+str(g.stock))
		g.position_xz=origin
		g.air=0.0
		g.pace=Vector2.ZERO
		g.tick(.18,Vector2.ZERO)
		if g.floor_id!="" or absf(g.air)>.001: failures.append(id+": climbed through slab from ground")
		g.jump()
		for i in 35: g.tick(.025,Vector2.ZERO)
		if g.floor_id!="" or absf(g.air)>.001: failures.append(id+": jump crossed ceiling")
		g.position_xz=lower_stair_at+Vector2(0,1.35)
		g.pace=Vector2.ZERO
		for i in 26: g.tick(.025,Vector2.UP)
		if g.floor_id!=lower.id: failures.append(id+": failed ground to floor I "+str(g.position_xz)+" floor "+g.floor_id)
		# Stop at the accessible lower landing before the next march.
		g.position_xz=Vector2(lower.x,lower.z)
		g.air=float(lower.top)-g.ground(g.position_xz)
		g.floor_id=lower.id
		g.pace=Vector2.ZERO
		var walked_stair := false
		for i in 31:
			g.tick(.025,Vector2.UP)
			walked_stair=walked_stair or g.floor_id==stair.id
		if not walked_stair or g.floor_id!=high.id:
			failures.append(id+": failed to walk up stairs into deck; "+str(g.position_xz)+" floor "+g.floor_id)
		g.pace=Vector2.ZERO
		row1.hp=1
		g.siege._structure_hit(row1,{"id":"hammer-orc","stats":{"damage":22}})
		var broken: Array=[]
		for row in c.placements:
			if b.records[matched[row.id]].hp==0: broken.append(str(row.id))
		if broken!=c.broken: failures.append(id+": incorrect collapse "+str(broken))
		for i in 35: g.tick(.025,Vector2.ZERO)
		if g.floor_id!=matched[c.landingFloor]:
			failures.append(id+": fell through surviving floor, ended "+g.floor_id)
		print("STOREYS ",id," broken ",broken," landing ",g.floor_id," cost ",paid.wood,"/",paid.stone)
	for err in failures: print("FAIL ",err)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_mounts() -> void:
	var failures: Array=[]
	var golden: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://tests/parity/web-v430.json"))
	for example in golden.cases:
		var id := String(example.map).to_lower()
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var v: Node3D=b.storeys
		var s: Node3D=g.siege
		var h: Node3D=s.heavy
		var fixture: Dictionary=example.collapse
		var claim: Dictionary=fixture.mounted.input
		var origin := Vector2(claim.x,claim.z)
		g.progress.camp_level=3
		g.stock.merge({"wood":90,"stone":90},true)
		g.position_xz=origin+Vector2(-3,0)
		for resource in g.resources.values():
			if Vector2(resource.x,resource.z).distance_to(origin+Vector2(0,4))<1.83: resource.hp=0
		var matched := {}
		for row in fixture.placements:
			var p: Dictionary=row.input
			v.story=int(p.story)
			var key := "edge_wall" if p.kind=="wall" else str(p.kind)
			matched[row.id]=b.place(key,Vector2(p.x,p.z),int(p.turn))
		if matched.values().has(""):
			failures.append(id+": mount fixture build "+g.message)
			continue
		var deck: Dictionary=b.records[matched[claim.mountId]]
		var info: Dictionary=g.data.meta.workbench
		g.position_xz=Vector2(info.x,info.z)
		# This fixture tests the legacy kit path. F now funds nearby
		# blueprints, covered separately by verify_forge_mounts.gd.
		_live_key(g,KEY_F7)
		if b.selected!="cannon" or not b.craft(b.selected): failures.append(id+": craft cannon")
		_live_key(g,KEY_F6)
		if b.selected!="catapult" or not b.craft(b.selected): failures.append(id+": craft catapult")
		_live_key(g,KEY_F7)
		_live_key(g,KEY_M)
		v.story=1
		g.position_xz=origin+Vector2(-3,0)
		if b.selected!="cannon" or not b.mounts.enabled or b.items.cannon!=1 or b.items.catapult!=1:
			failures.append(id+": mount keys or kit crafting")
		var cannon_id: String=b.place("cannon",origin,0)
		if cannon_id=="":
			failures.append(id+": cannon did not mount "+g.message)
			continue
		var cannon: Dictionary=b.records[cannon_id]
		if cannon.mount!=deck.id or absf(float(cannon.mount_y)-g.ground(origin)-float(claim.mountLift))>.02 or cannon.ammo!=4:
			failures.append(id+": wrong original cannon mount elevation or ammo")
		var old_stock: Dictionary=g.stock.duplicate()
		var stay: int=b.items.catapult
		if b.place("catapult",origin,0)!="" or b.place("catapult",origin+Vector2(0,4),0)!="" or b.items.catapult!=stay or g.stock!=old_stock:
			failures.append(id+": spent kit on occupied socket or blocked landing")
		if b.place("catapult",origin+Vector2.RIGHT*4,0)!="":
			failures.append(id+": mounted on thin air")
		var former: Dictionary=b.records[matched[fixture.placements[0].id]]
		s._structure_hit(former,{"id":"testOrc","stats":{"damage":400}})
		if cannon.hp<=0 or deck.hp<=0:
			failures.append(id+": rig fell even though alternate walls held its deck")
		# Use two authoritative native actor records. Freeze ordinary movement
		# during artillery timing checks so target positions are reproducible.
		s.phase="wave"
		s._spawn(s.opening.queue[0])
		s.spawn_index+=1
		s._spawn(s.opening.queue[1])
		var first: Dictionary=s.enemies[0]
		var second: Dictionary=s.enemies[1]
		var aiming: Vector2=origin+Vector2(0,-5)
		first.at=aiming
		second.at=aiming+Vector2(.6,0)
		first.hp=100
		second.hp=100
		h.tick(.025)
		if not is_instance_valid(cannon.get("head")) or not is_zero_approx(cannon.node.rotation.y):
			failures.append(id+": tracking swivel missing or base turned")
		if h.in_flight.size()!=1 or cannon.ammo!=3 or first.hp!=100 or second.hp!=100:
			failures.append(id+": cannon launch should spend one shell before applying damage")
		else:
			var shot: Dictionary=h.in_flight[0]
			if absf(float(shot.src.y)-float(deck.top)-1.26)>.003: failures.append(id+": shell not born in elevated muzzle")
			s.elapsed=float(shot.duration)+.01
			h.tick(.025)
			if first.hp!=53 or second.hp!=53 or first.push.length()<4.5:
				failures.append(id+": splash knockback/damage did not resolve on arrival (%d, %d)"%[first.hp,second.hp])
		var rotate_from: float=cannon.node.rotation.y
		var pivot: Node3D=cannon.get("head")
		if is_instance_valid(pivot):
			var old_yaw:=pivot.rotation.y
			cannon.aim_to=old_yaw+rotate_from+PI
			for i in 12: h._pose(cannon,.025)
			if absf(wrapf(pivot.rotation.y-old_yaw,-PI,PI))<2.8 or not is_equal_approx(cannon.node.rotation.y,rotate_from):
				failures.append(id+": 360 degree swivel did not keep foundation still")
		s._structure_hit(deck,{"id":"testOrc","stats":{"damage":400}})
		if cannon.hp>0 or not g.events.any(func(e): return e.kind=="mountCollapse" and e.target==cannon.id):
			failures.append(id+": gun survived the actual loss of its deck")
		var pose := {"x":origin.x,"z":origin.y,"type":"catapult","id":"trial-catapult","hp":146,"ammo":3}
		first.hp=100
		second.hp=0
		if not h.closest_target(pose).is_empty(): failures.append(id+": catapult wastes stones on a solo foe")
		second.hp=100
		var plan: Dictionary=h.closest_target(pose)
		if plan.is_empty() or absf(float(plan.duration)-.72)>.001: failures.append(id+": no lofted cluster shot")
		print("MOUNTS ",id," original_deck ",claim.mountId," cannon_dropped ",cannon.hp==0," stone_path ",not plan.is_empty())
	for fail in failures: print("FAIL ",fail)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_upgrades() -> void:
	var failures: Array=[]
	for id in ["compact","frontier"]:
		var costs := {"turret":[3,4,3],"catapult":[2,3,4],"cannon":[2,3,5]}
		for kind in ["turret","catapult","cannon"]:
			for path in ["power","control"]:
				_open_live(id)
				var g: Node3D=session
				g.updating=false
				g.progress.camp_level=3
				g.progress.coins=20
				g.siege.wave=4
				g.stock.merge({"wood":80,"stone":80,"shard":8},true)
				var b: Node3D=g.build
				var work: Dictionary=g.data.meta.workbench
				g.position_xz=Vector2(work.x,work.z)
				if not b.craft(kind):
					failures.append(id+": could not prepare kit "+kind)
					continue
				var built := _test_put_rig(g,kind)
				if built=="":
					failures.append(id+": could not place "+kind)
					continue
				var row: Dictionary=b.records[built]
				var power: Node3D=row.node.find_child("Upgrade_power*",true,false)
				var control: Node3D=row.node.find_child("Upgrade_control*",true,false)
				if not is_instance_valid(power) or not is_instance_valid(control):
					failures.append(id+": missing model branch "+kind)
					continue
				if power.visible or control.visible: failures.append(id+": reveals unfitted branch")
				g.position_xz=Vector2(-19,-18)
				_live_key(g,KEY_Z if path=="power" else KEY_X)
				if row.has("branch"): failures.append(id+": remote upgrade")
				g.position_xz=Vector2(row.x,row.z)+Vector2(.6,0)
				var stock_before: Dictionary=g.stock.duplicate()
				var coins_before: int=g.progress.coins
				g.siege.phase="wave"
				_live_key(g,KEY_Z if path=="power" else KEY_X)
				if row.has("branch") or g.stock!=stock_before or g.progress.coins!=coins_before: failures.append(id+": changed in combat")
				g.siege.phase="prep"
				g.progress.coins=0
				_live_key(g,KEY_Z if path=="power" else KEY_X)
				if row.has("branch") or g.stock!=stock_before: failures.append(id+": free unpaid refit")
				g.progress.coins=coins_before
				g._update_hud()
				if not g.prompt.text.contains("Z ") or not g.prompt.text.contains("X "):
					# Input failure hint is short-lived; check the same live readout after it fades.
					g.message_until=0
					g._update_hud()
					if not g.prompt.text.contains("Z ") or not g.prompt.text.contains("X "):
						failures.append(id+": branch choices absent from HUD")
				_live_key(g,KEY_Z if path=="power" else KEY_X)
				if row.get("branch","")!=path or power.visible!=(path=="power") or control.visible!=(path=="control"):
					failures.append(id+": branch didn't install or illuminate "+kind+" "+path)
				if g.stock.wood!=stock_before.wood-costs[kind][0 if path=="power" else 1] or g.stock.shard!=stock_before.shard-1 or g.progress.coins!=coins_before-costs[kind][2]:
					failures.append(id+": price mismatch "+kind+" "+path)
				var remain: Dictionary=g.stock.duplicate()
				var purse: int=g.progress.coins
				_live_key(g,KEY_X if path=="power" else KEY_Z)
				if row.get("branch","")!=path or g.stock!=remain or g.progress.coins!=purse: failures.append(id+": could replace installed branch")
				_verify_branch_combat(g,row,path,failures)
				print("UPGRADES ",id," ",kind," ",path," points ",g.progress.coins)
	for fail in failures: print("FAIL ",fail)
	get_tree().quit(0 if failures.is_empty() else 1)

func _test_put_rig(g: Node3D,kind: String) -> String:
	for x in [-8,8,6,-6,10,-10]:
		for z in [-6,-8,6,8,4,-4,-10,10]:
			var p := Vector2(x,z)
			g.position_xz=p+Vector2.DOWN*2.7
			if g.build._placement(g.build.snap(kind,p,0))=="": return g.build.place(kind,p,0)
	return ""

func _verify_branch_combat(g: Node3D,row: Dictionary,path: String,failures: Array) -> void:
	var s: Node3D=g.siege
	var at := Vector2(row.x,row.z)
	s.phase="wave"
	s._spawn(s.opening.queue[0])
	var foe: Dictionary=s.enemies[0]
	foe.hp=100
	foe.at=at+Vector2(0,-5)
	if row.type=="turret":
		s._shot(row,foe,false)
		if foe.hp!=(40 if path=="power" else 59): failures.append("ballista damage "+path)
		var heading: Vector2
		for heading_trial in [Vector2.UP,Vector2.DOWN,Vector2.RIGHT,Vector2.LEFT]:
			foe.at=at+heading_trial*3.1
			if s.projectile_clear(s._muzzle(row,1.49),s._world(foe.at,3.10),row.id):
				heading=heading_trial
				break
		foe.at=at+heading*3.1
		foe.family="flyer"
		foe.lift=2.25
		if heading.is_zero_approx() or s._target(row).is_empty()!=(path=="power"):
			failures.append("ballista airborne selection "+path)
	else:
		var plan: Dictionary=s.heavy.plan(row,foe.at)
		s.heavy.impact(plan,plan.dst,false)
		if row.type=="catapult":
			if foe.hp!=(43 if path=="power" else 74): failures.append("catapult damage "+path+" "+str(foe.hp))
			if float(foe.get("slow_until",0))!=(3.45 if path=="control" else 0.0): failures.append("catapult slow duration")
		else:
			if foe.hp!=(38 if path=="power" else 67): failures.append("cannon damage "+path)
			if path=="control" and (foe.stun<.72 or foe.next<.72): failures.append("cannon shock did not interrupt")

func verify_traps() -> void:
	var bad: Array=[]
	for id in ["compact","frontier"]:
		for kind in ["spikes","gustplate"]:
			_open_live(id)
			var g: Node3D=session
			g.updating=false
			var b: Node3D=g.build
			var s: Node3D=g.siege
			g.stock.merge({"wood":80,"stone":80,"shard":8},true)
			var work: Dictionary=g.data.meta.workbench
			g.position_xz=Vector2(work.x,work.z)
			var previous: Dictionary=g.stock.duplicate()
			_live_key(g,KEY_F8 if kind=="spikes" else KEY_F9)
			_live_key(g,KEY_F)
			if b.selected!=kind or g.stock!=previous or b.items[kind]!=0:
				bad.append(id+": trap selection or camp gate "+kind)
			g.progress.camp_level=2
			_live_key(g,KEY_F)
			if g.stock.wood!=previous.wood-1 or g.stock.stone!=previous.stone-2 or g.stock.shard!=previous.shard-int(kind=="gustplate"):
				bad.append(id+": trap kit cost parity "+kind)
			var placed:=_test_put_rig(g,kind)
			if placed=="":
				bad.append(id+": cannot place "+kind)
				continue
			var row: Dictionary=b.records[placed]
			var at:=Vector2(row.x,row.z)
			if b.blocking(at-Vector2(.94,0),at,.0,.22,false): bad.append(id+": trap blocks movement "+kind)
			g.position_xz=at+Vector2(0,2.7)
			_live_key(g,KEY_ENTER)
			# Put three real, grounded raiders on the plate and one bat directly overhead.
			for i in range(4):
				s.spawn_index=i
				s._spawn({"portal":0,"type":"flyer" if i==3 else "runner"})
				var foe: Dictionary=s.enemies.back()
				foe.at=at+Vector2((i-1)*.25,.25)
				foe.hp=90
				foe.stun=8.0
				foe.push=Vector2.ZERO
			s.spawn_index=s.opening.queue.size()
			s.tick(.04)
			if not row.has("cycle") or row.cycle.hit>=0 or s.enemies[0].hp!=90:
				bad.append(id+": missing early warning "+kind)
				continue
			var warning_part: Node3D=s.traps._model(row,"Rails" if kind=="spikes" else "Halo")
			if not is_instance_valid(warning_part) or not warning_part.visible: bad.append(id+": missing warning model "+kind)
			var look: float=.25 if kind=="spikes" else .34
			for i in ceili(look/.02): s.tick(.02)
			if row.cycle.count!=3 or s.enemies[3].hp!=90 or s.enemies[3].has("gust"):
				bad.append(id+": trap did not distinguish ground from flyers "+kind)
			for i in range(7): s.tick(.02)
			if kind=="spikes":
				var teeth: Node3D=s.traps._model(row,"Teeth")
				if s.enemies[0].hp!=67 or not is_instance_valid(teeth) or not teeth.visible:
					bad.append(id+": spike pulse or damage failed")
				for i in range(65): s.tick(.02)
				if s.enemies[0].hp!=67 or teeth.visible: bad.append(id+": repeat hit or stuck teeth")
				for i in range(101): s.tick(.02)
				if s.enemies[0].hp!=44: bad.append(id+": spikes did not rearm")
			else:
				var fx: Node3D=s.traps._model(row,"Funnel")
				if not is_instance_valid(fx) or not fx.visible or s.enemies[0].lift<.35:
					bad.append(id+": missing tornado or lift")
				for i in range(60): s.tick(.02)
				var e: Dictionary=s.enemies[0]
				if e.has("gust") or e.lift!=0.0 or e.hp!=90 or e.next<=float(e.gust_recover):
					bad.append(id+": rider failed to land and recover")
				if fx.visible or s.traps._candidates(row,2.27,true).size()>0:
					bad.append(id+": funnel linger or repeat toss")
			# Insert a solid adjacent to the plate: neither a trigger ray nor the
			# sampled route of an airborne raider may travel through it.
			var wall_at:=at+Vector2(1.0,0.0)
			b.records["cover"]={"id":"cover","type":"wall","x":wall_at.x,"z":wall_at.y,"yaw":PI/2,"hp":220}
			if s.traps._clear(at,at+Vector2(1.9,0),.04): bad.append(id+": trap passes through wall")
			b.records.erase("cover")
			print("TRAPS ",id," ",kind," first cadence verified")
	for failure in bad: print("FAIL ",failure)
	get_tree().quit(0 if bad.is_empty() else 1)

func _live_with_ctrl(g: Node3D, code: int) -> void:
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	key.ctrl_pressed=true
	g.updating=true
	g._unhandled_input(key)
	g.updating=false

func verify_creator() -> void:
	var bad: Array=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("creator_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var s: Node3D=g.siege
		var c: Node=g.creator
		if not c or s.opening.queue.size()!=15 or g.progress.camp_level!=3: bad.append(id+": Creator menu or default queue")
		g.stock={"wood":0,"stone":0,"shard":0}
		for row in g.resources.values():
			if Vector2(row.x,row.z).length()<=18 and row.hp>0: bad.append(id+": uncleared yard")
		var before: Dictionary=c.snapshot()
		var rig_id:=_test_put_rig(g,"cannon")
		if rig_id=="" or b.items.cannon!=0:
			bad.append(id+": free build without kits")
			continue
		c.record(before)
		_live_with_ctrl(g,KEY_Z)
		if b.records.has(rig_id): bad.append(id+": undo failed")
		_live_with_ctrl(g,KEY_Y)
		if not b.records.has(rig_id): bad.append(id+": redo failed")
		var row: Dictionary=b.records[rig_id]
		g.position_xz=Vector2(row.x,row.z)+Vector2(0,1.3)
		_live_key(g,KEY_X)
		if row.get("branch","")!="control" or g.stock!=before.get("stock",{"wood":0,"stone":0,"shard":0}): bad.append(id+": Creator branch changed economy")
		var ammo: int=row.ammo
		_live_key(g,KEY_TAB)
		if s.opening.queue.size()!=16 or s.opening.routes.size()!=2: bad.append(id+": split trial queue")
		_live_key(g,KEY_ENTER)
		if s.phase!="wave" or row.ammo!=10: bad.append(id+": live trial did not equip branch")
		for i in range(63): s.tick(.02)
		if s.enemies.size()!=1 or s.spawn_index!=1: bad.append(id+": not using native timed spawn")
		var sample_prop := ""
		for prop in g.resources.values():
			if prop.hp>0 and (g.meshes.has(prop.id) or g.data.slots.has(prop.id)):
				sample_prop=prop.id
				prop.hp=0
				g._fell(prop)
				break
		s._structure_hit(row,s.enemies[0],1000)
		if row.hp!=0: bad.append(id+": visible fort cannot be destroyed in test")
		_live_key(g,KEY_BACKSPACE)
		if s.phase!="prep" or c.report.result!="stopped" or c.report.lost!=1 or not s.enemies.is_empty(): bad.append(id+": could not stop and recap")
		if sample_prop=="" or g.resources[sample_prop].hp<=0:
			bad.append(id+": resources not restored")
		elif g.meshes.has(sample_prop) and not g.meshes[sample_prop].visible:
			bad.append(id+": restored resource mesh still hidden")
		var returned: Dictionary=b.records[rig_id]
		if returned.hp!=returned.max_hp or returned.ammo!=ammo or returned.get("branch","")!="control" or not returned.node.visible:
			bad.append(id+": stop didn't restore fort snapshot")
		var decoration: Node3D=returned.node.find_child("Upgrade_control*",true,false)
		if not decoration.visible: bad.append(id+": didn't restore branch art")
		_live_key(g,KEY_TAB)
		if s.opening.queue.size()!=13 or s.opening.queue.back().type!="champion" or s.opening.queue.back().startAt<14.0:
			bad.append(id+": breaker profile")
		_live_key(g,KEY_ENTER)
		s.fire=0
		s.tick(.02)
		if s.phase!="prep" or c.report.result!="defeat" or s.fire!=s.campaign.maxFire: bad.append(id+": did not reset after defeat")
		_live_key(g,KEY_ENTER)
		s.spawn_index=s.opening.queue.size()
		s.tick(.02)
		if s.phase!="prep" or c.report.result!="cleared" or not c.report.has("delta"): bad.append(id+": missing repeat-trial comparison")
		_leave_live()
		_open_live(id)
		if session.creator or session.progress.camp_level!=1 or session.siege.opening.queue.size()!=400:
			bad.append(id+": Creator leaked into Normal")
		print("CREATOR ",id," repeatable live 15/16/13 + workshop restore")
	for item in bad: print("FAIL ",item)
	get_tree().quit(0 if bad.is_empty() else 1)

func verify_fort_test() -> void:
	var bad: Array=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("fort_test_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var s: Node3D=g.siege
		var f: Node=g.fort_test
		if not f or b.records.size()!=82 or s.phase!="prep" or s.opening.queue.size()!=96 or s.wave!=6:
			bad.append(id+": menu, fort or roster invalid · "+str(b.records.size()))
			continue
		if g.stock!=f.scenario.stock or g.progress.coins!=4 or not g.rune_hammer.rune or g.rune_hammer.charge!=int(g.rune_hammer.cfg.thunder.max):
			bad.append(id+": starting supply and hammer")
		var rigs:=0
		var mounted:=0
		var spans:=0
		for row in b.records.values():
			if row.type=="stairs":
				if not b.records.has(row.landing) or (row.story==2 and not b.records.has(row.lower)): bad.append(id+": upper stair lacks landing")
				spans+=1
			if b.mounts.RIGS.has(row.type):
				rigs+=1
				if row.branch=="" or row.ammo<=0: bad.append(id+": missing branch or ammo")
				if row.has("mount"):
					mounted+=1
					if not is_equal_approx(row.mount_y,b.storeys.datum+3.78): bad.append(id+": wrong gun story")
		if rigs!=6 or mounted!=2 or spans!=4: bad.append(id+": preset module totals")
		# Exact broad-phase coverage at positive/negative cell edges.
		# Missing candidates can otherwise quietly let an actor or shot clip.
		var samples:=0
		for x in range(-16,17):
			for z in [-10.01,-10.0,-9.99,-5.01,-5.0,-4.99,-.01,0.0,.01,4.99,5.0,5.01,9.99,10.0,10.01]:
				var probe:=Vector2(x*.71,z)
				var local: Array=b.nearby(probe)
				var expected: Array=[]
				for row in b.records.values():
					if probe.distance_squared_to(Vector2(row.x,row.z))<=9.0: expected.append(row.id)
				var actual: Array=[]
				for row in local:
					if probe.distance_squared_to(Vector2(row.x,row.z))<=9.0: actual.append(row.id)
				if expected!=actual: bad.append(id+": missing or reordered collider at "+str(probe))
				samples+=1
		print("BROAD PHASE ",id," cell-edge samples=",samples)
		var gate: Dictionary=f.gates[0]
		var at:=Vector2(gate.x,gate.z)
		var side:=Vector2.from_angle(float(gate.yaw)).orthogonal()
		var entering:=at+side*.65
		g.position_xz=at+side*1.25
		if not b.blocking(entering,at,0.0,.22,false): bad.append(id+": gate didn't initially block")
		_live_key(g,KEY_O)
		if not gate.open or b.blocking(entering,at,0.0,.22,false): bad.append(id+": gate doesn't clear passage")
		_live_key(g,KEY_O)
		if gate.open: bad.append(id+": gate doesn't close")
		# No Enter: wait for the real menu-entry callback. The simulated world
		# remains frozen until the fixture explicitly steps the .35s clock.
		await get_tree().process_frame
		if s.phase!="wave" or s.spawn_index!=0 or not is_zero_approx(float(s.elapsed)):
			bad.append(id+": live test didn't auto-start on menu entry")
			continue
		var openings: Array=g.events.filter(func(e):return e.kind=="waveOpen")
		_live_key(g,KEY_ENTER)
		if openings.size()!=1 or g.events.filter(func(e):return e.kind=="waveOpen").size()!=1 or s.opening.queue.size()!=96:
			bad.append(id+": duplicate start or altered opening")
		_live_key(g,KEY_H)
		if not g.rune_hammer.empowered(): bad.append(id+": staged God Mode doesn't activate")
		for i in range(34): s.tick(.01)
		if s.spawn_index!=0: bad.append(id+": wave starts too early")
		s.tick(.01)
		if s.spawn_index!=1 or s.enemies.size()!=1: bad.append(id+": wave not live at source opening")
		# Let unmodified AI, spells, and projectiles run. To finish the
		# verification of the full queue, retire foes only near exhaustion.
		var sampled := {}
		var peak := 0
		for i in range(1200):
			s.tick(.05)
			peak=maxi(peak,s.enemies.size())
			for foe in s.enemies: sampled[foe.family]=true
			if i>494 and s.spawn_index<96 and s.enemies.size()>=49:
				for j in range(10): s._damage(s.enemies[j],9999,Vector2.ZERO,false)
			if i>610 and s.spawn_index>=96 and s.phase=="wave":
				for foe in s.enemies: s._damage(foe,9999,Vector2.ZERO,false)
			if s.phase=="done": break
		if s.spawn_index!=96 or f.status!="victory": bad.append(id+": live 96 queue did not resolve: "+str(s.spawn_index)+" "+f.status)
		var shots := 0
		var portals := {}
		for e in g.events:
			if e.kind in ["shoot","artilleryImpact"]: shots+=1
			if e.kind=="spawn": portals[e.portal]=true
		if shots<2 or portals.size()<3 or not sampled.has("mage") or not sampled.has("flyer"):
			bad.append(id+": siege lacked real shots, spellcasters, flyers or fronts")
		print("FORT TEST ",id," enemies=",s.spawn_index," peak=",peak," shots=",shots," portals=",portals.keys())
		# Confirm restart through the emitted signal's connected scope.
		_live_key(g,KEY_BACKSPACE)
		await get_tree().process_frame
		if session==g or not session.fort_test or session.siege.phase!="wave" or session.build.records.size()!=82 or not session.rune_hammer.rune:
			bad.append(id+": retry did not reset and auto-start the scenario")
		var retry: Node3D=session
		retry.updating=false
		var staged_event:=InputEventKey.new()
		staged_event.physical_keycode=KEY_BACKSPACE
		staged_event.pressed=true
		staged_event.ctrl_pressed=true
		retry.updating=true
		retry._unhandled_input(staged_event)
		retry.updating=false
		await get_tree().process_frame
		if session==retry or not session.fort_test or not session.fort_test.staged or session.siege.phase!="prep":
			bad.append(id+": Ctrl+Backspace did not preserve prep on retry")
		_live_key(session,KEY_ENTER)
		if session.siege.phase!="wave" or session.siege.opening.queue.size()!=96:
			bad.append(id+": manual launch from prep")
		# Esc after immediately re-opening must prevent a stale start.
		button.pressed.emit()
		_leave_live()
		await get_tree().process_frame
		if session!=null or not menu.visible: bad.append(id+": deferred launch reopened a closed test")
		_open_live(id)
		session.updating=false
		await get_tree().process_frame
		if session.siege.phase!="prep": bad.append(id+": Normal must wait for Enter")
		_open_live(id,"creator")
		session.updating=false
		await get_tree().process_frame
		if session.siege.phase!="prep": bad.append(id+": Creator must wait for Enter")
	for failure in bad: print("FAIL ",failure)
	get_tree().quit(0 if bad.is_empty() else 1)

func verify_boulder() -> void:
	var bad:Array=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var s: Node3D=g.siege
		g.position_xz=Vector2(g.data.meta.workbench.x,g.data.meta.workbench.z)
		g.stock={"wood":50,"stone":50,"shard":3}
		_live_key(g,KEY_F10)
		_live_key(g,KEY_F)
		if b.selected!="rollstone" or b.items.rollstone!=0 or int(g.stock.stone)!=50: bad.append(id+": camp gate")
		g.progress.camp_level=3
		_live_key(g,KEY_F)
		if b.items.rollstone!=1 or int(g.stock.stone)!=46 or int(g.stock.wood)!=49: bad.append(id+": original recipe")
		var slot: Dictionary={}
		var dir:=Vector2.ZERO
		for x in range(-16,17,2):
			for z in range(-16,17,2):
				for turn in range(4):
					var row: Dictionary=b.snap("rollstone",Vector2(x,z),turn)
					if b._placement(row)!="": continue
					var p:=Vector2(row.x,row.z)
					var v:=Vector2.UP.rotated(float(row.yaw))
					var user:=p-v*1.65
					if g._blocked(user,user,0.0,.32,"",false): continue
					var clear:=true
					for j in range(1,21):
						var at:=p+v*.21*j
						if s.roller.obstruction(at,at,.77)!="": clear=false; break
					if not clear: continue
					slot=row
					dir=v
					break
				if not slot.is_empty(): break
			if not slot.is_empty(): break
		if slot.is_empty(): bad.append(id+": no fixture lane"); continue
		var origin:=Vector2(slot.x,slot.z)
		var rig_id: String=b.place("rollstone",origin,int(roundf(slot.yaw/(PI*.5))))
		if rig_id=="": bad.append(id+": placement"); continue
		var rig: Dictionary=b.records[rig_id]
		g.position_xz=origin-dir*1.65
		_live_key(g,KEY_L)
		if not s.roller.shots.is_empty(): bad.append(id+": cannot pull in prep")
		_live_key(g,KEY_ENTER)
		_live_key(g,KEY_L)
		_live_key(g,KEY_L)
		if s.roller.shots.size()!=1 or int(rig.get("rolled_wave",-1))!=1: bad.append(id+": one service per wave"); continue
		var wall:=origin+dir*4.85
		var cover: Dictionary={"id":"boulder-cover","x":wall.x,"z":wall.y,"type":"wall","yaw":dir.angle()+PI*.5,"hp":220}
		b.records[cover.id]=cover
		for entry in [[2.3,"runner"],[3.0,"flyer"],[5.9,"runner"]]:
			var p:=origin+dir*float(entry[0])
			s._spawn({"portal":0,"type":entry[1],"hp":100,"x":p.x,"z":p.y})
			s.spawn_index+=1
		var first:Dictionary=s.enemies[0]
		var flyer:Dictionary=s.enemies[1]
		var covered:Dictionary=s.enemies[2]
		s.elapsed=.269
		s.roller.tick()
		if s.roller.shots[0].launched: bad.append(id+": started before lever release")
		s.elapsed=.271
		s.roller.tick()
		if not s.roller.shots[0].launched: bad.append(id+": no release at .27s")
		s.elapsed=.99
		s.roller.tick()
		if first.hp!=57 or float(first.stun)<=0 or (first.push as Vector2).dot(dir)<=3.0: bad.append(id+": single hit and shove")
		if flyer.hp!=100 or covered.hp!=100: bad.append(id+": leaked through cover or hit flying enemy")
		var contacts:=0
		var blocked:=false
		for e in g.events:
			if e.kind=="rollingContact": contacts+=1
			if e.kind=="rollingStop": blocked=bool(e.blocked) and e.why=="cover"
		if contacts!=1 or not blocked or not s.roller.shots.is_empty(): bad.append(id+": repeated hits or cover did not stop roll")
		b.records.erase(cover.id)
		s._cleared()
		if not s.roller._loaded(rig).visible: bad.append(id+": did not reload")
		_live_key(g,KEY_ENTER)
		_live_key(g,KEY_L)
		if s.roller.shots.size()!=1 or int(rig.rolled_wave)!=2: bad.append(id+": cannot pull new wave")
		print("BOULDER ",id," damage=",100-first.hp," flyer=",flyer.hp," protected=",covered.hp," rearmed=",rig.rolled_wave)
		s.phase="prep"
		s.wave=4
		g.position_xz=Vector2(g.data.meta.workbench.x,g.data.meta.workbench.z)
		var materials: Dictionary=g.stock.duplicate()
		g.progress.coins=1
		_live_key(g,KEY_F)
		if b.items.rollstone!=0 or g.progress.coins!=1 or g.stock!=materials: bad.append(id+": late kit failed to atomically deny")
		g.progress.coins=2
		_live_key(g,KEY_F)
		if b.items.rollstone!=1 or g.progress.coins!=0 or g.stock.stone!=materials.stone-4 or g.stock.wood!=materials.wood-1: bad.append(id+": late kit price")

		var btn:Button=menu.find_child("fort_test_"+id,true,false)
		btn.pressed.emit()
		g=session
		s=g.siege
		var found:=false
		for row in g.build.records.values():
			if row.type=="rollstone":
				found=row.node.find_child("RollLoaded*",true,false)!=null and row.branch=="power" and is_equal_approx(float(s.roller._fitting(row).travel),18.2)
		if not found: bad.append(id+": ready-made power boulder")
	for failure in bad: print("FAIL ",failure)
	get_tree().quit(0 if bad.is_empty() else 1)

func verify_field_stones() -> void:
	var bad:Array=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var m: Node3D=g.field_stones
		var b: Node3D=g.build
		var s: Node3D=g.siege
		var expected:=42 if id=="compact" else 55
		if m.sources.size()!=expected: bad.append(id+": exact source placement totals")
		for i in range(3):
			var source: Dictionary=m.sources[i]
			g.position_xz=Vector2(source.x,source.z)
			_live_key(g,KEY_N)
		if m.carried!=2 or m.sources[0].ready or m.sources[1].ready or not m.sources[2].ready:
			bad.append(id+": pickups and two-stone limit")
		var lane:=Vector2(INF,INF)
		var aim:=Vector2.ZERO
		for x in range(-18,19,2):
			for z in range(-18,19,2):
				var at:=Vector2(x,z)
				var end:=at+Vector2.RIGHT*5.0
				if g._blocked(at,at,0.0,.32,"",false) or g._blocked(end,end,0.0,.65,"",false): continue
				var a:=Vector3(at.x+.67,g.ground(at)+1.74,at.y)
				var t:=Vector3(end.x,g.ground(end)+.28,end.y)
				if not s.projectile_clear(a,t,"","",1.62): continue
				lane=at
				aim=end
				break
			if lane.x!=INF: break
		if lane.x==INF: bad.append(id+": no fixture lane"); continue
		g.position_xz=lane
		g.now=2.0
		if not m.begin(aim): bad.append(id+": throw windup")
		g.now=2.459
		m.tick(.01)
		if m.carried!=2 or not m.projectiles.is_empty(): bad.append(id+": premature debit")
		g.position_xz=lane+Vector2.ONE
		m.tick(.01)
		if m.carried!=2 or not m.windup.is_empty(): bad.append(id+": moving during windup consumes ammo")
		g.position_xz=lane
		_live_key(g,KEY_ENTER)
		if not m.begin(aim): bad.append(id+": combat release")
		for entry in [[Vector2.ZERO,"runner"],[Vector2(0,1.10),"runner"],[Vector2.ZERO,"flyer"]]:
			var at:=aim+(entry[0] as Vector2)
			s._spawn({"portal":0,"type":entry[1],"hp":100,"x":at.x,"z":at.y})
			s.spawn_index+=1
		g.now=3.0
		m.tick(.01)
		if m.carried!=1 or m.projectiles.size()!=1: bad.append(id+": launch must spend exactly one")
		for i in range(40): m.tick(.02)
		if s.enemies[0].hp!=56 or s.enemies[1].hp>=100 or s.enemies[2].hp!=100:
			bad.append(id+": center, splash and flying damage "+str(s.enemies.map(func(f):return f.hp)))
		g.now=4.0
		if not m.begin(aim): bad.append(id+": repeat throw")
		var wall:=aim-Vector2.RIGHT*.48
		var wall_id:="stone-cover"
		b.records[wall_id]={"id":wall_id,"type":"wall","x":wall.x,"z":wall.y,"hp":220,"yaw":PI/2}
		g.now=5.0
		for i in range(40): m.tick(.02)
		var events: Array=g.events.filter(func(e):return e.kind=="crewStoneImpact")
		if events.size()!=2 or not events[1].covered or events[1].count!=0 or s.enemies[0].hp!=56 or m.carried!=0:
			bad.append(id+": cover leaks or repeated spending")
		s._cleared()
		if not m.sources[0].ready or not m.sources[1].ready: bad.append(id+": next-wave renewal")
		print("FIELD NORMAL ",id," sources=",expected," center=44 splash=",100-s.enemies[1].hp)
		var btn:Button=menu.find_child("fort_test_"+id,true,false)
		btn.pressed.emit()
		g=session
		m=g.field_stones
		b=g.build
		var basket:Dictionary={}
		for row in b.records.values():
			if row.type=="stoneBasket": basket=row; break
		if basket.is_empty(): bad.append(id+": missing basket"); continue
		var before:=int(basket.ammo)
		g.position_xz=Vector2(basket.x,basket.z)
		_live_key(g,KEY_N)
		if m.carried!=1 or basket.ammo!=before-1: bad.append(id+": actual basket pickup")
		basket.ammo=0
		b.draw_basket(basket)
		var stock:=int(g.stock.stone)
		_live_key(g,KEY_I)
		if basket.ammo!=2 or int(g.stock.stone)!=stock-1: bad.append(id+": empty basket refill")
		# Normal and Fort Test now construct from a funded blueprint, not legacy F kits.
		_live_key(g,KEY_F11)
		var stock_before: Dictionary=g.stock.duplicate()
		var marker: String=""
		for x in range(-14,15,2):
			for z in range(-14,15,2):
				var at:=Vector2(x,z)
				g.position_xz=at+Vector2.DOWN*2.35
				if b._blueprint_reason(b.snap("stoneBasket",at,0))!="": continue
				marker=b.stake_blueprint(b.selected,at,0)
				if marker!="": break
			if marker!="": break
		if marker=="" or g.stock!=stock_before:
			bad.append(id+": free basket outline")
		else:
			var built_before: int=b.records.size()
			b.contribute_blueprint(marker,g.stock,8)
			if b.blueprints.has(marker) or b.records.size()!=built_before+1 or int(g.stock.stone)!=int(stock_before.stone)-1 or int(g.stock.wood)!=int(stock_before.wood)-3:
				bad.append(id+": basket blueprint recipe")
			elif int(b.records.values()[-1].ammo)!=4: bad.append(id+": new basket starting stock")
		print("FIELD FORT ",id," sources=",m.sources.size()," basket=",before," -> ",basket.ammo)
	for failure in bad: print("FAIL ",failure)
	get_tree().quit(0 if bad.is_empty() else 1)

func verify_throwers() -> void:
	var bad:Array=[]
	for id in ["compact","frontier"]:
		var btn:Button=menu.find_child("fort_test_"+id,true,false)
		btn.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var s: Node3D=g.siege
		var ai: Node3D=s.throwers
		var cast: Array=s.opening.queue.filter(func(e):return e.get("thrower",false))
		if cast.size()!=2: bad.append(id+": source roster"); continue
		_live_key(g,KEY_ENTER)
		for entry in cast:
			s._spawn(entry)
			s.spawn_index+=1
		var first:Dictionary=s.enemies[0]
		var second:Dictionary=s.enemies[1]
		if first.hp!=50 or second.hp!=50 or not first.thrower or not second.thrower: bad.append(id+": source type and HP")
		g.position_xz=Vector2(12,-19)
		var origin:=Vector2(INF,INF)
		for x in range(-19,20):
			for z in range(-19,20):
				var at:=Vector2(x,z)
				if at.length()<8.0 or at.length()>22.0 or g._blocked(at,at,0.0,.38,"",false): continue
				first.at=at
				var choice: Dictionary=ai._target(first)
				if choice.is_empty(): continue
				var point: Vector2=choice.seat
				var a: Vector3=ai._xyz(at+at.direction_to(point)*float(ai.cfg.reach),float(ai.cfg.lift))
				if not s.projectile_clear(a,ai._xyz(point,.83),choice.wall.id,"",float(ai.cfg.apex)): continue
				origin=at
				break
			if origin.x!=INF: break
		if origin.x==INF: bad.append(id+": no fixture lane"); continue
		second.at=origin
		s.elapsed=2.0
		if not ai.update(first): bad.append(id+": first windup"); continue
		var panel: Dictionary=first.throw_order.wall
		var hp:=int(panel.hp)
		var alternate: Dictionary=ai._target(second)
		if not alternate.is_empty() and alternate.wall.id==panel.id: bad.append(id+": same panel reserved twice")
		s._damage(first,1,origin,false)
		if first.has("throw_order") or ai.reservations.has(panel.id) or not ai.shots.is_empty(): bad.append(id+": interrupted cast released or left reservation")
		if ai.update(first): bad.append(id+": interrupted cooldown")
		if not ai.update(second): bad.append(id+": panel not released to other thrower"); continue
		s.elapsed=3.04
		ai.update(second)
		if ai.shots.size()!=1 or int(panel.hp)!=hp: bad.append(id+": damage before flight"); continue
		s._damage(second,1000,origin)
		s.elapsed=3.04+float(ai.cfg.flight)
		ai.tick()
		if int(panel.hp)!=hp-18 or not ai.shots.is_empty() or ai.reservations.has(panel.id):
			bad.append(id+": detached projectile did not hit exactly once: "+str(panel.hp))
		s.elapsed=5.0
		if not ai.update(first): bad.append(id+": interrupted thrower did not recover"); continue
		var order: Dictionary=first.throw_order
		var locked: Dictionary=order.wall
		var hp2:=int(locked.hp)
		var drop: Vector2=order.seat
		s.elapsed=6.04
		ai.update(first)
		var new: Vector2=drop.lerp(origin,.09)
		var yaw: float=(drop-origin).angle()+PI*.5
		b.records["added-cover"]={"id":"added-cover","x":new.x,"z":new.y,"yaw":yaw,"type":"wall","hp":220}
		s.elapsed=6.04+float(ai.cfg.flight)
		ai.tick()
		var hits: Array=g.events.filter(func(e):return e.kind=="orcBoulderImpact")
		if int(locked.hp)!=hp2 or hits.size()!=2 or not hits[1].blocked: bad.append(id+": new cover failed to intercept")
		print("THROWERS ",id," roster=",cast.size()," damage=",hp-int(panel.hp)," shielded=",hp2==int(locked.hp))
	for failure in bad: print("FAIL ",failure)
	get_tree().quit(0 if bad.is_empty() else 1)

func verify_garrison() -> void:
	var bad:Array=[]
	for id in ["compact","frontier"]:
		for mode in ["normal","fort_test"]:
			_open_live(id,mode)
			var g: Node3D=session
			g.updating=false
			var watch: Node3D=g.garrison
			var s: Node3D=g.siege
			var b: Node3D=g.build
			if watch.guards.size()!=3: bad.append(id+": live crew"); continue
			var a: Dictionary=watch.guards[0]
			var names: Array=watch.guards.map(func(e):return e.id)
			if names!=(["harth","bruna","oskar"] if mode=="normal" else ["roald","sigrun","ulf"]):
				bad.append(id+": source roster")
			var starts: Array=watch.guards.map(func(e):return e.at)
			for i in range(60): g.tick(.025,Vector2.ZERO)
			var moved:=0
			for i in range(3):
				var row: Dictionary=watch.guards[i]
				if (row.at as Vector2).distance_to(starts[i])>.35: moved+=1
				if g._blocked(row.at,row.at,0.0,.22,"",false): bad.append(id+": watch clipped a structure")
				if not row.node.visible or not row.parts.has("HandR") or not row.parts.has("FootL"): bad.append(id+": original guard missing procedural pivots")
			if moved<2: bad.append(id+": patrol didn't move")
			var origin:=Vector2(INF,INF)
			var target_at:=Vector2.ZERO
			for x in range(-14,15):
				for z in range(-14,15):
					var p:=Vector2(x,z)
					var q:=p+Vector2.RIGHT*1.41
					if g._blocked(p,p,0.0,.32,"",false) or g._blocked(q,q,0.0,.32,"",false) or not watch._hit_clear(p,q): continue
					origin=p
					target_at=q
					break
				if origin.x!=INF: break
			if origin.x==INF: bad.append(id+": fixture lane"); continue
			a.at=origin
			# Isolate one roster member at a legal fixture post.
			a.post=origin
			watch.guards=[a]
			_live_key(g,KEY_ENTER)
			s._spawn({"portal":0,"type":"runner","mage":true,"hp":8,"x":target_at.x,"z":target_at.y})
			var foe: Dictionary=s.enemies[0]
			foe.hex_end=5.0
			var cover:=origin.lerp(target_at,.5)
			b.records["watch-cover"]={"id":"watch-cover","x":cover.x,"z":cover.y,"yaw":PI/2,"type":"wall","hp":220}
			var row_target:Dictionary=watch._choose(a,{})
			# No attack/contact is allowed through newly placed cover.
			a.target=foe
			a.look=Vector2.RIGHT
			watch._land(a)
			if foe.hp!=8 or foe.hex_end!=5.0 or not row_target.is_empty(): bad.append(id+": through-cover support")
			b.records.erase("watch-cover")
			a.target={}
			a.scan=0.0
			g.now=3.0
			watch.tick(.025)
			if a.swing.is_empty() or foe.hp!=8: bad.append(id+": no telegraph or early damage"); continue
			g.now=3.20
			watch.tick(.025)
			var expected:=2 if mode=="normal" else 1
			if foe.hp!=expected or foe.hex_end>=0: bad.append(id+": original nonlethal guard damage and interrupt "+str(foe.hp))
			g.now=6.0
			a.scan=0.0
			watch.tick(.025)
			g.now=6.20
			watch.tick(.025)
			if foe.hp!=1 or s.kills!=0: bad.append(id+": guard stole final hit")
			print("GARRISON ",id," ",mode," named=",names," moving=",moved," retainedHP=",foe.hp)
		_open_live(id,"creator")
		if not session.garrison.guards.is_empty(): bad.append(id+": creator has unwanted patrols")
	for failure in bad: print("FAIL ",failure)
	get_tree().quit(0 if bad.is_empty() else 1)


func verify_hero_rescue() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		var raid: Node3D=g.siege
		_live_key(g,KEY_ENTER)
		g.updating=false
		# Normal's first forest packet is scheduled later than the former
		# portal pop; wait for its real actor, never substitute a fake enemy.
		for frame in range(120):
			g.tick(.025,Vector2.ZERO)
			if not raid.enemies.is_empty(): break
		if raid.enemies.is_empty():
			failures.append(id+": live entrance did not spawn")
			_leave_live()
			continue
		var foe: Dictionary=raid.enemies[0]
		var test_pos:=Vector2.ZERO
		for candidate in [Vector2(3,3),Vector2(-3,3),Vector2(4,4),Vector2(0,5),Vector2(-5,5)]:
			if not g._blocked(candidate,candidate,.1,.32,"",false) and not g._blocked(candidate,candidate+Vector2.RIGHT*.72,.1,.28,"",false):
				test_pos=candidate
				break
		g.position_xz=test_pos
		foe.at=test_pos+Vector2.RIGHT*.72
		g.air=2.0
		if g.hero_melee_reachable(foe.at,1.8):
			failures.append(id+": melee hit across levels")
		g.air=0.0
		g.crew.at=foe.at+Vector2(12,0)
		foe.next=0.0
		raid._enemy(foe,.02)
		if not foe.has("hero_swing") or g.hp!=100:
			failures.append(id+": live melee lacks warning")
			_leave_live()
			continue
		var order: Dictionary=foe.hero_swing
		# The strike is authored on the separate limbs. Root pitch is not a
		# presentation signal, especially for a horizontal or rising attack.
		var wrist: Node3D=foe.parts.HandR[0]
		var at_start:=wrist.quaternion
		var wind_motion:=0.0
		for i in range(1,5):
			raid.elapsed=lerpf(float(order.start),float(order.contact),float(i)*.18)
			raid._enemy(foe,.025)
			wind_motion=maxf(wind_motion,at_start.angle_to(wrist.quaternion))
		if g.hp!=100 or wind_motion<.25 or not g.last_enemy_contact.is_empty():
			failures.append(id+": windup lacked readable arm motion or damaged early")
		var edge: Vector2=g.position_xz
		g.position_xz=foe.at+Vector2.RIGHT*.72
		raid.elapsed=float(foe.hero_swing.contact)+.01
		raid._enemy(foe,.02)
		if g.hp!=100 or foe.has("hero_swing"):
			failures.append(id+": flank escape still took damage")
		g.position_xz=edge
		raid.elapsed+=3.0
		raid._enemy(foe,.02)
		if not foe.has("hero_swing"):
			failures.append(id+": subsequent melee did not wind up")
			_leave_live()
			continue
		raid._damage(foe,1,g.position_xz,false)
		if foe.has("hero_swing") or g.hp!=100:
			failures.append(id+": attack not interrupted by hero hit")
		raid.elapsed+=3.0
		raid._enemy(foe,.02)
		if not foe.has("hero_swing"):
			failures.append(id+": interrupted melee did not recover")
			_leave_live()
			continue
		raid.elapsed=float(foe.hero_swing.contact)+.01
		raid._enemy(foe,.02)
		var expected_hp:=100-int(foe.stats.damage)*18/400
		if raid.damage_remainders.get("host",0)!=int(foe.stats.damage)*18%400:
			failures.append(id+": incorrect fractional melee damage")
		raid._enemy(foe,.02)
		if g.hp!=expected_hp:
			failures.append(id+": melee contact did not land exactly once")
		g.contact_at=g.now+.1
		g.jump_buffer=g.now+.2
		g.hurt_hero(100,"fixture")
		if g.hp!=0 or g.contact_at>=0.0 or g.jump_buffer>0.0:
			failures.append(id+": lethal blow did not cancel pending actions")
		g.jump()
		if g.jump_buffer>0.0 or g.attack(""):
			failures.append(id+": downed hero can act")
		var here: Vector2=g.position_xz
		g.crew.at=here
		g._update_rescue()
		g.now+=.70
		g._update_rescue()
		if g.hp!=0: failures.append(id+": rescue finished too early")
		g.now+=.27
		g._update_rescue()
		if g.hp!=55 or g.hurt_hero(1,"recover"):
			failures.append(id+": companion rescue or short protection")
		g.now+=1.3
		g.hurt_hero(100,"fixture")
		g.crew.at=here+Vector2(16,0)
		g.now+=9.9
		g._update_rescue()
		if g.hp!=0: failures.append(id+": fallback finished too early")
		g.now+=.2
		g._update_rescue()
		var res: Array=g.events.filter(func(e): return e.kind=="heroRevived")
		if g.hp!=55 or g._blocked(g.position_xz,g.position_xz,0.0,.32,"",false) or res.size()!=2 or res.back().method!="camp":
			failures.append(id+": safe camp fallback")
		print("HERO RESCUE ",id," health=",g.hp," revives=",res.size()," position=",g.position_xz)
		_leave_live()
	for failure in failures: push_error(failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func verify_hero_boulder() -> void:
	var bad:Array=[]
	for id in ["compact","frontier"]:
		var btn:Button=menu.find_child("fort_test_"+id,true,false)
		btn.pressed.emit()
		var g: Node3D=session
		g.updating=false
		await get_tree().process_frame
		var s: Node3D=g.siege
		var ai: Node3D=s.throwers
		var cast: Array=s.opening.queue.filter(func(e):return e.get("thrower",false))
		if s.phase!="wave" or cast.size()!=2: bad.append(id+": menu/wave roster"); continue
		for entry in cast: s._spawn(entry)
		var a: Dictionary=s.enemies[0]
		var b: Dictionary=s.enemies[1]
		var found:=false
		for x in range(-19,20):
			for z in range(-19,20):
				var at:=Vector2(x,z)
				if at.length()>22.0 or g._blocked(at,at,0.0,.38,"",false): continue
				a.at=at
				if not ai._target(a).is_empty(): continue
				g.position_xz=at+Vector2(5,0)
				if g._blocked(g.position_xz,g.position_xz,0.0,.38,"",false): continue
				if ai._exposed_hero(a).is_empty(): continue
				found=true
				break
			if found: break
		if not found: bad.append(id+": no open approach"); continue
		b.at=a.at
		var mark: Vector2=g.position_xz
		var initial: int=g.hp
		for attempt in ["dodge","hit","jump","cover"]:
			g.position_xz=mark
			g.air=0.0
			s.elapsed+=15
			if not ai.update(a) or not a.get("throw_order",{}).get("hero",false):
				bad.append(id+": hero windup "+attempt)
				break
			if ai.update(b): bad.append(id+": duplicate hero reservation")
			s.elapsed+=float(ai.cfg.setup)+.002
			ai.update(a)
			if ai.shots.size()!=1 or g.hp!=initial: bad.append(id+": early contact "+attempt); break
			if attempt=="dodge": g.position_xz=mark+Vector2(0,2.0)
			if attempt=="jump": g.air=1.1
			if attempt=="cover":
				var cover:=mark+Vector2(-.34,0)
				g.build.records["hero-boulder-cover"]={"id":"hero-boulder-cover","x":cover.x,"z":cover.y,"yaw":PI*.5,"type":"wall","hp":220}
			s.elapsed+=float(ai.cfg.flight)+.002
			ai.tick()
			var expected: int=22 if attempt=="hit" else 0
			if g.hp!=initial-expected or not ai.shots.is_empty() or not ai.reservations.is_empty():
				bad.append(id+": impact or cleanup "+attempt+" HP "+str(g.hp))
			if attempt=="cover":
				var hits: Array=g.events.filter(func(e):return e.kind=="orcBoulderImpact")
				if hits.is_empty() or not hits.back().blocked: bad.append(id+": real cover did not intercept")
			initial=g.hp
		print("HERO BOULDER ",id," final_hp=",g.hp)
	for failure in bad: print("FAIL ",failure)
	get_tree().quit(0 if bad.is_empty() else 1)


func verify_bat_hunt() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var btn:Button=menu.find_child("fort_test_"+id,true,false)
		btn.pressed.emit()
		var g: Node3D=session
		g.updating=false
		await get_tree().process_frame
		var raid: Node3D=g.siege
		var roster: Array=raid.opening.queue.filter(func(e):return e.type=="flyer")
		if raid.phase!="wave" or roster.is_empty():
			failures.append(id+": real test flyer not found")
			continue
		raid._spawn(roster[0])
		raid.spawn_index+=1
		raid._spawn(roster[0])
		var bat: Dictionary=raid.enemies[0]
		var second: Dictionary=raid.enemies[1]
		var origin:=Vector2(INF,INF)
		var mark:=Vector2.ZERO
		for x in range(-15,16):
			for z in range(-15,16):
				var point:=Vector2(x,z)
				var target:=point+Vector2.RIGHT*3.0
				if g._blocked(target,target,0.0,.38,"",false): continue
				if not raid.projectile_clear(raid._world(point,2.50),raid._world(target,.63),""): continue
				origin=point
				mark=target
				break
			if origin.x!=INF: break
		if origin.x==INF:
			failures.append(id+": no open approach")
			continue
		var previous_hp: int=g.hp
		for mode in ["miss","interrupt","hit","cover"]:
			bat.at=origin
			second.at=origin
			bat.lift=2.50
			second.lift=2.50
			bat.next=0.0
			bat.stun=0.0
			g.position_xz=mark
			raid.elapsed+=10.0
			raid._bat(bat,.02)
			if not bat.has("bat_hunt") or g.hp!=previous_hp:
				failures.append(id+": no advance warning "+mode)
				break
			if raid._start_bat_hunt(second): failures.append(id+": simultaneous hunt")
			var wings_before:=Vector3.ZERO
			if bat.parts.has("WingL"): wings_before=bat.parts.WingL[0].rotation
			raid.elapsed+=.40
			raid._bat(bat,.025)
			if g.hp!=previous_hp or bat.at!=origin: failures.append(id+": hit or moved during warning")
			if bat.parts.has("WingL") and wings_before.is_equal_approx(bat.parts.WingL[0].rotation):
				failures.append(id+": windup did not change wing pose")
			if mode=="miss": g.position_xz=mark+Vector2.DOWN*1.6
			if mode=="interrupt":
				raid._damage(bat,1,origin,false)
				if bat.has("bat_hunt"): failures.append(id+": interruption did not release hunt")
				continue
			if mode=="cover":
				var cover:=mark-Vector2.RIGHT*.42
				g.build.records["bat-cover"]={"id":"bat-cover","x":cover.x,"z":cover.y,"yaw":PI*.5,"type":"wall","hp":220}
			for i in range(24):
				raid.elapsed+=.025
				raid._bat(bat,.025)
			var hits: Array=g.events.filter(func(e):return e.kind=="batHuntEnd")
			var expected: int=int(bat.stats.damage) if mode=="hit" else 0
			if g.hp!=previous_hp-expected or hits.is_empty() or bool(hits.back().blocked)!=(mode=="cover"):
				failures.append(id+": wrong contact "+mode+" hp="+str(g.hp))
			for i in range(29):
				raid.elapsed+=.025
				raid._bat(bat,.025)
			if bat.has("bat_hunt") or float(bat.lift)<1.9: failures.append(id+": bat failed pull-up "+mode)
			previous_hp=g.hp
		print("BAT HUNT ",id," final_hp=",g.hp)
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)


func verify_breach_repair() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		var chosen: String=""
		var at:=Vector2.ZERO
		for point in [Vector2(7,-6),Vector2(-7,-6),Vector2(7,6),Vector2(-7,6),Vector2(1,-8)]:
			at=point
			g.position_xz=at+Vector2.DOWN*2.7
			b.items.wall=1
			chosen=b.place("wall",at,0)
			if not chosen.is_empty(): break
		if chosen.is_empty():
			failures.append(id+": could not place original wall")
			continue
		var row: Dictionary=b.records[chosen]
		var test_from: Vector2=at+Vector2.DOWN*.58
		if not b.blocking(test_from,at,0,.2,false): failures.append(id+": no original blocker")
		_live_key(g,KEY_ENTER)
		raid._structure_hit(row,{"id":"fixture"},int(row.hp))
		if row.hp!=0 or row.node.visible or b.blocking(test_from,at,0,.2,false):
			failures.append(id+": wall break did not open path")
		var pre: Dictionary=g.stock.duplicate()
		_live_key(g,KEY_J)
		if row.hp!=0 or g.stock!=pre: failures.append(id+": in-wave shortcut allowed")
		raid._cleared()
		g.stock.stone=1
		var dry: Dictionary=g.stock.duplicate()
		_live_key(g,KEY_J)
		if row.hp!=0 or g.stock!=dry or not b.repair_hint().contains("Не хватает"): failures.append(id+": unaffordable rebuild spent or claimed")
		g.stock.wood=8
		g.stock.stone=9
		g.position_xz=at
		_live_key(g,KEY_J)
		if row.hp!=0 or g.stock.wood!=8 or g.stock.stone!=9: failures.append(id+": rebuilt on the player")
		g.position_xz=at+Vector2.DOWN*2.7
		if not b.repair_hint().contains("Закрыть пролом"): failures.append(id+": no contextual prompt")
		var kit_count: int=b.items.repair
		_live_key(g,KEY_J)
		_live_key(g,KEY_J)
		var repairs: Array=g.events.filter(func(e):return e.kind=="rebuildBreach")
		if row.hp!=row.max_hp or not row.node.visible or not b.blocking(test_from,at,0,.2,false) or g.stock.wood!=7 or g.stock.stone!=7 or repairs.size()!=1 or b.items.repair!=kit_count:
			failures.append(id+": rebuild failed, wrong cost, or double-spend")
		print("BREACH REPAIR ",id," id=",chosen," hp=",row.hp," repairs=",repairs.size())
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_crowd_front() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		for x in [-1,1]:
			var at:=Vector2(x,-8)
			g.position_xz=at+Vector2.DOWN*2.7
			if b.place("fence",at,0)=="": failures.append(id+": wall fixture")
		g.position_xz=Vector2(12,5)
		_live_key(g,KEY_ENTER)
		# Use the live spawn and movement paths with two overlapping lanes.
		raid.enemies.clear()
		for i in 6:
			raid.spawn_index=i
			raid._spawn({"portal":0,"type":"runner","x":-.7 if i<3 else .7,"z":-11.0})
			raid.enemies.back().goal=Vector2(-1 if i<3 else 1,0)
		var peak_span:=0.0
		var crossed_intact:=false
		for j in 70: # Same approach distance at half speed.
			raid.elapsed+=.02
			raid._sample_crowd()
			var half: Array=raid.enemies.slice(0,3).map(func(e): return e.at.x)
			peak_span=maxf(peak_span,float(half.max())-float(half.min()))
			for foe in raid.enemies:
				raid._enemy(foe,.02)
			g.contacts.solve(g)
			for foe in raid.enemies:
				if absf(foe.at.x)<1.9 and foe.at.y>-7.8: crossed_intact=true
		var contacts:= {}
		for event in g.events:
			if event.kind=="raidHit": contacts[event.target]=true
		if peak_span<.22 or contacts.size()<2 or crossed_intact:
			failures.append(id+": insufficient lateral spacing/contact or intact wall clipping")
		# A wall actually falls. Nearby detouring enemies discard that stale route.
		var panel: Dictionary=b.records.values().filter(func(row): return row.type=="fence" and row.x==-1)[0]
		var runner: Dictionary=raid.enemies[0]
		runner.route=PackedVector2Array([runner.at+Vector2.LEFT*4])
		runner.point=0
		if panel.hp>0: raid._structure_hit(panel,runner,int(panel.hp))
		if panel.hp!=0 or not runner.route.is_empty(): failures.append(id+": breach did not release a nearby detour")
		print("CROWD ",id," rank_spread=",peak_span," panels_contacted=",contacts.size()," clipping=",crossed_intact)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_hex_flight() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		var at:=Vector2(1,-8)
		var origin:=at+Vector2.UP*5.2
		g.position_xz=at+Vector2.DOWN*2.7
		b.items.wall=3
		var key: String=b.place("wall",at,0)
		if key=="":
			failures.append(id+": legal target wall")
			_leave_live()
			continue
		var panel: Dictionary=b.records[key]
		var hp: int=panel.hp
		_live_key(g,KEY_ENTER)
		g.position_xz=Vector2(12,5)
		raid._spawn({"portal":0,"type":"runner","mage":true,"x":origin.x,"z":origin.y})
		var mage: Dictionary=raid.enemies.back()
		raid._enemy(mage,.02)
		if not mage.has("hex_order") or mage.hex_target.id!=key:
			failures.append(id+": no telegraph in real siege")
			_leave_live()
			continue
		raid.elapsed=.72
		raid._enemy(mage,.02)
		if panel.hp!=hp or not raid.hexes.shots.is_empty(): failures.append(id+": damage or release during telegraph")
		raid._damage(mage,1,origin,false)
		if mage.has("hex_order") or raid.hexes.reserved.has(key): failures.append(id+": real hit did not clear cast and reservation")
		raid.elapsed=4.5
		raid._enemy(mage,.02)
		raid.elapsed=6.1
		raid._enemy(mage,.02)
		if panel.hp!=hp or raid.hexes.shots.size()!=1:
			failures.append(id+": projectile not airborne, or damage applied at launch")
			_leave_live()
			continue
		raid.elapsed=6.31
		raid.hexes.tick()
		if panel.hp!=hp or raid.hexes.shots.is_empty(): failures.append(id+": early mid-flight damage")
		raid.elapsed=6.56
		raid.hexes.tick()
		if panel.hp!=hp-int(raid.db.mage.damage) or not raid.hexes.shots.is_empty(): failures.append(id+": arrival damage not applied exactly once")
		var post_hit: int=panel.hp
		raid.elapsed=15
		raid._enemy(mage,.02)
		raid.elapsed=16.5
		raid._enemy(mage,.02)
		if raid.hexes.shots.size()!=1: failures.append(id+": second cast not released")
		var cover:=at+Vector2.UP*2
		g.position_xz=cover+Vector2.DOWN*1.65
		var shield: String=b.place("wall",cover,0)
		g.position_xz=Vector2(12,5)
		for j in 24:
			raid.elapsed+=.02
			raid.hexes.tick()
		var impacts: Array=g.events.filter(func(e): return e.kind=="hexImpact")
		if shield=="" or panel.hp!=post_hit or impacts.size()!=2 or not impacts.back().blocked or not raid.hexes.reserved.is_empty():
			failures.append(id+": newly added wall did not intercept released spell; shield="+shield+" impacts="+str(impacts))
		print("HEX ",id," damage=",hp-int(panel.hp)," impacts=",impacts.size()," shield=",shield," blocked=",not impacts.is_empty() and impacts.back().blocked)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_intermission() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		g._update_hud()
		if g.siege_reward.visible or g.preview.visible or not g.siege_hud.title.text.contains("Волна 1"):
			failures.append(id+": opening clutter or missing first direction")
		_live_key(g,KEY_F1)
		if not g.preview.visible: failures.append(id+": controls not discoverable")
		_live_key(g,KEY_F1)
		var at:=Vector2(1,-8)
		g.position_xz=at+Vector2.DOWN*2.7
		b.items.wall=1
		var key: String=b.place("wall",at,0)
		if key=="":
			failures.append(id+": legal repair fixture")
			_leave_live()
			continue
		var panel: Dictionary=b.records[key]
		var pre: Dictionary=g.stock.duplicate()
		_live_key(g,KEY_ENTER)
		raid._structure_hit(panel,{"id":"fixture"},int(panel.hp))
		for j in 4600:
			g.tick(.025,Vector2.ZERO)
			for foe in raid.enemies: raid._damage(foe,999,at)
			if raid.phase!="wave": break
		g.now=maxf(g.now,g.message_until+.05)
		g.position_xz=at+Vector2.DOWN*2.7
		g._update_hud()
		var reward: Dictionary=raid.last_clear.get("reward",{})
		if raid.wave!=2 or reward.is_empty() or not g.siege_reward.visible or not g.siege_reward.text.contains("Камень +"+str(int(reward.get("stone",-1)))) or not g.siege_hud.title.text.contains("Волна 2") or g.preview.visible:
			failures.append(id+": real summary missing or wrong")
		if g.stock.wood!=pre.wood+int(reward.get("wood",0)) or not g.prompt.text.contains("Закрыть пролом"):
			failures.append(id+": summary masked repair or inconsistently granted reward")
		_live_key(g,KEY_J)
		g.position_xz=Vector2.ZERO
		g.progress.coins=0
		g.now=maxf(g.now,g.message_until+.05)
		g._update_hud()
		if panel.hp!=panel.max_hp or not raid.prep_breach().is_empty() or not g.prompt.text.contains("монеты"):
			failures.append(id+": repaired marker survived or camp quote not shown")
		var price: Dictionary=g.progress.rules.camp["2"]
		g.progress.coins=price.coins
		g.stock.wood=maxi(g.stock.wood,int(price.wood))
		g.stock.stone=maxi(g.stock.stone,int(price.stone))
		g._update_hud()
		if not g.prompt.text.contains("P · Улучшить костёр") or not g.prompt.text.contains("Мьёльнир"):
			failures.append(id+": affordable camp action not shown")
		_live_key(g,KEY_P)
		if g.progress.camp_level!=2: failures.append(id+": hint action failed")
		g.now=float(raid.last_clear.get("at",g.now))+raid.REWARD_READOUT_SECONDS+.08
		g._update_hud()
		if g.siege_reward.visible: failures.append(id+": reward remains after interval")
		_live_key(g,KEY_ENTER)
		g._update_hud()
		if raid.phase!="wave" or g.siege_reward.visible or g.progress.camp_hint()!="":
			failures.append(id+": intermission UI leaked into wave")
		print("INTERMISSION ",id," wood=",reward.get("wood",-1)," repaired=",panel.hp," camp=",g.progress.camp_level," next_wave=",raid.wave)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_wall_support() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		_open_live(id)
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		var buddy: Node3D=g.crew
		var at:=Vector2(1,-8)
		g.position_xz=at+Vector2.DOWN*2.7
		b.items.wall=1
		var key: String=b.place("wall",at,0)
		if key=="":
			failures.append(id+": legal pressure wall")
			_leave_live()
			continue
		var panel: Dictionary=b.records[key]
		_live_key(g,KEY_ENTER)
		g.position_xz=Vector2(0,4)
		buddy.at=Vector2(1,-3.6)
		buddy.tick(.02)
		for i in 2:
			raid.spawn_index=i
			raid._spawn({"portal":0,"type":"runner","x":at.x+float(i)*.45,"z":at.y-.64})
			raid.enemies.back().goal=Vector2(at.x+float(i)*.45,0)
		var first: Dictionary=raid.enemies[0]
		var second: Dictionary=raid.enemies[1]
		var hp: int=panel.hp
		raid._enemy(first,.02)
		g.now+=.31
		buddy.tick(.02)
		if panel.hp>=hp or not buddy.order.is_empty():
			failures.append(id+": one contact did not deal damage or triggered support prematurely")
		var post:=Vector2(1,-3)
		if not buddy.guard(post): failures.append(id+": legal manual order")
		raid.elapsed=.48
		raid._enemy(second,.02)
		g.now+=.31
		buddy.tick(.02)
		if buddy.order.is_empty() or buddy.order.auto:
			failures.append(id+": manual order overwritten under pressure")
		buddy.release()
		var overlapped:=false
		for j in 85:
			g.now+=.02
			buddy.tick(.02)
			if b.blocking(buddy.at,buddy.at,0,.26,false): overlapped=true
		var held: bool=buddy.order.get("wall","")==key and buddy.mode=="holding" and buddy.at.y>at.y+.8
		if not held or overlapped: failures.append(id+": did not hold protected position inside the wall or overlapped")
		if raid.enemies.any(func(e): return e.hp<int(raid.db.stats.runner.hp)):
			failures.append(id+": companion attacked through intact wall")
		g.now+=2.5
		buddy.tick(.02)
		if not buddy.order.is_empty() or buddy.mode!="follow": failures.append(id+": stale contact did not release companion")
		for foe in [first,second]:
			foe.next=0.0
			raid._enemy(foe,.02)
		g.now+=.32
		buddy.tick(.02)
		if buddy.order.get("wall","")!=key: failures.append(id+": could not respond again")
		g.hp=0
		buddy.tick(.02)
		if not buddy.order.is_empty(): failures.append(id+": guarding overrode hero rescue")
		print("WALL SUPPORT ",id," held=",held," clipped=",overlapped," damage=",hp-int(panel.hp)," released_for_rescue=",buddy.order.is_empty())
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_creator_reset() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("creator_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var r: Node3D=g.rune_hammer
		var s: Node3D=g.siege
		_live_key(g,KEY_5)
		if not r.equipped or not g.attack(""):
			failures.append(id+": workshop queued attack not reached")
		_live_key(g,KEY_ENTER)
		if not r.equipped or g.contact_at>=0 or g.attack_at>=0:
			failures.append(id+": queued workshop attack leaked into trial")
		_live_key(g,KEY_U)
		if not r.rune: failures.append(id+": legitimate trial upgrade not exercisable")
		_live_key(g,KEY_C)
		if r.flight.is_empty(): failures.append(id+": live trial throw not reached")
		for i in 12: g.tick(.02,Vector2.ZERO)
		var arc:=Node3D.new()
		arc.set_meta("trial_effect",true)
		s.add_child(arc)
		g.crew.next_swing=g.now+90
		g.crew.wound_at=g.now
		g.crew.impact_at=g.now+.12
		g.crew.observed_flank=2
		g.crew.observed_breach="fixture"
		_live_key(g,KEY_BACKSPACE)
		if s.phase!="prep" or g.creator.report.result!="stopped" or not arc.is_queued_for_deletion() or arc.visible:
			failures.append(id+": stopped trial left active visuals")
		if r.rune or not r.equipped or not r.carried.visible or r.thrown.visible or not r.flight.is_empty() or not r.feedback.trail.is_empty():
			failures.append(id+": stopped trial leaked hammer or previous path")
		if g.crew.next_swing>0 or g.crew.impact_at>=0 or g.crew.observed_flank>=0 or g.crew.observed_breach!="":
			failures.append(id+": stopped trial left companion timers")
		if not g.attack(""): failures.append(id+": workshop input still on cooldown")
		_live_key(g,KEY_U)
		r.charge=31
		_live_key(g,KEY_ENTER)
		# A complete trial uses real queue and siege tick, with fixture kills.
		for i in 3500:
			g.tick(.025,Vector2.ZERO)
			for foe in s.enemies:
				s._damage(foe,999,Vector2.ZERO)
			if s.phase!="wave": break
		if g.creator.report.result!="cleared" or not r.rune or r.charge!=31 or s.enemies.size()!=0 or not g.attack(""):
			failures.append(id+": natural clear did not preserve workshop rune or restore input")
		print("CREATOR RESET ",id," cleared=",g.creator.report.result," lasting_rune=",r.rune," charge=",r.charge)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_creator_save() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var path: String="user://verify-layout-"+id+".json"
		for suffix in ["",".bak",".tmp"]:
			if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
		_open_live(id,"creator")
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var store: Node=g.creator.storage
		var at:=Vector2(-6,4)
		g.position_xz=at+Vector2(-1,2.7)
		var frame: String=b.place("frame",at,0)
		var deck: String=b.place("deck",at,0)
		b.mounts.enabled=true
		var rig: String=b.place("cannon",at,0)
		b.mounts.enabled=false
		if frame=="" or deck=="" or rig=="":
			failures.append(id+": legal creator mounted layout; "+g.message)
			_leave_live()
			continue
		var gun: Dictionary=b.records[rig]
		gun.branch="control"
		gun.ammo=10
		gun.hp-=19
		var data: Dictionary=store.capture()
		if not store.write_layout(path) or not store.write_layout(path): failures.append(id+": files not written")
		_live_key(g,KEY_ENTER)
		siege_fixture_damage(g,gun)
		if store.capture()!=data: failures.append(id+": in-trial save persisted battle damage")
		_leave_live()
		_open_live(id,"creator")
		g=session
		g.updating=false
		b=g.build
		store=g.creator.storage
		g.position_xz=Vector2(28,27)
		var file:=FileAccess.open(path,FileAccess.WRITE)
		file.store_string("{bad")
		file.close()
		if not store.read_layout(path):
			failures.append(id+": backup restore after corrupt primary")
		elif store.capture()!=data:
			failures.append(id+": save round trip differed")
		var invalid: Dictionary=data.duplicate(true)
		invalid.pieces.append(invalid.pieces[0].duplicate(true))
		if store.apply(invalid) or store.capture()!=data:
			failures.append(id+": invalid occupied slot did not roll back")
		invalid=data.duplicate(true)
		invalid.map="foreign"
		if store.apply(invalid) or store.capture()!=data:
			failures.append(id+": cross-map save accepted")
		print("CREATOR SAVE ",id," restored=",b.records.size()," control=",data.pieces[2].branch)
		_leave_live()
		for suffix in ["",".bak",".tmp"]:
			if FileAccess.file_exists(path+suffix): DirAccess.remove_absolute(path+suffix)
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func siege_fixture_damage(g: Node3D, row: Dictionary) -> void:
	g.siege._structure_hit(row,{"id":"save-fixture"},int(row.hp))

func verify_local_two() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		var buddy: Node3D=g.crew
		var wall:=Vector2(1,-8)
		g.position_xz=Vector2(4,-5.7)
		b.items.wall=1
		var fence: String=b.place("wall",wall,0)
		if fence=="" or buddy.local_player: failures.append(id+": legal PC session / test wall")
		_live_key(g,KEY_F2)
		if not buddy.local_player: failures.append(id+": F2 did not join second seat")
		buddy.at=Vector2(1,-5.9)
		var hp: int=g.hp
		var start: Vector2=buddy.at
		var host: Vector2=g.position_xz
		var clipped:=false
		for i in 35:
			buddy.local_input(Vector2.UP,false)
			g.tick(.02,Vector2.ZERO)
			if buddy.at.y<wall.y+.15: clipped=true
		g._update_view(.10)
		if buddy.at.distance_to(start)<1.0 or g.position_xz!=host or clipped or g.local_framing.is_zero_approx():
			failures.append(id+": second movement/camera independent or wall collision")
		_live_key(g,KEY_ENTER)
		raid.spawn_index=raid.opening.queue.size()
		raid._spawn({"portal":0,"type":"runner","hp":20,"x":1.0,"z":-8.8})
		raid._spawn({"portal":0,"type":"runner","hp":20,"x":3.0,"z":-6.5})
		var covered: Dictionary=raid.enemies[-2]
		var open_target: Dictionary=raid.enemies[-1]
		for foe in [covered,open_target]:
			foe.stun=12.0
		buddy.local_input(Vector2.ZERO,false)
		buddy.look=Vector2.UP
		_live_key(g,KEY_PERIOD)
		for i in 34: g.tick(.02,Vector2.ZERO)
		if covered.hp!=20 or open_target.hp!=20: failures.append(id+": attack crossed cover or ignored direction")
		buddy.at=Vector2(3,-4.75)
		buddy.pace=Vector2.ZERO
		buddy.look=Vector2.UP
		_live_key(g,KEY_PERIOD)
		g.tick(.05,Vector2.ZERO)
		if open_target.hp!=20: failures.append(id+": hit before windup")
		for i in 10: g.tick(.02,Vector2.ZERO)
		var hits: Array=g.events.filter(func(e): return e.kind=="localVikingHit")
		if hits.size()!=1 or open_target.hp!=0 or g.hp!=hp or g.last_attack>-1.0:
			failures.append(id+": second player could not finish opponent independently")
		g.position_xz=Vector2(4,-4.75)
		if not g.hurt_hero(100,"local-rescue-test"):
			failures.append(id+": live down state not reachable")
		for i in 60: g.tick(.02,Vector2.ZERO)
		if g.hp!=55 or not buddy.local_player:
			failures.append(id+": nearby second player did not rescue")
		_live_key(g,KEY_F2)
		if buddy.local_player or not buddy.local_axes.is_zero_approx() or buddy.impact_at>=0:
			failures.append(id+": bot did not take control cleanly")
		_live_key(g,KEY_F2)
		g.recover_at=-1.0
		buddy.recover_at=-1.0
		g.position_xz=Vector2(7.7,-4.75)
		buddy.at=Vector2(7.0,-4.75)
		raid._spawn({"portal":0,"type":"runner","hp":30,"x":6.2,"z":-4.75})
		var melee: Dictionary=raid.enemies[-1]
		melee.next=raid.elapsed
		var prev_host_hp: int=g.hp
		if not raid._hero_attack(melee) or not melee.get("hero_swing",{}).get("guest",false) or buddy.hp!=100:
			failures.append(id+": closest P2 was not selected in wind-up")
		else:
			var start_order: Dictionary=melee.hero_swing
			raid.elapsed=start_order.contact
			g.position_xz=Vector2(6.7,-4.75)
			buddy.at=Vector2(9.0,-4.75)
			raid._hero_attack(melee)
			if buddy.hp!=100 or g.hp!=prev_host_hp:
				failures.append(id+": a sidestepped guest swing retargeted P1")
		raid.elapsed+=2.0
		melee.next=raid.elapsed
		g.position_xz=Vector2(7.65,-4.75)
		buddy.at=Vector2(7.0,-4.75)
		if raid._hero_attack(melee) and melee.has("hero_swing"):
			raid.elapsed=melee.hero_swing.contact
			raid._hero_attack(melee)
		if buddy.hp>=100 or g.hp!=prev_host_hp:
			failures.append(id+": committed hit should hurt P2 only")
		var injured_hp: int=buddy.hp
		_live_key(g,KEY_F2)
		_live_key(g,KEY_F2)
		if buddy.hp!=injured_hp: failures.append(id+": F2 incorrectly healed the same Viking")
		if not buddy.hurt(100,"guest-rescue-fixture"): failures.append(id+": P2 failed to enter down state")
		if not g.hurt_hero(100,"both-down-fixture"): failures.append(id+": P1 failed to enter down state")
		g.now+=1.2
		g._update_rescue()
		buddy._update_down()
		g.now+=1.1
		g._update_rescue()
		buddy._update_down()
		if g.hp!=0 or buddy.hp!=0 or g.rescue_since>=0 or buddy.rescue_since>=0:
			failures.append(id+": both downed players illegally rescued each other")
		g._revive_hero(false)
		buddy._update_down()
		g.now+=1.1
		buddy._update_down()
		if buddy.hp!=55 or buddy.hurt(1,"guard-window"):
			failures.append(id+": P1 could not revive P2 or recovery allowed instant damage")
		g.now+=2.0
		if buddy.hurt(100,"camp-fixture"):
			g.now+=10.05
			g.position_xz=Vector2(-15.0,12.0)
			buddy._update_down()
		if buddy.hp!=55 or not buddy.local_player:
			failures.append(id+": camp fallback did not restore the guest in the same seat")
		print("LOCAL TWO ",id," guest_move=",start.distance_to(buddy.at)," kills=",hits.size()," wall_held=",not clipped)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_crew_repair() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		var buddy: Node3D=g.crew
		var at:=Vector2(1,-8)
		g.position_xz=at+Vector2.DOWN*3
		b.items.wall=2
		var breach: String=b.place("wall",at,0)
		var shield: String=b.place("wall",at+Vector2.DOWN*2,0)
		if breach=="" or shield=="":
			failures.append(id+": fixtures not legal")
			_leave_live()
			continue
		var row: Dictionary=b.records[breach]
		buddy.at=at+Vector2.DOWN*2.85
		_live_key(g,KEY_F2)
		_live_key(g,KEY_ENTER)
		raid._structure_hit(row,{"id":"fixture"},int(row.hp))
		g.stock.wood=8
		g.stock.stone=9
		g.position_xz=Vector2(-13,-3)
		_live_key(g,KEY_SLASH)
		if row.hp!=0 or g.stock.stone!=9: failures.append(id+": allowed rebuild during the wave")
		raid._cleared()
		g.stock.wood=8
		g.stock.stone=9
		_live_key(g,KEY_SLASH)
		if row.hp!=0 or g.stock.stone!=9: failures.append(id+": repaired through cover")
		buddy.at=at
		_live_key(g,KEY_SLASH)
		if row.hp!=0 or g.stock.stone!=9: failures.append(id+": rebuilt over P2")
		buddy.at=at+Vector2.UP*1.35
		g.stock.wood=0
		_live_key(g,KEY_SLASH)
		if row.hp!=0 or g.stock.stone!=9 or not b.crew_service_hint().contains("Не хватает"):
			failures.append(id+": spent scarce stock or missed hint")
		g.stock.wood=8
		_live_key(g,KEY_SLASH)
		_live_key(g,KEY_J)
		_live_key(g,KEY_SLASH)
		if row.hp!=row.max_hp or not row.node.visible or g.stock.wood!=7 or g.stock.stone!=7:
			failures.append(id+": wall did not return or shared stock charged twice")
		row.hp=int(row.max_hp)-10
		b.items.repair=0
		_live_key(g,KEY_SLASH)
		if row.hp!=row.max_hp or g.stock.stone!=6:
			failures.append(id+": partial repair did not use shared stone")
		g.hp=0
		row.hp=int(row.max_hp)-10
		_live_key(g,KEY_SLASH)
		if row.hp!=row.max_hp or g.stock.stone!=5:
			failures.append(id+": host-down filter swallowed P2 repair")
		buddy.hp=0
		row.hp=int(row.max_hp)-10
		_live_key(g,KEY_SLASH)
		if row.hp>=row.max_hp or g.stock.stone!=5:
			failures.append(id+": downed P2 could spend shared stock")
		print("CREW REPAIR ",id," wall=",breach," wood=",g.stock.wood," stone=",g.stock.stone)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_crew_focus() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.crew
		_live_key(g,KEY_F2)
		_live_key(g,KEY_ENTER)
		b.local_pad_id=12
		b._sample_local_controls(Vector2.ZERO,false,Vector2.ZERO,false,false)
		b._sample_local_controls(Vector2.ZERO,false,Vector2.RIGHT,true,false)
		if not b.local_strike or b.local_axes.length()<.8: failures.append(id+": live input did not arm")
		b._local_tick(.03)
		if b.impact_at<0.0: failures.append(id+": fixture did not queue attack")
		var t: float=g.now
		g._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		g.updating=true
		g._physics_process(.3)
		g.updating=false
		if g.play_focused or g.now!=t or not b.local_axes.is_zero_approx() or b.impact_at>=0.0:
			failures.append(id+": losing focus did not freeze and clear pending guest input")
		g._notification(NOTIFICATION_APPLICATION_FOCUS_IN)
		b._sample_local_controls(Vector2.LEFT,true,Vector2.RIGHT,true,true)
		_live_key(g,KEY_PERIOD)
		if not b.local_axes.is_zero_approx() or b.local_strike or b.local_keys_armed or b.local_pad_armed:
			failures.append(id+": held inputs re-fired on focus regain")
		b._sample_local_controls(Vector2.ZERO,false,Vector2.ZERO,false,false)
		b._sample_local_controls(Vector2.UP,true,Vector2.ZERO,true,false)
		if not b.local_strike or b.local_axes.length()<.8 or not b.local_keys_armed or not b.local_pad_armed:
			failures.append(id+": fresh input after neutral failed")
		var hp: int=b.hp
		var at: Vector2=b.at
		var model: Node3D=b.model
		b._local_device_changed(13,false)
		if not b.local_player: failures.append(id+": unrelated pad stole current seat")
		b._local_device_changed(12,false)
		b._local_device_changed(12,true)
		if b.local_player or b.hp!=hp or b.at!=at or not is_same(b.model,model) or b.local_strike or b.impact_at>=0.0:
			failures.append(id+": unplug/reconnect replaced Viking, lost state or auto-rejoined")
		_live_key(g,KEY_F2)
		if not b.local_player or not is_same(b.model,model): failures.append(id+": deliberate retake failed")
		print("CREW FOCUS ",id," same_viking=",is_same(b.model,model)," health=",b.hp)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_crew_load() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var raid: Node3D=g.siege
		var buddy: Node3D=g.crew
		b.items.turret=1
		b.items.cannon=1
		g.progress.camp_level=3
		var bolts_id:=_test_put_rig(g,"turret")
		var cannon_id:=_test_put_rig(g,"cannon")
		if bolts_id=="" or cannon_id=="":
			failures.append(id+": legal ground rig setup")
			_leave_live()
			continue
		var bolts: Dictionary=b.records[bolts_id]
		var cannon: Dictionary=b.records[cannon_id]
		_live_key(g,KEY_F2)
		_live_key(g,KEY_ENTER)
		g.position_xz=Vector2(12,10)
		buddy.at=Vector2(17,12)
		bolts.ammo=0
		cannon.ammo=0
		b.items.bolts=4
		b.items.slingstones=3
		_live_key(g,KEY_SLASH)
		if bolts.ammo!=0 or cannon.ammo!=0 or b.items.bolts!=4 or b.items.slingstones!=3:
			failures.append(id+": reloaded out of reach")
		buddy.at=Vector2(bolts.x,bolts.z)+Vector2.UP*1.35
		if not b.crew_service_hint().contains("зарядить"): failures.append(id+": missing action hint")
		_live_key(g,KEY_SLASH)
		_live_key(g,KEY_SLASH)
		if bolts.ammo!=4 or b.items.bolts!=0 or b.items.slingstones!=3 or not b.crew_service_hint().contains("Нет болтов"):
			failures.append(id+": ballista took wrong stock or reloaded twice")
		raid._spawn({"portal":0,"type":"runner","hp":90,"x":float(bolts.x)+3.0,"z":float(bolts.z)})
		var foe: Dictionary=raid.enemies[-1]
		raid._shot(bolts,foe,false)
		if bolts.ammo!=3 or foe.hp>=90: failures.append(id+": stocked ballista did not actually fire")
		buddy.at=Vector2(cannon.x,cannon.z)+Vector2.DOWN*1.35
		cannon.branch="control"
		var cap: int=b._rig_capacity(cannon)
		cannon.ammo=cap-1
		_live_key(g,KEY_SLASH)
		if cannon.ammo!=cap or b.items.slingstones!=2:
			failures.append(id+": upgraded capacity not applied")
		cannon.ammo=1
		cannon.mount="deck-fixture"
		_live_key(g,KEY_SLASH)
		cannon.erase("mount")
		if cannon.ammo!=1 or b.items.slingstones!=2:
			failures.append(id+": reloaded upper deck from ground")
		buddy.hp=0
		_live_key(g,KEY_SLASH)
		if cannon.ammo!=1 or b.items.slingstones!=2: failures.append(id+": downed helper reloaded")
		var crew_loads: Array=g.events.filter(func(e): return e.kind=="reloaded" and e.get("crew",false))
		if crew_loads.size()!=2: failures.append(id+": event or shared debit mismatch")
		print("CREW LOAD ",id," ballista_ammo=",bolts.ammo," cannon_capacity=",cap," actions=",crew_loads.size())
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_siege_audio() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var b: Node3D=g.build
		var sound: Node3D=g.siege_audio
		var raid: Node3D=g.siege
		if sound.samples.size()!=19 or sound.voices.size()!=8:
			failures.append(id+": missing audio assets or pool")
		for sample in sound.samples.values():
			if sample.get_length()<.06 or sample.get_length()>1.3: failures.append(id+": invalid sample duration")
		var at:=Vector2(1,-8)
		g.position_xz=at+Vector2.DOWN*2.7
		b.items.wall=1
		var wall: String=b.place("wall",at,0)
		if wall=="":
			failures.append(id+": no fixture wall")
			_leave_live()
			continue
		var row: Dictionary=b.records[wall]
		_live_key(g,KEY_ENTER)
		sound.dispatch()
		if sound.counts.get("waveOpen",0)!=1 or sound.counts.get("waveWind",0)!=0:
			failures.append(id+": opening cue was missed or doubled")
		raid._structure_hit(row,{"id":"fixture"},int(row.hp))
		sound.dispatch()
		sound.dispatch()
		if sound.counts.get("wallBreak",0)!=1: failures.append(id+": breach not heard once")
		g.now+=2.0
		raid._cleared()
		_live_key(g,KEY_J)
		sound.dispatch()
		if sound.counts.get("siegeBreath",0)!=1 or sound.counts.get("wallRepair",0)!=1:
			failures.append(id+": repair and clear cue not dispatched")
		g.now+=2.0
		for i in 45: g.events.append({"kind":"shoot","source":wall})
		sound.dispatch()
		if sound.counts.get("torsion",0)!=1 or sound.voices.size()!=8:
			failures.append(id+": crowded bursts exceeded cue rate")
		_live_key(g,KEY_F5)
		g.now+=3.0
		g.events.append({"kind":"shoot","source":wall})
		sound.dispatch()
		_live_key(g,KEY_F5)
		sound.dispatch()
		if sound.counts.get("torsion",0)!=1 or sound.muted: failures.append(id+": mute replayed old sound")
		g.events.append({"kind":"shoot","source":wall})
		sound.dispatch()
		if sound.counts.get("torsion",0)!=2: failures.append(id+": unmute did not restore fresh cues")
		print("SIEGE AUDIO ",id," ",sound.counts)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_siege_ambience() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var raid: Node3D=g.siege
		var sound: Node3D=g.siege_audio
		var air: Node=sound.ambience
		if air.layers.size()!=3 or sound.voices.size()!=8:
			failures.append(id+": missing or shared audio pool")
		for player in air.layers:
			var wav: AudioStreamWAV=player.stream
			if wav.loop_mode!=AudioStreamWAV.LOOP_FORWARD or wav.loop_end!=72000 or wav.mix_rate!=24000 or wav.stereo:
				failures.append(id+": invalid looping PCM")
		g.position_xz=Vector2.ZERO
		var prep: Vector3=air.target_mix()
		if not is_equal_approx(prep.x,.015) or prep.y<=.01 or prep.z!=0.0:
			failures.append(id+": unexpected hearth mix")
		air.tick(.09)
		if air.gains.x<=0.0 or air.gains.x>=prep.x: failures.append(id+": fade-in did not ease")
		var fire: int=raid.fire
		raid.fire=0
		if air.target_mix().y!=0.0: failures.append(id+": dead fire audible")
		raid.fire=fire
		g.position_xz=Vector2(38,60)
		var water: Vector3=air.target_mix()
		if not is_equal_approx(water.z,.079 if id=="frontier" else 0.0) or water.y!=0.0:
			failures.append(id+": incorrect river coverage or fire distance")
		if air.creek_presence(Vector2(50,60))>=water.z/.079 and id=="frontier":
			failures.append(id+": creek does not fall off")
		_live_key(g,KEY_ENTER)
		var attack: Vector3=air.target_mix()
		if attack.x>=water.x or not is_equal_approx(attack.z,water.z*.46):
			failures.append(id+": wave river/wind did not recede")
		g.position_xz=Vector2.ZERO
		var unalerted: float=air.target_mix().x
		var portal: Dictionary=g.data.meta.portals[int(raid.opening.queue[0].portal)]
		g.position_xz=Vector2(portal.x,portal.z).limit_length(19.0)
		if air.target_mix().x>=unalerted: failures.append(id+": portal does not dampen wind nearby")
		g.position_xz=Vector2.ZERO
		raid._cleared()
		var cleared: Vector3=air.target_mix()
		if cleared.x>=prep.x*.2 or cleared.y<=prep.y: failures.append(id+": missing quiet victory beat")
		g.now+=4.0
		if not is_equal_approx(air.target_mix().x,prep.x): failures.append(id+": wind did not return")
		_live_key(g,KEY_F5)
		if not air.silent or air.gains!=Vector3.ZERO or air.target_mix()!=Vector3.ZERO:
			failures.append(id+": global mute leaked ambience")
		_live_key(g,KEY_F5)
		g._set_play_focus(false)
		if not air.silent or air.target_mix()!=Vector3.ZERO: failures.append(id+": focus loss leaked ambience")
		g._set_play_focus(true)
		air.tick(.09)
		if air.silent or air.gains.x<=0.0 or air.gains.x>=prep.x: failures.append(id+": refocus did not fade back")
		print("SIEGE AMBIENCE ",id," prep=",prep," creek=",water.z," siege=",attack.z," clear=",cleared)
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_siege_rifts() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var raid: Node3D=g.siege
		var fx: Node3D=raid.rifts
		_live_key(g,KEY_ENTER)
		var first: Dictionary=raid.opening.queue[0].duplicate()
		var i:=int(first.portal)
		var j: int=(i+1)%fx.slots.size()
		first.startAt=.4
		var repeat:=first.duplicate()
		repeat.startAt=1.8
		var next:=first.duplicate()
		next.portal=j
		next.startAt=2.6
		raid.opening={"queue":[first,repeat,next],"cap":1}
		raid.tick(.2)
		if fx.slots[i].phase!="charge" or not fx.slots[i].base.visible or fx.slots[i].sweep.visible or not fx.arrived.is_empty():
			failures.append(id+": charge not tied to due arrival")
		raid.tick(.21)
		var stamp: float=fx.arrived.get(i,-1)
		if raid.spawn_index!=1 or fx.slots[i].phase!="surge" or stamp<.40 or not fx.slots[i].sweep.visible:
			failures.append(id+": first emergence did not start surge")
		raid.tick(1.48)
		if raid.spawn_index!=1 or fx.slots[i].phase!="open" or fx.slots[i].sweep.visible or fx.slots[j].base.visible:
			failures.append(id+": cap or stable portal mouth incorrect")
		raid.enemies[0].node.queue_free()
		raid.enemies[0].hp=0
		raid.tick(.01)
		raid.tick(1.50)
		if raid.spawn_index!=2 or float(fx.arrived.get(i,-2))!=stamp or fx.slots[i].phase!="open" or fx.slots[j].base.visible:
			failures.append(id+": duplicate arrival replayed burst or opened capped flank")
		raid.enemies[0].node.queue_free()
		raid.enemies[0].hp=0
		raid.tick(.01)
		if fx.slots[j].phase!="charge" or fx.arrived.has(j):
			failures.append(id+": delayed flank did not charge after cap recovery")
		raid.tick(1.5)
		if fx.slots[j].phase!="surge" or raid.spawn_index!=3:
			failures.append(id+": delayed flank did not surge on arrival")
		raid.fire=0
		raid.tick(.04)
		if not fx.arrived.is_empty() or fx.slots[i].base.visible or fx.slots[j].base.visible:
			failures.append(id+": defeat left portal visible")
		print("SIEGE RIFTS ",id," spawn=",raid.spawn_index," first=",stamp," inactive=",fx.arrived.is_empty())
		_leave_live()
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)

func verify_title_menu() -> void:
	var bad: Array[String]=[]
	menu.reopen()
	if menu.selected_map!="frontier" or not menu.map_buttons["frontier"].button_pressed or menu.map_buttons["compact"].button_pressed:
		bad.append("Frontier default map missing")
	if get_viewport().gui_get_focus_owner()!=menu.mode_buttons["fort_test"] or menu.mode_buttons.size()!=4:
		bad.append("missing keyboard focus or redundant modes")
	if menu.find_child("replay_frontier",true,false): bad.append("debug replay exposed in menu")
	for route in menu.routes.values():
		if route.visible or route.focus_mode!=Control.FOCUS_NONE: bad.append("hidden route focus leak")
	menu.map_buttons["compact"].pressed.emit()
	if not menu.map_buttons["compact"].button_pressed or menu.map_buttons["frontier"].button_pressed or not menu.map_hint.text.contains("Малая"):
		bad.append("map selector lost exclusivity or description")
	menu.mode_buttons["normal"].pressed.emit()
	if not session or session.map_id!="compact" or session.creator or session.fort_test:
		bad.append("wrong map or mode in Normal")
	if session: _live_key(session,KEY_ESCAPE)
	if session or not menu.visible or menu.selected_map!="compact": bad.append("Escape lost map selection")
	menu.mode_buttons["creator"].pressed.emit()
	if not session or not session.creator or session.map_id!="compact":
		bad.append("wrong map or mode in Creator")
	if session: _live_key(session,KEY_ESCAPE)
	menu.map_buttons["frontier"].pressed.emit()
	menu.mode_buttons["fort_test"].pressed.emit()
	await get_tree().process_frame
	if not session or session.map_id!="frontier" or not session.fort_test or session.siege.phase!="wave" or session.siege.opening.queue.size()!=96:
		bad.append("visible Fort Test did not autostart Frontier and 96 enemies")
	if session and session.fort_test:
		var prior: Node3D=session
		_live_key(session,KEY_BACKSPACE)
		await get_tree().process_frame
		await get_tree().process_frame
		if not session or session==prior or session.map_id!="frontier" or session.siege.phase!="wave":
			bad.append("Backspace lost mode/map/autostart")
		if session: _live_key(session,KEY_ESCAPE)
	if session or not menu.visible or get_viewport().gui_get_focus_owner()!=menu.mode_buttons["fort_test"]:
		bad.append("reopen did not restore visible keyboard focus")
	for problem in bad: print("FAIL ",problem)
	print("TITLE MENU 4 routes, Frontier default, map retention, 96-enemy quick start, restart, Escape and focus")
	get_tree().quit(0 if bad.is_empty() else 1)

func verify_siege_hud() -> void:
	var failures: Array[String]=[]
	for id in ["compact","frontier"]:
		var button: Button=menu.find_child("normal_"+id,true,false)
		button.pressed.emit()
		var g: Node3D=session
		g.updating=false
		var raid: Node3D=g.siege
		var hud: PanelContainer=g.siege_hud
		if hud.title.text!="Волна 1" or not hud.cue.text.contains("Орда: 400") or not hud.cue.text.contains("Со всех сторон") or g.preview.visible or hud.bar.value!=100.0:
			failures.append(id+": opening card has wrong content")
		_live_key(g,KEY_F1)
		if not g.preview.visible or not g.preview.text.contains("WASD"): failures.append(id+": F1 does not disclose controls")
		_live_key(g,KEY_F1)
		_live_key(g,KEY_ENTER)
		raid.kills=3
		raid.fire=int(float(raid.campaign.maxFire)*.2)
		g._update_hud()
		if not hud.title.text.contains("3/") or hud.fire_text.text!="Костёр  20%" or not is_equal_approx(hud.bar.value,20.0) or hud.fill.bg_color!=hud.ALERT:
			failures.append(id+": live objective or low fire wrong")
		raid.warning="Следующий натиск: Юг"
		raid.warning_until=raid.elapsed+3.0
		g._update_hud()
		if hud.cue.text!=raid.warning: failures.append(id+": active flank not surfaced")
		var hammer: Node3D=g.rune_hammer
		hammer.made=true
		hammer.rune=true
		hammer.equipped=true
		hammer.charge=int(hammer.cfg.thunder.max)
		g._update_hud()
		if not g.storm_status.visible or g.storm_status.text!="Гром готов  ·  H" or g.storm_meter.value!=100.0:
			failures.append(id+": ready rune or gauge missing")
		g.build.selected="fence"
		g._update_hud()
		if not g.storm_status.text.contains("выйди из стройки") or not g.prompt.text.contains("Забор"):
			failures.append(id+": building action or readiness priority wrong")
		g.build.selected=""
		_live_key(g,KEY_H)
		g._update_hud()
		if not hammer.empowered() or not g.storm_status.text.contains("Режим бога"):
			failures.append(id+": H did not enter storm countdown")
		_leave_live()
		var editor: Button=menu.find_child("creator_"+id,true,false)
		editor.pressed.emit()
		if not session.creator or session.siege_hud.bar.visible or not session.siege_hud.cue.text.contains("Enter"):
			failures.append(id+": Creator prep has combat clutter")
		_leave_live()
		print("SIEGE HUD ",id," prep, flank, low hearth, F1, build, H, Creator")
	for failure in failures: print("FAIL ",failure)
	get_tree().quit(0 if failures.is_empty() else 1)
