extends Node3D
## Interactive movement and harvesting in the Normal opening, separately from
## the recorded Warfront. Scene art and collision proxies are exported from v430.

signal return_to_menu
signal restart_fort(staged: bool)
const BUILD = preload("res://scenes/build.gd")
const SIEGE = preload("res://scenes/siege.gd")
const CREW = preload("res://scenes/companion.gd")
const DamageType = preload("res://scenes/damage_type.gd")
var engineering:Control
var damage_type:DamageType
var siege: Node3D
const PROGRESS = preload("res://scenes/progression.gd")
const RUNE = preload("res://scenes/rune_hammer.gd")
var progress: Node3D
var rune_hammer: Node3D
var crew: Node3D
var contacts := preload("res://scenes/body_contacts.gd").new()
var build: Node3D
var watchtower: Node3D
const HERO_MAX_HP := 100
const RESCUE_DISTANCE := 1.9
const RESCUE_SECONDS := .96
var hp := HERO_MAX_HP
var down_at := -1.0
var hit_at := -10.0
var recover_at := -1.0
var rescue_since := -1.0
var down_pose := 0.0
var map_id := ""
var data: Dictionary
var cam: Camera3D
var crosshair: Label
var actor: Node3D
var companion: Node3D
var terrain: Node3D
var meshes := {}
var batches := {}
var resources := {}
var stock := {}
var bag := {}
var events: Array = []
var buckets := {}
const WoodlandMotion = preload("res://scenes/woodland_motion.gd")
var woodland:=WoodlandMotion.Grove.new()
var woodland_walk:=WoodlandMotion.new()

var guarded_treasure: Node3D
var axes := Vector2.ZERO
var pace := Vector2.ZERO
var position_xz := Vector2.ZERO
var air := 0.0
var floor_id := ""
var lift_velocity := 0.0
var jump_buffer := 0.0
var now := 0.0
var yaw := 0.0
var visual_yaw := 0.0
var hero_motion = preload("res://scenes/hero_motion.gd").new()
var melee_fx: Node3D
var last_enemy_contact: Dictionary={}
var tide_stride := {}
const TideLocomotion = preload("res://scenes/orc_tide_locomotion.gd")
var pitch := 0.38
var distance := 7.7
var local_framing := Vector2.ZERO
var local_zoom := 0.0
var stride := 0.0
var stride_speed := 0.0
var stride_vector := Vector2.ZERO
var attack_at := -1.0
var melee_held := false
var melee_queued := false
var contact_at := -1.0
var last_attack := -10.0
var target_id := ""
var last_chop := ""
var message := ""
var message_until := 0.0
var motion_keys := {}
var canvas := CanvasLayer.new()
var readout := Label.new()
var prompt := Label.new()
var preview := Label.new()
var siege_reward := Label.new()
var shortcuts_open := false
var build_wheel: Control
var hud_panel: PanelContainer
var siege_hud: PanelContainer
var storm_status := Label.new()
var storm_meter := ProgressBar.new()
var random := RandomNumberGenerator.new()
var debris: Node3D
var updating := false
var play_focused := true
var creator: Node
var fort_test: Node
var field_stones: Node3D
var siege_audio: Node3D
const CampLife = preload("res://scenes/camp_life.gd")
var camp_life: Node3D
var raid_forest: Node3D
var day_cycle: Node
var arcade_horde: Node
var battle_forge: Node
var experience: Node

func open(id: String, camera: Camera3D, ui := true, mode := "normal", sun: DirectionalLight3D=null, light: Environment=null) -> void:
	map_id = id
	if mode=="arcade_horde":
		arcade_horde=preload("res://scenes/arcade_horde.gd").new()
		add_child(arcade_horde)
	cam = camera
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/%s-live.json" % id))
	stock = data.meta.stock.duplicate()
	bag = data.meta.players.host.bag.duplicate()
	var terrain_path := "res://assets/%s-live.gltf" % id
	if not ResourceLoader.exists(terrain_path):
		terrain_path = "res://assets/%s-live.glb" % id
	terrain = load(terrain_path).instantiate()
	for guard in terrain.find_children("Camp watch*","Node3D",true,false): guard.free()
	add_child(terrain)
	var heroes: Node3D = load("res://assets/%s-live-heroes.glb" % id).instantiate()
	# The exported pair shares one scene. Only a connected human can add P2.
	heroes.find_child("Hero_guest",true,false).free()
	add_child(heroes)
	actor = heroes.find_child("Hero_host", true, false)
	for key in ["FootL","FootR","HandL","HandR","BodyPivot","HeadPivot"]:
		var part: Node3D = actor.find_child(key,true,false)
		if part:
			motion_keys[key] = [part, part.position, part.rotation]
	woodland_walk.setup(actor,motion_keys,-1)
	for node in terrain.find_children("Gather_*", "Node3D", true, false):
		meshes[String(node.name).trim_prefix("Gather_")] = node
	for row in data.resources:
		resources[row.id] = row
	_restore_batches()
	preload("res://scenes/meadow.gd").apply(terrain,id)
	_index_solids()
	if mode in ["normal","arcade_horde"]:
		raid_forest=preload("res://scenes/raid_forest.gd").new()
		add_child(raid_forest)
		raid_forest.setup(self)
		if arcade_horde: arcade_horde.PRESSURE.close_gates(raid_forest)
	var spawn: Dictionary = data.meta.players.host
	position_xz = Vector2(spawn.x,spawn.z)
	random.seed = 430
	add_child(canvas)
	canvas.add_child(readout)
	canvas.add_child(prompt)
	canvas.add_child(preview)
	canvas.add_child(siege_reward)
	siege_reward.hide()
	canvas.add_child(storm_meter)
	storm_meter.hide()
	if ui:
		_create_ui(mode)
		updating = true
	build = BUILD.new()
	add_child(build)
	build.setup(self)
	siege=SIEGE.new()
	add_child(siege)
	siege.setup(self)
	if DisplayServer.get_name()!="headless": enable_damage_type()
	camp_life=CampLife.new()
	add_child(camp_life)
	camp_life.setup(self)
	siege_audio=preload("res://scenes/siege_audio.gd").new()
	add_child(siege_audio)
	siege_audio.setup(self)
	if DisplayServer.get_name()!="headless":
		melee_fx=preload("res://scenes/melee_impact_fx.gd").new()
		add_child(melee_fx)
		melee_fx.setup()
	crew=CREW.new()
	add_child(crew)
	crew.setup(self)
	if not play_focused: crew.set_local_focus(false)
	progress=PROGRESS.new()
	add_child(progress)
	progress.setup(self)
	rune_hammer=RUNE.new()
	add_child(rune_hammer)
	rune_hammer.setup(self)
	if mode=="creator":
		creator=preload("res://scenes/creator.gd").new()
		add_child(creator)
		creator.setup(self)
	elif mode in ["fort_test","orc_tide"]:
		fort_test=preload("res://scenes/fort_test.gd").new()
		add_child(fort_test)
		fort_test.setup(self,mode=="orc_tide")
	field_stones=preload("res://scenes/field_stones.gd").new()
	add_child(field_stones)
	field_stones.setup(self)
	if not creator and not fort_test and not arcade_horde:
		guarded_treasure=preload("res://scenes/guarded_treasure.gd").new()
		add_child(guarded_treasure)
		guarded_treasure.setup(self)
	if ui and not arcade_horde:
		build_wheel=preload("res://scenes/build_wheel.gd").new()
		canvas.add_child(build_wheel)
		build_wheel.setup(self)
	watchtower=preload("res://scenes/watchtower.gd").new()
	add_child(watchtower)
	watchtower.setup(self,ui and not arcade_horde)
	if creator: creator.init_storage()
	var map_life:=preload("res://scenes/map_life.gd").new()
	map_life.name="MapLife"
	add_child(map_life)
	map_life.setup(self)
	if mode=="normal":
		day_cycle=preload("res://scenes/day_cycle.gd").new()
		add_child(day_cycle)
		day_cycle.setup(self,sun,light,ui)
	if arcade_horde: arcade_horde.setup(self,ui,sun,light)
	if not creator:
		battle_forge = preload("res://scenes/battle_forge.gd").new()
		add_child(battle_forge)
		battle_forge.setup(self, ui)
	if ui:
		engineering=preload("res://scenes/engineering_panel.gd").new()
		canvas.add_child(engineering)
		engineering.setup(self)
	if battle_forge:
		experience = preload("res://scenes/hero_experience.gd").new()
		add_child(experience)
		experience.setup(self, ui)
	if is_instance_valid(crosshair): crosshair.visible=not tactical_siege()
	_update_view(0.0,true)
	if ui: _update_hud()

func enable_damage_type() -> void:
	if is_instance_valid(damage_type): return
	damage_type=DamageType.new()
	damage_type.name="CarvedDamage"
	add_child(damage_type)
	damage_type.setup()

func show_damage(target: StringName, at: Vector3, dealt: int, kind: StringName) -> void:
	if is_instance_valid(damage_type): damage_type.push(target,at,dealt,kind,now,position_xz,cam)

func _create_ui(mode: String) -> void:
	siege_hud=preload("res://scenes/siege_hud.gd").new()
	canvas.add_child(siege_hud)
	siege_hud.setup()
	var panel := PanelContainer.new()
	hud_panel=panel
	panel.position = Vector2(26,24)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#18171ddf")
	frame.border_color = Color("#ac7844")
	frame.set_border_width_all(2)
	frame.set_corner_radius_all(10)
	frame.content_margin_left = 18
	frame.content_margin_right = 18
	frame.content_margin_top = 12
	frame.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel",frame)
	canvas.add_child(panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation",7)
	panel.add_child(rows)
	var heading := Label.new()
	heading.text = ("ОРДА" if arcade_horde else "ФОРТ")+"   /   "+map_id.capitalize()
	heading.add_theme_color_override("font_color",Color("#ffcc8b"))
	heading.add_theme_font_size_override("font_size",18)
	rows.add_child(heading)
	readout.reparent(rows,false)
	readout.custom_minimum_size.x=310
	readout.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	siege_reward.reparent(rows,false)
	siege_reward.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	siege_reward.add_theme_color_override("font_color",Color("#ffd596"))
	siege_reward.add_theme_font_size_override("font_size",17)
	preview.reparent(rows,false)
	preview.text = "WASD ходьба · Shift бег · Space прыжок\nЛКМ атака · F внести / сложить · Esc меню\nDelete отменить чертёж\n1–5 снаряжение · 6–9 форт · V этаж\nF6–F9 орудия и ловушки · M монтаж\nF11 корзина · N взять камень · Y бросить · I пополнить\nF4 верстак · F5 звук"
	if mode=="creator": preview.text+="\nTab испытание · Enter начать · Backspace закончить"
	elif mode in ["fort_test","orc_tide"]: preview.text+="\nO ворота · Backspace повторить тест"
	preview.add_theme_color_override("font_color",Color("#b9b3c0"))
	preview.add_theme_font_size_override("font_size",15)
	preview.hide()
	var help_key:=Label.new()
	help_key.text="F1 · Управление    /    F3 · Камера    /    J · Ремонт" if arcade_horde else "E · Чертежи    /    F1 · Управление"
	preview.text+="\nБашня · E → Ярусы · V высота · F лестница · обзор автоматически\nE · колесо мыши · ЛКМ выбор / чертёж · ПКМ выход\nОдин игрок: LB + правый стик · RB поставить"
	if mode!="creator" and not arcade_horde: preview.text+="\nF2 · подключить или отключить второго игрока"
	help_key.add_theme_color_override("font_color",Color("#b9b3c0"))
	help_key.add_theme_font_size_override("font_size",13)
	rows.add_child(help_key)
	storm_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	storm_status.add_theme_font_size_override("font_size",15)
	rows.add_child(storm_status)
	storm_meter.custom_minimum_size=Vector2(0,7)
	storm_meter.show_percentage=false
	storm_meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	for item in [["background",Color("#333d4b")],["fill",Color("#64dcfc")]]:
		var gauge := StyleBoxFlat.new()
		gauge.bg_color=item[1]
		gauge.set_corner_radius_all(3)
		storm_meter.add_theme_stylebox_override(item[0],gauge)
	storm_meter.reparent(rows,false)
	storm_meter.hide()
	crosshair=Label.new()
	crosshair.text="·"
	crosshair.add_theme_font_size_override("font_size",36)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter=Control.MOUSE_FILTER_IGNORE
	canvas.add_child(crosshair)
	if arcade_horde:
		crosshair.text="+"
		crosshair.add_theme_font_size_override("font_size",22)
		crosshair.add_theme_constant_override("outline_size",4)
		crosshair.add_theme_color_override("font_outline_color",Color("#160f19"))
		crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	prompt.offset_top = -76
	prompt.offset_bottom = -18
	if mode != "creator":
		prompt.offset_top -= 69
		prompt.offset_bottom -= 69
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override("font_size",20)
	prompt.add_theme_color_override("font_shadow_color",Color.BLACK)
	prompt.add_theme_constant_override("shadow_offset_y",2)

var batch_matrices := {}

func _restore_batches() -> void:
	preload("res://scenes/map_palette.gd").restore_world(terrain)
	var wind_cache: Dictionary={}
	var wind_slots:=CampLife.forest_slots(resources,data.slots)
	CampLife.sway_standing(meshes,resources,wind_cache)
	var markers := {}
	for node in terrain.find_children("NativeBatch_*","MeshInstance3D",true,false):
		markers[String(node.name)] = node
	for row in data.instanceSets:
		if not markers.has(row.key): continue
		var marker: MeshInstance3D = markers[row.key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = row.colors != null
		batch.use_custom_data = wind_slots.has(row.key)
		batch.mesh = marker.mesh
		var arr: Array = row.matrices
		batch_matrices[row.key]=arr
		batch.instance_count = int(arr.size()/16.0)
		for j in batch.instance_count:
			batch.set_instance_transform(j,_matrix(arr,j*16))
			if batch.use_colors:
				batch.set_instance_color(j,Color(row.colors[j*3],row.colors[j*3+1],row.colors[j*3+2]))
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = batch
		preload("res://scenes/map_palette.gd").restore_batch_colors(inst, row.matrices)
		inst.transform = marker.transform
		marker.get_parent().add_child(inst)
		marker.hide()
		if wind_slots.has(row.key): CampLife.sway_batched(inst,wind_slots[row.key],self,wind_cache)
		batches[row.key] = inst

func _matrix(a: Array,i: int) -> Transform3D:
	return Transform3D(Basis(Vector3(a[i],a[i+1],a[i+2]),Vector3(a[i+4],a[i+5],a[i+6]),Vector3(a[i+8],a[i+9],a[i+10])),Vector3(a[i+12],a[i+13],a[i+14]))

func _index_solids() -> void:
	for s in data.solids: _index_one_solid(s)

func _index_one_solid(s: Array) -> void:
	woodland.add(s,resources)
	for x in range(floori((minf(s[0],s[2])-s[4]-.4)/5.0),floori((maxf(s[0],s[2])+s[4]+.4)/5.0)+1):
		for z in range(floori((minf(s[1],s[3])-s[4]-.4)/5.0),floori((maxf(s[1],s[3])+s[4]+.4)/5.0)+1):
			var key := Vector2i(x,z)
			if not buckets.has(key): buckets[key] = []
			buckets[key].append(s)

func _surface(at: Vector2, values: Array) -> float:
	var limit := int(data.meta.limit)
	var w := limit*2+1
	var x := clampf(at.x+limit,0,w-1)
	var z := clampf(at.y+limit,0,w-1)
	var x0 := floori(x)
	var z0 := floori(z)
	var x1 := mini(w-1,x0+1)
	var z1 := mini(w-1,z0+1)
	return lerpf(lerpf(values[z0*w+x0],values[z0*w+x1],x-x0),lerpf(values[z1*w+x0],values[z1*w+x1],x-x0),z-z0)

func ground(at: Vector2) -> float:
	return _surface(at,data.ground)

func _gap(point: Vector2,s: Array) -> float:
	var a := Vector2(s[0],s[1])
	var b := Vector2(s[2],s[3])
	if a.is_equal_approx(b): return point.distance_to(a)
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point,a,b))

func _blocked(from: Vector2,to: Vector2,height: float, padding := .32, ignore := "", escape := true) -> bool:
	if is_instance_valid(build) and build.blocking(from,to,height,padding,escape): return true
	var key := Vector2i(floori(to.x/5.0),floori(to.y/5.0))
	for s in buckets.get(key,[]):
		var id: String = "" if s[6]==null else str(s[6])
		if height>=float(s[5]) or id!="" and (id==ignore or int(resources[id].hp)<=0): continue
		var gap := _gap(to,s)
		if gap<float(s[4])+padding and (not escape or gap<=_gap(from,s)+.0001):
			return true
	return false

func _line_clear(to: Vector2,id: String) -> bool:
	for i in range(1,11):
		var at := position_xz.lerp(to,float(i)/10.0)
		if _blocked(at,at,air,.04,id,false): return false
	return true

func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_set_play_focus(false)
	elif what==NOTIFICATION_APPLICATION_FOCUS_IN:
		_set_play_focus(true)

func _set_play_focus(focused: bool) -> void:
	if play_focused==focused: return
	play_focused=focused
	if not focused:
		pace=Vector2.ZERO
		cancel_melee_input()
		if is_instance_valid(build_wheel): build_wheel.close_wheel(false,false)
	if is_instance_valid(crew): crew.set_local_focus(focused)
	if is_instance_valid(siege_audio): siege_audio.set_focused(focused)

func _offer_level_reward() -> bool:
	if not experience or experience.pending == 0 or not experience.overlay or siege.phase in ["lose","win"]: return false
	experience.overlay.present()
	return true

func _physics_process(dt: float) -> void:
	if not updating or not play_focused: return
	if _offer_level_reward(): return
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	if crew.local_player: crew.sample_local_input()
	var picking_plan:bool=is_instance_valid(build_wheel) and build_wheel.opened
	if picking_plan: keys=Vector2.ZERO
	elif tactical_siege(): _tactical_aim()
	tick(dt,keys if tactical_siege() else keys.rotated(-yaw),Input.is_physical_key_pressed(KEY_SHIFT))
	_update_view(dt)
	if not picking_plan: build.preview()
	_update_hud()
	# Finish the damage pass first, even if a single hit earns several levels.
	_offer_level_reward()

func tick(dt: float, input: Vector2, run := false) -> void:
	now += dt
	_update_rescue()
	if hp<=0:
		input=Vector2.ZERO
		pace=Vector2.ZERO
	if arcade_horde and siege.phase in ["lose","win"]: return
	var old := position_xz
	var magnitude := input.length()
	var steps := ceili(dt/.025)
	var slice := dt/float(maxi(1,steps))
	for i in steps:
		if is_instance_valid(watchtower) and watchtower.climb_step(slice): continue
		var old_ground := ground(position_xz)
		var before := old_ground+air
		var grounded: bool= air<=.0001 or (floor_id!="" and build.records.has(floor_id) and build.records[floor_id].hp>0)
		if grounded and jump_buffer>0 and now<=jump_buffer:
			jump_buffer = 0
			lift_velocity = 8.6
			grounded=false
			floor_id=""
		var speed := (8.7 if run else 6.1)*float(rune_hammer.speed())*(1.0-.28*_surface(position_xz,data.wet) if grounded and floor_id=="" else 1.0)
		if engineering: speed*=float(engineering.lab.hero_speed)
		var aim := input.limit_length(1.0)*speed*(float(arcade_horde.SPEED) if arcade_horde else 1.0)
		var alignment := input.dot(pace)/maxf(.001,magnitude*pace.length())
		var accelerate := run and alignment>.86 and pace.length()>3.4 and pace.length()<aim.length()-.25
		var rate := (9.5 if magnitude>.01 else 2.4) if not grounded else (14.0 if accelerate else 44.0) if magnitude>.01 else 68.0
		pace = pace.lerp(aim,1.0-exp(-rate*slice))
		if pace.length()<.035: pace=Vector2.ZERO
		var predicted := before
		if not grounded:
			var gravity := 22.0 if lift_velocity>0 else 29.0
			predicted=build.storeys.ceiling(position_xz,before,before+lift_velocity*slice-.5*gravity*slice*slice)
			lift_velocity=0.0 if predicted==before and lift_velocity>0 else lift_velocity-gravity*slice
		var move_height := maxf(0,predicted-old_ground)
		var want := (position_xz+pace*slice).clamp(Vector2.ONE*-float(data.meta.limit),Vector2.ONE*float(data.meta.limit))
		if floor_id=="" and before>predicted and _blocked(position_xz,position_xz,move_height,.32,"",false) and not _blocked(position_xz,position_xz,air,.32,"",false):
			predicted=before
			move_height=air
			lift_velocity=0
		if not _blocked(position_xz,want,move_height):
			position_xz=want
		else:
			var x := Vector2(want.x,position_xz.y)
			var z := Vector2(position_xz.x,want.y)
			if not _blocked(position_xz,x,move_height): position_xz=x
			elif not _blocked(position_xz,z,move_height): position_xz=z
		var local_ground := ground(position_xz)
		var landing: Array=build.storeys.contact(position_xz,before,predicted,grounded,floor_id)
		if landing[0]=="" and is_instance_valid(watchtower):
			var perch: Array=watchtower.platform(position_xz,before,predicted,floor_id)
			if not perch.is_empty(): landing=perch
		var prior_floor := floor_id
		floor_id=landing[0]
		if floor_id!="":
			air=maxf(0,float(landing[1])-local_ground)
			lift_velocity=0
		elif grounded and prior_floor=="" or predicted<=local_ground:
			air=0
			lift_velocity=0
		else:
			air=predicted-local_ground
	if contact_at>=0 and now>=contact_at:
		contact_at = -1
		_impact()
	if hp<=0 or build.selected!="" or (is_instance_valid(build_wheel) and build_wheel.opened):
		cancel_melee_input()
	elif melee_queued or melee_held:
		_try_melee()
	var travel := position_xz-old
	hero_motion.movement(travel,dt,now)
	stride_speed = lerpf(stride_speed,travel.length()/maxf(dt,.001),1.0-exp(-22.0*dt))
	if travel.length()>.00025:
		if air<=.02 or floor_id!="":
			stride = fposmod(stride+travel.length()/_step_length(),1.0)
		stride_vector = stride_vector.lerp(travel.normalized(),1.0-exp(-26.0*dt))
	for i in steps:
		if is_instance_valid(guarded_treasure): guarded_treasure.tick(slice)
		if is_instance_valid(day_cycle): day_cycle.tick(slice)
		if arcade_horde: arcade_horde.tick()
		siege.tick(slice)
		if crew.local_player: crew.tick(slice)
		contacts.solve(self)
		rune_hammer.tick(slice)
	if arcade_horde: arcade_horde.collect()
	if is_instance_valid(raid_forest): raid_forest.renew()
	field_stones.tick(dt)
	progress.tick(dt)
	_update_effects(dt)
	siege_audio.tick(dt)
	if arcade_horde: arcade_horde.compact_log()
	if is_instance_valid(watchtower): watchtower.tick(dt)

func jump() -> void:
	if hp>0: jump_buffer = now+.17

# Melee requires reach, same elevation band and clear line at contact.
func hero_melee_reachable(at: Vector2, reach: float) -> bool:
	if creator or hp<=0 or siege.phase!="wave" or at.distance_squared_to(position_xz)>reach*reach:
		return false
	var y := ground(position_xz)+air
	if absf(y-ground(at))>.85: return false
	return siege.projectile_clear(Vector3(at.x,ground(at)+.58,at.y),Vector3(position_xz.x,y+.56,position_xz.y),"",floor_id)

func hurt_hero(amount: int, source: String, impact_from := Vector2.INF, impact_style := &"", local_guard := false) -> bool:
	if amount<=0 or hp<=0 or now<recover_at or creator or (siege.phase!="wave" and not (local_guard and siege.phase=="prep")): return false
	amount=siege.incoming_damage(source,"host",amount)
	if amount==0: return true
	var before:=hp
	hp=maxi(0,hp-amount)
	show_damage(&"Viking/host",Vector3(position_xz.x,ground(position_xz)+air+1.79,position_xz.y),before-hp,
		DamageType.CRUSH if impact_style==&"overhead" else DamageType.INCOMING)
	hit_at=now
	field_stones.windup.clear()
	events.append({"kind":"heroHit","source":source,"hp":hp})
	if impact_from.is_finite(): _enemy_contact(impact_from,impact_style,amount,source)
	if hp==0:
		cancel_melee_input()
		down_at=now
		rescue_since=-1.0
		pace=Vector2.ZERO
		jump_buffer=0.0
		contact_at=-1.0
		attack_at=-1.0
		last_attack=-10.0
		hero_motion.cancel_strike()
		rune_hammer.thunder_end=-1.0
		build.hide_selection()
		events.append({"kind":"heroDown","source":source})
		_say(revive_hint())
	return true

# Called only by an accepted, line-tested blow, after HP is committed.
# Projectile, dive, poison and generic scripted damage keep their own cues.
func _enemy_contact(from: Vector2, style: StringName, damage: int, source: String) -> void:
	var away:=from.direction_to(position_xz)
	if away.is_zero_approx(): away=Vector2.DOWN.rotated(-visual_yaw)
	var high:=1.26 if style==&"overhead" else .85 if style==&"rising" else 1.04
	# The previous contact point was inside the torso mesh from most views.
	var rim:=.50 if style==&"overhead" else .55 if style==&"rising" else .58
	var edge:=position_xz-away*rim
	var at:=Vector3(edge.x,ground(position_xz)+air+high,edge.y)
	var planted:=floor_id!="" or (air<.04 and absf(lift_velocity)<.10)
	var strength:=.46+.47*smoothstep(4.0,21.0,float(damage))
	if style==&"overhead": strength=maxf(.80,strength)
	last_enemy_contact={"kind":"heroContact","source":source,"at":at,"away":away,"timestamp":now,
		"style":style,"damage":damage,"planted":planted,"strength":strength,"fatal":hp==0}
	events.append(last_enemy_contact)
	if is_instance_valid(melee_fx): melee_fx.enemy_contact(last_enemy_contact)
	if hp>0 and hero_motion.has_method("receive_hit"):
		if hero_motion.get_method_argument_count("receive_hit")>=6:
			hero_motion.call("receive_hit",away,strength,now,planted,style==&"overhead",style)
		else:
			hero_motion.call("receive_hit",away,strength,now,planted,style==&"overhead")

const RESPAWN_SECONDS := 10.0

func revive_hint() -> String:
	if crew.local_player and rescue_since>=0.0: return "Второй игрок поднимает тебя…"
	return "Возврат к костру через %d с"%ceili(maxf(0,RESPAWN_SECONDS-(now-down_at)))

func _update_rescue() -> void:
	if hp>0 or not siege.phase in ["wave","prep"]: return
	var ally: Vector2=crew.at
	var eligible: bool = crew.local_player and crew.hp>0 and air<.24 and ground(position_xz)-ground(ally)<.45 and ground(ally)-ground(position_xz)<.45 and ally.distance_to(position_xz)<RESCUE_DISTANCE and crew._clear(ally,position_xz)
	if eligible:
		if rescue_since<0.0: rescue_since=now
		elif now-rescue_since>=RESCUE_SECONDS:
			_revive_hero(false)
			return
	else: rescue_since=-1.0
	if now-down_at>=RESPAWN_SECONDS: _revive_hero(true)

func _revive_hero(fallback: bool) -> void:
	if fallback:
		var spawn: Dictionary=data.meta.players.host
		var preferred:=Vector2(-1.5,3.25)
		var home_point:=Vector2(spawn.x,spawn.z)
		for point in [preferred,home_point,preferred+Vector2(-1,0),preferred+Vector2(1,0),preferred+Vector2(0,1)]:
			if not _blocked(point,point,0.0,.32,"",false):
				position_xz=point
				floor_id=""
				air=0.0
				break
		pace=Vector2.ZERO
	hp=55
	down_at=-1.0
	rescue_since=-1.0
	recover_at=now+1.25
	events.append({"kind":"heroRevived","method":"camp" if fallback else "companion","hp":hp})
	_say("Костёр вернул тебя в бой" if fallback else "Второй игрок поставил тебя на ноги")

func _step_length() -> float:
	return .88+1.71*clampf(stride_speed/8.5,0,1)

func _pose(dt: float) -> void:
	var action:Dictionary=hero_motion.strike_pose(now) if hp>0 and last_attack>=0 else {}
	var active:=not action.is_empty()
	var attack_mix:=float(action.get("mix",0.0))
	var strike:Array=action.get("pose",[])
	var overhead: bool=fort_test!=null and fort_test.orc_tide
	var stone: bool=not field_stones.windup.is_empty()
	visual_yaw=hero_motion.facing(yaw,overhead,hp<=0,stone,field_stones.heading() if stone else yaw,now,dt)
	actor.rotation.y=visual_yaw
	down_pose=lerpf(down_pose,1.0 if hp<=0 else 0.0,1.0-exp(-11.0*dt))
	if hp<=0: hero_motion.clear_hit()
	var hurt:Dictionary=hero_motion.received_pose(now,visual_yaw)
	# Hazards without directional melee contact keep the legacy small cue.
	var fallback:=.19*(1.0-smoothstep(0.0,.22,now-hit_at)) if hurt.is_empty() and hp>0 else 0.0
	actor.rotation.z=down_pose*1.38+fallback*(1.0-down_pose)
	var local_travel := stride_vector.rotated(visual_yaw)
	var amount := smoothstep(0,2.5,stride_speed)
	var support := .585-.05*clampf((stride_speed-4.9)/4.3,0,1)
	var length := _step_length()
	var in_flight:=floor_id=="" and (air>.003 or absf(lift_velocity)>.05)
	var takeoff:Dictionary=tide_stride.get("walk",{})
	var jump_lead:=stride
	if in_flight and not hero_motion.airborne and not takeoff.is_empty():
		jump_lead=.20 if int(takeoff.swing if takeoff.swing>=0 else takeoff.next)==0 else .70
	var jump_pose: Dictionary=hero_motion.jump_pose(in_flight,lift_velocity,air,stride_speed,jump_lead,now)
	var flight:=float(jump_pose.get("strength",0.0))
	var j: Array=jump_pose.get("v",[])
	var jump_arms:=1.0-.91*(1.0 if stone else attack_mix)
	var touchdown:=false
	var planted:=false
	# Shared ground-contact animation, without changing input or hero physics.
	# Jumps, downed poses and elevated supports retain their authored poses.
	if floor_id=="" and not in_flight and hp>0 and dt>0.0:
		if tide_stride.is_empty():
			tide_stride={"hero":true,"family":"viking","node":actor,"parts":motion_keys,
				"at":position_xz,"stun":0.0,"profile":{"tempo":.54},"march_id":0}
		tide_stride.at=position_xz
		var grounding:=TideLocomotion.apply(tide_stride,self,dt,now)
		planted=not grounding.is_empty()
		var stamp: Vector3=grounding.get("contact",Vector3.INF)
		touchdown=stamp.is_finite()
		if stamp.is_finite() and stride_speed>2.0 and is_instance_valid(siege.tide_fx):
			stamp.y=ground(Vector2(stamp.x,stamp.z))+.045
			siege.tide_fx.step(stamp,stride_vector,false)
	else:
		tide_stride.erase("walk")
	if not planted:
		for i in range(2):
			var row: Array = motion_keys.get("FootL" if i==0 else "FootR",[])
			if row.is_empty(): continue
			var part: Node3D = row[0]
			var t := fposmod(stride+i*.5,1.0)
			var half := length*support*.5
			var u := clampf((t-support)/(1.0-support),0,1)
			var step := half-length*t if t<support else (smoothstep(0,1,u)*2-1)*half
			var h := pow(sin(PI*u),1.55)*.18
			var base: Vector3 = row[1]
			var fit := maxf(.2,part.get_parent().global_transform.basis.get_scale().y)
			part.position = base + Vector3(-local_travel.x*step,h,-local_travel.y*step)*(amount*(1.0-flight)/fit)
			if not j.is_empty():
				var k:=1 if i==int(jump_pose.lead) else 4
				var lead: bool=i==int(jump_pose.lead)
				var approach:=float(jump_pose.approach)*(1.0 if lead else .32)
				part.position+=Vector3((1.0 if i==0 else -1.0)*.055*flight,lerpf(float(j[k]),.012*flight,approach),lerpf(float(j[k+1])*float(jump_pose.reach),(.18 if lead else -.045)*flight,approach))
			part.rotation = row[2]
			part.rotation.x += sin(u*TAU)*sin(u*PI)*.28*amount*(1.0-flight)+ (lerpf(float(j[3 if i==int(jump_pose.lead) else 6]),.035*flight,float(jump_pose.approach)) if not j.is_empty() else 0.0)
	if not hurt.is_empty():
		hero_motion.brace_feet(self,motion_keys,stride_speed,in_flight,planted or floor_id!="",hurt)

	# Footfall, stride and actual displacement drive all upper-body beats.
	# Poses blend over the live input; no extra waiting or altered sprint/jump.
	var weight:Dictionary=hero_motion.weight_pose(tide_stride.get("walk",{}),stride,stride_speed,flight,not in_flight and hp>0,touchdown,now,dt,1.0 if rune_hammer.equipped else .44)
	var free_hand:=float(weight.free_swing)
	var tool_hand:=float(weight.tool_swing)
	var drive:=float(weight.drive)
	var brace:float=fort_test.tide_alert*(1.0-amount)*(1.0-flight)*(0.0 if active or hp<=0 else 1.0) if fort_test and fort_test.orc_tide else 0.0
	var breath:=sin(now*4.4)*(1.0-drive)*(1.0-flight)*(1.0-attack_mix)
	var stone_wind:=0.0
	if stone: stone_wind=clampf((now-float(field_stones.windup.start))/float(field_stones.cfg.setup),0,1)
	var stone_release:=1.0-smoothstep(0,.25,now-float(field_stones.released_at))
	var release:=1.0-smoothstep(.03,.31,now-float(rune_hammer.throw_at))
	var catch_beat:=1.0-smoothstep(0,.23,now-float(rune_hammer.catch_at))
	var chest_twist:=float(strike[0]) if active else 0.0
	for key in ["HandR","HandL","BodyPivot","HeadPivot"]:
		var row:Array=motion_keys.get(key,[])
		if row.is_empty(): continue
		var part:Node3D=row[0]
		part.rotation=row[2]
		part.position=row[1]
		if key=="HandR" or key=="HandL":
			var weapon_hand:bool=key=="HandR"
			var side:=-1.0 if weapon_hand else 1.0
			var swing_counter:=tool_hand if weapon_hand else free_hand
			var gain:=1.0-attack_mix*.90
			var amplitude:=lerpf(.19,.10,float(rune_hammer.equipped)) if weapon_hand else lerpf(.20,.33,float(weight.sprint))
			part.position.z+=swing_counter*side*amplitude*gain
			part.position.y+=(.040*drive+.082*absf(swing_counter)*float(weight.sprint))*gain+breath*.007
			part.rotation.x += side*swing_counter*(.30 if weapon_hand else .51)*gain
			part.rotation.z += side*(.07*drive+float(weight.settle)*.15)
			part.rotation.x += float(weight.recoil)*(.38 if weapon_hand else -.62)
			if not j.is_empty():
				var k:=11 if weapon_hand else 8
				part.position+=Vector3(side*.06*flight,float(j[k]),float(j[k+1]))*jump_arms
				part.rotation.z+=float(j[k+2])*jump_arms
			if weapon_hand:
				if active:
					var power:=1.09 if hero_motion.heavy else 1.0
					part.position.y+=float(strike[5])*power
					part.position.z+=float(strike[6])*power
					if strike.size()>9: part.position.x+=float(strike[9])*power
					part.rotation+=Vector3(float(strike[2]),float(strike[3]),float(strike[4]))*power
				part.rotation.x+=(-1.38*smoothstep(0,.8,stone_wind))+stone_release*.94-release*1.12-brace*(.42+.07*breath)
				part.rotation.z+=catch_beat*.30+brace*.21
			else:
				part.rotation.x-=brace*.13
				if active:
					part.position.z+=float(strike[8])
					if strike.size()>10: part.position.y+=float(strike[10])
		elif key=="BodyPivot":
			part.rotation.y+=float(weight.chest_yaw)*(1.0-attack_mix*.9)+chest_twist+release*.24-catch_beat*.21
			part.rotation.y+=.36*stone_wind-.43*stone_release+brace*.19
			part.rotation.x+=float(j[7]) if not j.is_empty() else 0.0
			part.rotation.x+=float(weight.chest_pitch)*(1.0-attack_mix*.75)+brace*(.13+.036*breath)
			part.rotation.z+=float(weight.chest_roll)*(1.0-attack_mix*.75)
			part.position.x+=float(weight.chest_shift)
			part.position.y+=float(weight.chest_y)+breath*.016
			part.position.z+=float(weight.chest_reach)
			if active:
				part.rotation.x+=float(strike[1])
				part.position.y+=float(strike[7])
				if strike.size()>11: part.rotation.z+=float(strike[11])
		else:
			part.rotation.x+=float(j[14]) if not j.is_empty() else 0.0
			part.rotation.x+=float(weight.head_pitch)+breath*.017
			part.rotation.z-=float(weight.chest_roll)*.66
			# The shoulders carry the swing, but the eyes keep the target.
			if strike.size()>11: part.rotation.z-=float(strike[11])*.74
			part.rotation.y+=brace*.08*sin(now*2.5)-chest_twist*.98

		if not hurt.is_empty():
			var axis:Vector2=hurt.axis
			var recoil:=float(hurt.recoil)
			var sink:=float(hurt.compress)
			var guard:=float(hurt.guard)
			var snap:=float(hurt.snap)
			var ward:=float(hurt.ward)
			var brush:=float(hurt.brush)
			var chin:=float(hurt.chin)
			var reset:=float(hurt.reset)
			var stance:float=(1.0-smoothstep(.22,2.35,stride_speed)) if not in_flight and bool(hurt.planted) else .0
			var knee:=float(hurt.knee)*stance
			var push_up:=float(hurt.push_up)*stance
			var strength:=1.0-attack_mix*.53
			if key=="HandR" or key=="HandL":
				var armed:bool=key=="HandR"
				var side:= -1.0 if armed else 1.0
				var close_side:=.5-.50*axis.x*side
				# The close hand instinctively shields the face; the far
				# hand counterbalances. The axe stays in its own grip.
				var brace_lift:=lerpf(.20,.41,close_side)*guard*(.70 if armed else 1.0)
				var reach:float=-axis.y*guard*lerpf(.14,.32,close_side)+axis.y*snap*.15
				part.position+=Vector3((axis.x*recoil*.18+side*snap*.16),brace_lift+snap*.10,reach)*strength
				part.rotation.x+=(-guard*(.48 if armed else .78)+recoil*.21)*strength
				part.rotation.y+=axis.x*(guard*.30+snap*.13)*strength
				part.rotation.z+=(-side*guard*.37+side*snap*.32)*strength
				# Forearm wards, then sweeps away; on an uppercut it lifts
				# to the chin; on an overhead the spare palm braces the leg.
				var screen_side:float=lerpf(.32,1.0,close_side)
				part.position+=Vector3(-side*.215, .255,.153)*ward*screen_side*strength
				part.rotation+=Vector3(-.69,.06*side,-.51*side)*ward*screen_side*strength
				if not armed:
					part.position+=Vector3(.228,.16,.265)*brush*strength
					part.rotation+=Vector3(.24,-.26,.70)*brush*strength
				else:
					part.position+=Vector3(-.077,.025,-.111)*brush*strength
				part.position+=Vector3(side*.096,.235 if not armed else .166,-.072)*chin*strength
				part.rotation.x-=chin*(.46 if armed else .62)*strength
				part.position.y-=reset*.093*strength
				part.position.y-=knee*(.334 if not armed else .100)*strength
				part.position.z+=knee*(.323 if not armed else .106)*strength
				part.rotation.x+=(knee*(.51 if not armed else -.09)-push_up*.21)*strength
			elif key=="BodyPivot":
				part.position+=Vector3(axis.x*(recoil*.275+guard*.054),-sink*.175,axis.y*(recoil*.24+guard*.047))
				part.rotation.x+=axis.y*(recoil*.46+guard*.12)+sink*.10
				part.rotation.y+=axis.x*(snap*.39+guard*.14)
				part.rotation.z-=axis.x*(recoil*.52+guard*.12)
				part.position.y+=chin*.152-reset*.083-knee*.235+push_up*.082
				part.position.x+=axis.x*knee*.113
				part.position.z+=axis.y*knee*.068
				part.rotation.x+=-chin*.190+reset*.143+knee*.195-push_up*.106
				part.rotation.y+=brush*(.174 if axis.x>=0 else -.174)
			else:
				part.rotation.x+=axis.y*snap*.20-sink*.068
				part.rotation.y+=-axis.x*(snap*.25+guard*.13)
				part.rotation.z+=axis.x*snap*.26
				part.rotation.x+=-chin*.455+reset*.302+knee*.195-push_up*.176
				part.rotation.y+=brush*(.267 if axis.x>=0 else -.267)
				part.rotation.z+=brush*(.115 if axis.x>=0 else -.115)
				part.position.y+=chin*.087-knee*.060
				part.position.z+=chin*.037

	woodland_walk.apply(self,position_xz,dt,now,hp>0 and not in_flight and floor_id=="" and
		not active and not stone and (not is_instance_valid(watchtower) or watchtower.climb.is_empty()) and stone_release<.015 and release<.015 and catch_beat<.015 and hurt.is_empty() and fallback<.01)

func _melee_recovery_fx() -> void:
	if last_enemy_contact.is_empty() or now-float(last_enemy_contact.timestamp)>.78: return
	if not "recovery_stamps" in hero_motion: return
	var stamps: Array=hero_motion.recovery_stamps
	if stamps.is_empty(): return
	# A render may be snapped twice in a frame; consume actual pose stamps
	# exactly once. An air/deck brace is animated but doesn't kick up soil.
	if hp>0 and not last_enemy_contact.fatal and floor_id=="" and air<.04 and absf(lift_velocity)<.10:
		var away: Vector2=last_enemy_contact.away
		for stamp in stamps:
			var at: Vector3=stamp.at
			var foot_at:=Vector2(at.x,at.z)
			if not at.is_finite() or foot_at.distance_squared_to(position_xz)>2.25: continue
			if _surface(foot_at,data.wet)>.28 or absf(at.y-ground(foot_at))>.13: continue
			melee_fx.recovery_contact(at,away,stamp.style,stamp.phase,float(stamp.strength),now)
	stamps.clear()

func _update_view(dt: float,snap := false) -> void:
	actor.position = Vector3(position_xz.x,ground(position_xz)+air,position_xz.y)
	_pose(dt)
	if is_instance_valid(watchtower): watchtower.decorate_climb()
	if is_instance_valid(melee_fx):
		_melee_recovery_fx()
		melee_fx.draw_tick(now,actor.position,hero_motion,cam)
	rune_hammer.pose()
	field_stones.pose()
	if tactical_siege():
		cam.projection=Camera3D.PROJECTION_ORTHOGONAL
		var blend:=1.0 if snap else 1.0-exp(-4.2*dt)
		var follow:=position_xz if arcade_horde else position_xz.limit_length(19.0)*.17
		var focus:=Vector3(follow.x,ground(follow) if arcade_horde else 0.0,follow.y+(0.0 if arcade_horde else 2.0))
		var size: float=arcade_horde.overview if arcade_horde else fort_test.overview
		cam.size=lerpf(cam.size,size,blend)
		var angle:=Vector3(0,26,21) if arcade_horde else Vector3(0,48,18)
		var desired:=focus+angle
		cam.position=cam.position.lerp(desired,blend)
		cam.look_at(cam.position-angle,Vector3.UP)
		if is_instance_valid(damage_type): damage_type.draw_at(now,cam)
		return
	if arcade_horde: cam.projection=Camera3D.PROJECTION_PERSPECTIVE
	var spread: Vector2=crew.at-position_xz if crew.local_player else Vector2.ZERO
	var smoothing:=1.0 if snap else 1.0-exp(-6.0*dt)
	local_framing=local_framing.lerp((spread*.48).limit_length(5.2),smoothing)
	local_zoom=lerpf(local_zoom,clampf((spread.length()-2.5)*.51,0.0,5.3),smoothing)
	var view_distance:=distance+local_zoom
	var boom := Basis(Vector3.UP,yaw)*Vector3(0,sin(pitch)*view_distance,cos(pitch)*view_distance)
	var target := Vector3(actor.position.x+local_framing.x,ground(position_xz)+1.2+air*(1.0 if floor_id!="" or air>1.92 else .32),actor.position.z+local_framing.y)
	# Keep the central placement ray above the helmet when a tree shortens the boom.
	if arcade_horde: target.y+=1.15
	var wanted := target+boom
	for i in range(1,15):
		var t := float(i)/14.0
		var pt := target.lerp(wanted,t)
		var xz := Vector2(pt.x,pt.z)
		if pt.y<ground(xz)+.28 or _blocked(xz,xz,pt.y-ground(xz),.14,"",false):
			wanted = target.lerp(wanted,maxf(.19,t-.10))
			break
	cam.position = wanted if snap else cam.position.lerp(wanted,1-exp(-16.0*dt))
	cam.look_at(target,Vector3.UP)
	if is_instance_valid(damage_type): damage_type.draw_at(now,cam)

func tactical_siege() -> bool:
	return (is_instance_valid(arcade_horde) and arcade_horde.top_view) or (is_instance_valid(fort_test) and fort_test.orc_tide)

func aim_pixel() -> Vector2:
	return get_viewport().get_mouse_position() if tactical_siege() else get_viewport().get_visible_rect().size*.5

func _tactical_aim(point := Vector2.INF) -> void:
	var pixel:=aim_pixel() if not point.is_finite() else point
	var from:=cam.project_ray_origin(pixel)
	var ray:=cam.project_ray_normal(pixel)
	var at:=Vector2(from.x,from.z)
	for i in range(3):
		var q:=from+ray*((ground(at)-from.y)/ray.y)
		at=Vector2(q.x,q.z)
	var delta:=at-position_xz
	if delta.length_squared()>.12: yaw=-atan2(delta.x,-delta.y)

func pick() -> String:
	var pointer := cam.project_ray_origin(aim_pixel())
	var ray := cam.project_ray_normal(aim_pixel())
	var best := INF
	var id := ""
	for row in resources.values():
		if row.hp<=0: continue
		var xz := Vector2(row.x,row.z)
		if xz.distance_to(position_xz)>3.25: continue
		var center := Vector3(row.x,ground(xz)+(1.10 if row.type=="tree" else .45),row.z)
		var to: Vector3 = center-pointer
		var along := to.dot(ray)
		if along<=0: continue
		var gap := (to-ray*along).length()
		var forward := Vector2(0,-1).rotated(-yaw).dot((xz-position_xz).normalized())
		var score := gap if gap<.78 else 2.0+1.3*(1.0-forward)+xz.distance_to(position_xz)*.12 if forward>.58 else INF
		if score<best and _line_clear(xz,row.id):
			best=score
			id=row.id
	return id

func cancel_melee_input() -> void:
	melee_held=false
	melee_queued=false

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
		melee_held=false

func _try_melee() -> void:
	if now<attack_at or now<hero_motion.strike_end or contact_at>=0: return
	if tactical_siege(): _tactical_aim()
	if attack(pick()): melee_queued=false

func attack(id: String) -> bool:
	if is_instance_valid(watchtower) and not watchtower.climb.is_empty(): return false
	if hp<=0: return false
	if now<attack_at or not rune_hammer.flight.is_empty() or not field_stones.windup.is_empty(): return false
	var row: Dictionary = {} if arcade_horde else resources.get(id,{})
	target_id = ""
	if not row.is_empty() and row.hp>0:
		var to := Vector2(row.x,row.z)
		if position_xz.distance_to(to)<=3.25 and _line_clear(to,id):
			target_id=id
	last_attack=now
	if rune_hammer.equipped:
		contact_at=now+float(rune_hammer.cfg.melee.windup)
		attack_at=now+float(rune_hammer.cfg.melee.finish if melee_held or melee_queued else rune_hammer.cfg.melee.period)
	else:
		var timing:Vector2=hero_motion.axe_timing(now,target_id!="")
		# The first defense has a tightly paced tutorial. Keep its original
		# input cadence while still playing the three contact-matched poses.
		if target_id=="" and siege.phase=="wave" and siege.wave==1 and not fort_test and not creator and not arcade_horde:
			timing=Vector2(.085,.38)
		contact_at=now+float(timing.x)
		attack_at=now+float(timing.y)
	var bearing:=yaw
	if target_id!="":
		var delta:=Vector2(row.x,row.z)-position_xz
		if delta.length_squared()>.0625: bearing=atan2(-delta.x,-delta.y)
	hero_motion.swing(bearing,now,contact_at,now+float(rune_hammer.cfg.melee.finish) if rune_hammer.equipped else attack_at,rune_hammer.equipped)
	return true

func _impact() -> void:
	if rune_hammer.equipped:
		if rune_hammer.melee(hero_motion.strike_yaw)>0: return
	elif siege.axe(hero_motion.strike_yaw)>0:
		if is_instance_valid(melee_fx):
			var style:=StringName(hero_motion.get("strike_style"))
			for i in range(siege.last_axe_impacts.size()):
				var contact: Dictionary=siege.last_axe_impacts[i]
				var at_hit: Vector2=contact.at
				var floor_y:=ground(at_hit)
				melee_fx.contact(Vector3(at_hit.x,floor_y+float(contact.height),at_hit.y),
					position_xz.direction_to(at_hit),style,now,floor_y,i==0)
		return
	if is_instance_valid(guarded_treasure) and guarded_treasure.player_melee(hero_motion.strike_yaw,rune_hammer.equipped)>0: return
	var row: Dictionary = resources.get(target_id,{})
	if row.is_empty() or row.hp<=0: return
	var at := Vector2(row.x,row.z)
	if position_xz.distance_to(at)>3.25 or not _line_clear(at,row.id): return
	var before := int(row.hp)
	row.hp = before-1
	var material := "wood" if row.type=="tree" else "stone"
	var ore: bool = map_id=="frontier" and material=="stone" and not row.get("campSupply",false) and row.id!="quarry-block"
	var part := floori(float((int(row.maxHp)-int(row.hp))*4)/float(row.maxHp))-floori(float((int(row.maxHp)-before)*4)/float(row.maxHp))
	if ore: bag.stone += part
	_chips(at,material)
	last_chop = row.id
	if row.hp>0:
		_shake(row.id)
		return
	var shared: bool = row.get("campSupply",false)
	if not ore:
		var dst: Dictionary = stock if shared else bag
		dst[material] += 4
	events.append({"kind":"harvest","target":row.id,"shared":shared,"player":"host"})
	_fell(row)
	if is_instance_valid(raid_forest): raid_forest.depleted(row.id)
	if creator and siege.phase=="prep": creator.save_edit()
	_say(("Дерево" if material=="wood" else "Камень")+"  +"+str(part if ore else 4)+(" в сундук" if shared else " в сумку"))

func deposit() -> bool:
	var chest: Dictionary = data.meta.chest
	if position_xz.distance_to(Vector2(chest.x,chest.z))>4.5: return false
	if int(bag.wood)+int(bag.stone)+int(bag.shard)==0: return false
	for key in ["wood","stone","shard"]:
		stock[key]+=bag[key]
		bag[key]=0
	_say("Ресурсы в общем сундуке")
	return true

func _shake(id: String) -> void:
	if not meshes.has(id) or DisplayServer.get_name()=="headless": return
	var node: Node3D = meshes[id]
	var base := node.rotation.z
	var tween := create_tween()
	tween.tween_property(node,"rotation:z",base+.075,.065)
	tween.tween_property(node,"rotation:z",base,.21).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

func _fell(row: Dictionary, animate := true) -> void:
	var id := str(row.id)
	if animate and row.type=="tree" and is_instance_valid(raid_forest): raid_forest.fell_tree(id)
	if meshes.has(id):
		var model: Node3D = meshes[id]
		if animate and row.type=="tree" and DisplayServer.get_name()!="headless":
			var tween := create_tween()
			model.set_meta("fall_tween",tween)
			if not model.has_meta("unfallen"): model.set_meta("unfallen",model.rotation)
			tween.tween_property(model,"rotation:z",model.rotation.z+1.43,.42).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tween.tween_callback(model.hide)
		else: model.hide()
	var slot: Dictionary = data.slots.get(id,{})
	for part in slot.get("parts",[]):
		var batch: MultiMeshInstance3D = batches.get(part[0])
		if batch: batch.multimesh.set_instance_transform(part[1],Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))
	var stump: Variant = slot.get("stump")
	if stump!=null and animate:
		var batch: MultiMeshInstance3D = batches.get(stump[0])
		if batch: batch.multimesh.set_instance_transform(stump[1],_matrix(stump[2],0))

func _restore_resource(id: String) -> void:
	var model: Node3D=meshes.get(id)
	if is_instance_valid(model):
		if model.has_meta("fall_tween"):
			var tween: Tween=model.get_meta("fall_tween")
			if tween and tween.is_valid(): tween.kill()
			model.remove_meta("fall_tween")
		if model.has_meta("unfallen"): model.rotation=model.get_meta("unfallen")
		model.show()
	var slot: Dictionary=data.slots.get(id,{})
	for part in slot.get("parts",[]):
		var batch: MultiMeshInstance3D=batches.get(part[0])
		if batch: batch.multimesh.set_instance_transform(part[1],_matrix(batch_matrices[part[0]],int(part[1])*16))
	var stump: Variant=slot.get("stump")
	if stump!=null:
		var batch: MultiMeshInstance3D=batches.get(stump[0])
		if batch: batch.multimesh.set_instance_transform(stump[1],Transform3D(Basis.from_scale(Vector3.ZERO),Vector3.ZERO))

func _chips(at: Vector2,material: String) -> void:
	if DisplayServer.get_name()=="headless": return
	if not is_instance_valid(debris):
		debris=preload("res://scenes/debris_chips.gd").new()
		add_child(debris)
	debris.burst(at,position_xz,ground(at),material,random)

func _update_effects(dt: float) -> void:
	if is_instance_valid(debris): debris.advance(dt)

func clear_effects() -> void:
	if is_instance_valid(damage_type): damage_type.clear()
	if is_instance_valid(debris): debris.clear()

func _say(what: String) -> void:
	message=what
	message_until=now+2.4

func _update_hud() -> void:
	if arcade_horde:
		preview.visible=shortcuts_open
		arcade_horde.hud()
		return
	siege.refresh_breach_marker()
	if is_instance_valid(siege_hud):
		siege_hud.update_state(self)
		if is_instance_valid(day_cycle): day_cycle.prep_hud(siege_hud)
	var reward_text:String=siege.reward_readout()
	var show_reward:=reward_text!=""
	# The hidden wrapped label otherwise measures at zero available width
	# on dawn's first frame and can stretch the entire sidebar.
	if show_reward and not siege_reward.visible:
		siege_reward.size.x=maxf(readout.size.x,310.0)
	siege_reward.text=reward_text
	if siege_reward.visible!=show_reward or preview.visible!=shortcuts_open:
		siege_reward.visible=show_reward
		preview.visible=shortcuts_open
		if is_instance_valid(hud_panel): hud_panel.reset_size.call_deferred()
	if battle_forge and not battle_forge.pending.is_empty():
		prompt.text = battle_forge.placement_hint()
		return
	readout.text="Сундук  %d дерева · %d камня\nСумка  %d / %d · Камни %d/2\nЗдоровье  %d/%d · Монеты %d"%[stock.wood,stock.stone,bag.wood,bag.stone,field_stones.carried,hp,HERO_MAX_HP,int(progress.coins)]
	if creator: readout.text="Ресурсы ∞ · Костёр III · Камни %d/2\n"%field_stones.carried+creator.label()
	if crew.local_player:
		readout.text+="\nИгрок 2  %d/%d"%[crew.hp,crew.MAX_HP]
		readout.text+=build.crew_service_hint() if crew.hp>0 else " · Подойди, чтобы поднять"
	if is_instance_valid(storm_status) and storm_status.is_inside_tree():
		var hammer: Node3D=rune_hammer
		var charge_ready: bool=hammer.rune and hammer.charge>=int(hammer.cfg.thunder.max)
		var can_activate: bool=charge_ready and hammer.equipped and siege.phase=="wave" and hammer.flight.is_empty() and build.selected=="" and hp>0
		storm_status.visible=hammer.made
		if charge_ready and not hammer.empowered() and hammer.flight.is_empty():
			storm_status.text="Гром готов  ·  H" if can_activate else "Гром готов  ·  "+("5 — взять молот" if not hammer.equipped else "во время осады" if siege.phase!="wave" else "выйди из стройки" if build.selected!="" else "после подъёма")
		else: storm_status.text=hammer.status()
		storm_status.add_theme_color_override("font_color",Color("#94ecff") if can_activate or hammer.empowered() else Color("#ddd0c2"))
	storm_meter.visible=rune_hammer.rune
	storm_meter.value=clampf(float(rune_hammer.thunder_end-now)/maxf(.01,float(rune_hammer.cfg.thunder.seconds))*100.0,0,100) if rune_hammer.empowered() else 100.0*float(rune_hammer.charge)/maxf(1.0,float(rune_hammer.cfg.thunder.max))
	if hp<=0:
		prompt.text=revive_hint()
		return
	if build.selected!="":
		var build_near: String=build.blueprint_hint(position_xz)
		var kind: String = build.selected
		var tip: String = build.last_hint if build.last_hint!="" else ("ЛКМ — построить" if creator else "ЛКМ — чертёж · ПКМ — выход")
		if build.storeys.KITS.has(kind):
			var quote: Array=build.storeys.KITS[kind]
			prompt.text="%s  ·  этаж %d (V)  ·  %d дерева / %d камня  ·  R поворот  ·  %s"%[quote[3],build.storeys.story,quote[1],quote[2],tip]
			if build_near!="": prompt.text+="\n"+build_near+" · Shift+F из сундука"
			if now<message_until: prompt.text=message+"   |   "+prompt.text
			return
		var bill: String=build.blueprint_bill_label(build.blueprint_bill(kind))
		var title:String=watchtower.name_for(build.storeys.story)+" (V высота)" if kind=="watchtower" else build.NAMES[kind]
		prompt.text="%s  ·  %s  ·  R поворот  ·  %s"%[title,bill,tip]
		if build.traps.has(kind): prompt.text+="  ·  На землю"
		if build.mounts.RIGS.has(kind): prompt.text+="  ·  M %s"%("Помост %d"%build.storeys.story if build.mounts.enabled else "Земля")
		if creator: prompt.text="%s  ·  Комплекты ∞  ·  R поворот  ·  %s"%[title,tip]
		if build_near!="": prompt.text+="\n"+build_near+" · Shift+F из сундука"
		if now<message_until: prompt.text=message+("\n" if kind=="watchtower" else "   |   ")+prompt.text
		return
	var id := pick()
	var blueprint: String=build.blueprint_hint(position_xz)
	var treasure_hint: String=guarded_treasure.hint(position_xz) if is_instance_valid(guarded_treasure) else ""
	var watch_hint: String=watchtower.hint() if is_instance_valid(watchtower) else ""
	var stone: Dictionary=siege.roller.nearby()
	var pickup: Dictionary=field_stones.near()
	var repair: String=build.repair_hint()
	if now<message_until:
		prompt.text=message
	elif blueprint!="":
		prompt.text=blueprint+" · Shift+F из сундука"
	elif treasure_hint!="":
		prompt.text=treasure_hint
	elif watch_hint!="":
		prompt.text=watch_hint
	elif repair.begins_with("J · Закрыть пролом"):
		prompt.text=repair
	elif not stone.is_empty():
		prompt.text=siege.roller.hint(stone)
	elif not pickup.is_empty():
		prompt.text=field_stones.hint(pickup)
	elif id!="":
		var row: Dictionary = resources[id]
		prompt.text = "ЛКМ  ·  %s  (%d / %d)" % ["Срубить ель" if row.type=="tree" else "Добыть камень",row.hp,row.maxHp]
	elif not build._serviceable("bolt").is_empty():
		var service: Dictionary=build._serviceable("bolt")
		prompt.text = "T  ·  Зарядить: %s (%d с собой)  ·  J починить"%[build.NAMES[service.type],int(build.items.bolts if service.type=="turret" else build.items.slingstones)]
		var upgrade_hint: String=build.upgrades.label(service)
		if upgrade_hint!="": prompt.text+="\n"+upgrade_hint
	elif repair!="":
		prompt.text=repair
		if build.nearest_fence()!="": prompt.text+="   ·   G — усилить забор"
	elif build.nearest_fence()!="":
		prompt.text = "G  ·  Усилить забор камнем"
	elif progress.camp_hint()!="":
		prompt.text=progress.camp_hint()
	elif not siege.prep_breach().is_empty():
		prompt.text="Подойди к метке пролома, чтобы восстановить стену (J)"
	else:
		prompt.text = ""

func _unhandled_input(event: InputEvent) -> void:
	if not updating or not play_focused: return
	if battle_forge and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_F4:
		get_viewport().set_input_as_handled()
		battle_forge.open()
		return
	if arcade_horde and _arcade_input(event): return
	if hp<=0 and not event is InputEventMouseMotion:
		if not (event is InputEventKey and event.physical_keycode in [KEY_ESCAPE,KEY_BACKSPACE,KEY_F2,KEY_F5,KEY_PERIOD,KEY_SLASH]): return
	if event is InputEventKey and event.pressed and not event.echo:
		if creator and event.ctrl_pressed and event.physical_keycode in [KEY_Z,KEY_Y]:
			creator.history(event.shift_pressed or event.physical_keycode==KEY_Y)
			return
		match event.physical_keycode:
			KEY_F1:
				shortcuts_open=not shortcuts_open
				_update_hud()
			KEY_F5: siege_audio.toggle()
			KEY_F2:
				if not creator:
					crew.set_local(not crew.local_player)
					_say("Игрок 2 · стрелки и точка или стик и A · помощь / или X" if crew.local_player else "Второй игрок отключён")
			KEY_PERIOD:
				crew.local_key(true)
			KEY_SLASH:
				crew.local_key(false)
			KEY_TAB:
				if creator: creator.cycle()
			KEY_BACKSPACE:
				if creator and siege.phase=="wave": creator.finish("stopped")
				elif fort_test: restart_fort.emit(event.ctrl_pressed)
			KEY_O:
				if fort_test and not fort_test.gate(): _say("Подойди к воротам")
			KEY_ENTER:
				if is_instance_valid(day_cycle): day_cycle.request_raid()
				else: siege.begin()
			KEY_Q:
				if siege.phase=="wave" and not siege.first_shot and siege.first_rig!="" and not siege.manual():
					_say("Залп: подойди к баллисте и дождись цели")
			KEY_SPACE: jump()
			KEY_1:
				build.hide_selection()
				rune_hammer.choose(false)
			KEY_5:
				build.hide_selection()
				rune_hammer.choose(true)
			KEY_P: progress.buy_camp()
			KEY_U: rune_hammer.engrave()
			KEY_C:
				if tactical_siege() and DisplayServer.get_name()!="headless": _tactical_aim()
				if field_stones.windup.is_empty(): rune_hammer.throw_key()
			KEY_2: build.choose("fence")
			KEY_3: build.choose("wall")
			KEY_4: build.choose("turret")
			KEY_6: build.choose("frame")
			KEY_7: build.choose("edge_wall")
			KEY_8: build.choose("deck")
			KEY_9: build.choose("stairs")
			KEY_F6: build.choose("catapult")
			KEY_F7: build.choose("cannon")
			KEY_F8: build.choose("spikes")
			KEY_F9: build.choose("gustplate")
			KEY_F10: build.choose("rollstone")
			KEY_F11: build.choose("stoneBasket")
			KEY_N: field_stones.take()
			KEY_I: field_stones.refill()
			KEY_Y:
				if not field_stones.begin(build.aim_point()):
					_say("Сначала подними камень (N)" if field_stones.carried<=0 else "Для броска встань на землю и прицелься")

			KEY_L:
				if siege.roller.nearby().is_empty(): _say("Подойди к рычагу валуна")
				else: siege.roller.pull()
			KEY_M:
				build.mounts.enabled=not build.mounts.enabled
				build.last_grid=""
				_say("Орудия: на помост (V — этаж)" if build.mounts.enabled else "Орудия: на землю")
			KEY_V:
				build.storeys.story=3-build.storeys.story
				build.last_grid=""
				_say("Стройка: этаж %d"%build.storeys.story)
			KEY_R: build.rotate_piece()
			KEY_G: _creator_action(func(): return build.fortify(build.nearest_fence()))
			KEY_T:
				if build.bolts_action() and creator and siege.phase=="prep": creator.save_edit()
			KEY_H: rune_hammer.activate()
			KEY_DELETE:
				build.cancel_near_blueprint(position_xz)
			KEY_J:
				if build.repair_action() and creator and siege.phase=="prep": creator.save_edit()
			KEY_Z: _creator_action(func(): return build.upgrades.buy("power"))
			KEY_X: _creator_action(func(): return build.upgrades.buy("control"))
			KEY_F:
				if event.shift_pressed:
					if not build.blueprint_action(position_xz,stock): _say("Подойди к чертежу")
				elif not build.blueprint_action(position_xz,bag):
					if is_instance_valid(guarded_treasure) and guarded_treasure.interact(): return
					if is_instance_valid(watchtower) and watchtower.use_ladder(): return
					if not deposit(): _say("Подойди к чертежу или сундуку с ресурсами")
			KEY_ESCAPE:
				if build.selected!="": build.hide_selection()
				else: return_to_menu.emit()
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				if confirm_build_selection(): return
				melee_held=true
				if now<hero_motion.strike_end: melee_queued=true
				else: _try_melee()
			MOUSE_BUTTON_RIGHT:
				if build.selected!="": build.hide_selection()
			MOUSE_BUTTON_WHEEL_UP:
				if tactical_siege(): fort_test.overview=maxf(25.0,fort_test.overview-2.8)
				else: distance=maxf(4.5,distance-.65)
			MOUSE_BUTTON_WHEEL_DOWN:
				if tactical_siege(): fort_test.overview=minf(66.0,fort_test.overview+2.8)
				else: distance=minf(11.0,distance+.65)
	if event is InputEventMouseMotion and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		yaw-=event.relative.x*.003
		pitch=clampf(pitch+event.relative.y*.0028,.12,1.15)


func _arcade_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_BACKSPACE:
			restart_fort.emit(false)
			return true
		if event.physical_keycode in [KEY_ESCAPE,KEY_F1,KEY_F2,KEY_F5,KEY_PERIOD,KEY_SLASH]: return false
		if hp<=0 or siege.phase in ["lose","win"]: return true
		match event.physical_keycode:
			KEY_1: build.hide_selection()
			KEY_2: build.choose("fence")
			KEY_3: build.choose("wall")
			KEY_4: battle_forge.select_arcade_rig("turret")
			KEY_6: battle_forge.select_arcade_rig("catapult")
			KEY_7: battle_forge.select_arcade_rig("cannon")
			KEY_R: build.rotate_piece()
			KEY_SPACE: jump()
			KEY_J: build.repair_action()
			KEY_Z: arcade_horde.upgrade("power")
			KEY_X: arcade_horde.upgrade("control")
		return true
	if event is InputEventMouseButton and event.pressed:
		if siege.phase in ["lose","win"]: return true
		if not arcade_horde.top_view: return false
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			arcade_horde.overview=clampf(float(arcade_horde.overview)+(2.8 if event.button_index==MOUSE_BUTTON_WHEEL_DOWN else -2.8),22.0,53.0)
			return true
	return false


func _creator_action(action: Callable) -> void:
	var snapshot: Dictionary=creator.snapshot() if creator and siege.phase=="prep" else {}
	if action.call() and not snapshot.is_empty(): creator.record(snapshot)

func confirm_build_selection() -> bool:
	if battle_forge and not battle_forge.pending.is_empty():
		return battle_forge.place(build.aim_point(), build.rotation_index)
	if build.selected=="": return false
	if creator and siege.phase=="prep":
		var snapshot: Dictionary=creator.snapshot()
		var seq: int=build.sequence
		build.confirm()
		if build.sequence!=seq: creator.record(snapshot)
		return true
	return build.confirm()
