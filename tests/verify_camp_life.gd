extends SceneTree
# godot --headless --path . --script res://tests/verify_camp_life.gd
# With a native graphical driver, -- --capture-camp records frames.
const HOST := preload("res://scenes/fort.tscn")
const LIFE := preload("res://scenes/camp_life.gd")
var failures: Array[String]=[]

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,reason:String)->void:
	if not ok:
		failures.append(reason)
		printerr(reason)

func test_fire(g:Node3D,map:String)->void:
	var life: Node3D=g.camp_life
	check(is_instance_valid(life.old_fire) and not life.old_fire.visible,map+" baked block still visible")
	check(is_instance_valid(life.fire) and life.fire.visible and life.fire.mesh.get_surface_count()==1,map+" no flame mesh")
	if not is_instance_valid(life.fire) or not is_instance_valid(life.glow): return
	check(life.fire.mesh.surface_get_array_len(0)==402,map+" wrong flame/spark budget")
	check(life.get_child_count()==2 and not life.glow.shadow_enabled,map+" extra hearth geometry or shadow pass")
	var bed: Node3D = life.old_fire.get_parent_node_3d()
	check(bed.visible,map+" existing logs/bed hidden")
	var stones := bed.get_node_or_null("RunestoneCircle") as MeshInstance3D
	var smoke := life.fire.get_node_or_null("Plume") as MeshInstance3D
	check(stones and smoke,map+" missing masonry or plume")
	if not stones or not smoke: return
	for part: MeshInstance3D in [stones,smoke]:
		check(part.mesh.get_surface_count()==1 and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			map+" extra hearth pass for "+part.name)
	check(stones.mesh.surface_get_array_len(0)<=4800 and smoke.mesh.surface_get_array_len(0)<=54,map+" hearth detail budget")
	life.set_process(false)
	# Sample the range after Frontier has applied its ambient light.
	life._process(0.0)
	var world: Environment = g.get_world_3d().environment
	var expected_range := lerpf(3.9,6.1,LIFE.ATMOSPHERE.night_weight(world))
	check(is_equal_approx(life.glow.omni_range,expected_range),
		"%s hearth radius %.3f, expected %.3f" % [map,life.glow.omni_range,expected_range])
	print("HEARTH ",map," ambient=",world.ambient_light_energy," range=",life.glow.omni_range)
	var min_light:float=life.glow.light_energy
	var max_light:float=min_light
	var source_fire:int=g.siege.fire
	for i in 12:
		life._process(.053)
		min_light=minf(min_light,life.glow.light_energy)
		max_light=maxf(max_light,life.glow.light_energy)
	check(max_light-min_light>.078 and is_equal_approx(float(life.ember_material.get_shader_parameter("fire_clock")),float(life.clock)) and g.siege.fire==source_fire,map+" missing flicker or visual changed camp HP")
	g.hearth_call.charge=.5
	life._process(.05)
	check(stones.material_override.get_shader_parameter("charge")==.5,map+" rune charge missing")
	g.hearth_call.charge=0.0
	life.absorb()
	life._process(.05)
	for part: MeshInstance3D in [stones,smoke]:
		check(part.material_override.get_shader_parameter("absorption")>.7,map+" missing XP pulse on "+part.name)
	g.siege.fire=0
	for i in 45: life._process(1.0/60)
	check(not life.fire.visible and not life.glow.visible,map+" empty hearth still burns")
	check(not smoke.is_visible_in_tree() and stones.is_visible_in_tree() and stones.material_override.get_shader_parameter("vitality")<.033,
		map+" extinguished hearth must retain cold masonry only")
	g.siege.fire=source_fire
	for i in 45: life._process(1.0/60)
	check(life.fire.visible and life.glow.visible,map+" hearth didn't recover")

func test_spruce(g:Node3D,map:String)->void:
	var standing:=0
	var batches:=0
	var rendered_slots:=0
	var stand_case:Dictionary={}
	for id in g.resources:
		var row: Dictionary=g.resources[id]
		var node:Node3D=g.meshes.get(id)
		if row.type!="tree" or not is_instance_valid(node): continue
		var active:=false
		for tree in node.find_children("*","MeshInstance3D",true,false):
			if tree.has_meta("spruce_wind"): active=true
		if active:
			standing+=1
			if stand_case.is_empty():
				var p:=Vector2(row.x,row.z)
				if g._blocked(p,p,0.0,.2,"",false): stand_case=row
	var mixed_cases:=0
	var authored_bark:=0
	for batch in g.batches.values():
		if not batch.has_meta("spruce_wind_parts"): continue
		batches+=1
		rendered_slots+=int(batch.get_meta("spruce_wind_parts"))
		check(batch.material_override.shader==LIFE.TREE_SHADER,map+" wind shader missing for painted batch")
		var mesh:Mesh=batch.multimesh.mesh
		if not batch.multimesh.use_colors and bool(mesh.surface_get_format(0)&Mesh.ARRAY_FORMAT_COLOR):
			authored_bark+=1
			check(batch.material_override.get_shader_parameter("vertex_tint")==true,map+" bark lost authored vertex colours without instance tint")
		if int(batch.get_meta("spruce_wind_parts"))<batch.multimesh.instance_count:
			mixed_cases+=1
			if DisplayServer.get_name()!="headless":
				var has_static:=false
				for i in batch.multimesh.instance_count:
					if batch.multimesh.get_instance_custom_data(i).a<.2:
						has_static=true
						break
				check(has_static,map+" non-resource objects received spruce deformation")
	var expected_slots:=0
	var tree_batches:={}
	for slot in g.data.slots.values():
		for part in slot.parts:
			expected_slots+=1
			tree_batches[part[0]]=true
	check(standing==g.resources.size()-g.data.slots.size() and not stand_case.is_empty(),map+" foreground spruce missing wind")
	check(batches==tree_batches.size() and rendered_slots==expected_slots and authored_bark>0,map+" coverage or vertex-only bark fixtures failed")
	if not stand_case.is_empty():
		var p:=Vector2(stand_case.x,stand_case.z)
		var node: Node3D=g.meshes[stand_case.id]
		var old:=node.global_transform
		var hp:int=stand_case.hp
		stand_case.hp=0
		g._fell(stand_case,false)
		check(not node.visible and not g._blocked(p,p,0.0,.2,"",false) and old.is_equal_approx(node.global_transform),map+" shader moved the local trunk or broke harvest collision")
		stand_case.hp=hp
		g._restore_resource(stand_case.id)
		check(node.visible and g._blocked(p,p,0.0,.2,"",false),map+" harvested standing tree couldn't regain its visual/solid")
	for row in g.resources.values():
		var slot: Dictionary=g.data.slots.get(row.id,{})
		if row.type!="tree" or slot.get("parts",[]).is_empty(): continue
		var part:Array=slot.parts[0]
		var batch: MultiMeshInstance3D=g.batches[part[0]]
		var before:=batch.multimesh.get_instance_transform(part[1])
		var custom:=batch.multimesh.get_instance_custom_data(part[1])
		var graphical:=DisplayServer.get_name()!="headless"
		if graphical: check(custom.a>.93,map+" batched foliage doesn't receive wind")
		g._fell(row,false)
		if graphical: check(batch.multimesh.get_instance_transform(part[1]).basis.get_scale().is_zero_approx(),map+" removed batched spruce rendered")
		g._restore_resource(row.id)
		if graphical:
			check(batch.multimesh.get_instance_transform(part[1]).is_equal_approx(before) and batch.multimesh.get_instance_custom_data(part[1]).is_equal_approx(custom),map+" restore destroyed geometry or persistent phase")
		break
	print("SPRUCES ",map," standing=",standing," batches=",batches," slots=",rendered_slots," mixed=",mixed_cases," vertex bark=",authored_bark)

func test_clearing(g:Node3D)->void:
	for pattern in ["Preparation approach signs*", "Road seal*", "Paired workshop*", "Stoneborn workshop*"]:
		check(not g.terrain.find_child(pattern,true,false),"obsolete camp prop "+pattern)
	for pattern in ["Shared chest lid*","Watchfort reward coffer*","Blackstump cache*","Moss Hollow","*dry cache*","Stoneborn harvest stone*"]:
		check(not g.terrain.find_child(pattern,true,false),"leftover "+pattern)
	check(not g.data.meta.has("chest"),"supply chest still active")
	var original:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/frontier-live.json"))
	for key in ["chest","workbench"]:
		var prop:Dictionary=original.meta[key]
		var point:=Vector2(prop.x,prop.z)
		check(not g._blocked(point,point,0.0,.32,"",false),"invisible obstacle at "+key)
		# A north-south wall crosses the old prop without touching the spruce at (14,12).
		var wall:Dictionary=g.build.snap("wall",point,1)
		var reason:String=g.build._placement(wall,"",false,false,true)
		check(reason.is_empty(),"former "+key+" site prevents construction: "+reason)
	var fire_wall:Dictionary=g.build.snap("wall",Vector2.ZERO,0)
	check(not g.build._placement(fire_wall,"",false,false,true).is_empty(),"hearth lost build protection")

func run()->void:
	var host: Node3D=HOST.instantiate()
	root.add_child(host)
	await process_frame
	if "--capture-camp" in OS.get_cmdline_user_args():
		await capture(host)
		return
	host._open_live()
	var map:String=host.session.map_id
	var g: Node3D=host.session
	g.updating=false
	await process_frame
	test_clearing(g)
	test_fire(g,map)
	test_spruce(g,map)
	var dir:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not dir.is_empty() and DisplayServer.get_name()!="headless":
		g.canvas.hide()
		g.cam.position=Vector3(5.0,6.6,6.5)
		g.cam.look_at(Vector3(10.5,0,11.4))
		for i in 3: await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(dir.path_join("camp-clearing.png"))==OK,"save cleared campsite")
	print("CAMP ",map," valid=",failures.is_empty())
	quit(0 if failures.is_empty() else 1)

func capture(host:Node3D)->void:
	host._open_live()
	var map:String=host.session.map_id
	var g: Node3D=host.session
	g.updating=false
	g.canvas.hide()
	var life: Node3D=g.camp_life
	life.set_process(false)
	var camera: Camera3D=g.cam
	await process_frame
	var out:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if out.is_empty(): quit(1); return
	print("CAMP capture ready ",map)
	var wind: Array[ShaderMaterial]=[]
	for part in g.terrain.find_children("*","GeometryInstance3D",true,false):
		var mat: ShaderMaterial=part.material_override as ShaderMaterial
		if mat and mat.shader==LIFE.TREE_SHADER and mat not in wind: wind.append(mat)
	var frames:=maxi(2,int(OS.get_environment("EMBERWATCH_CAMP_FRAMES")))
	var forest: Dictionary=g.resources.get("tree-0",{})
	var p:=Vector2(forest.get("x",-2.7),forest.get("z",13.0))
	var ground:float=g.ground(p)
	for shot in 2:
		if shot==0:
			camera.position=Vector3(3.12,2.4,4.1)
			camera.look_at(Vector3(-.2,.95,.16))
			camera.fov=52.0
		else:
			camera.position=Vector3(p.x+2.6,ground+1.93,p.y-6.2)
			camera.look_at(Vector3(p.x,ground+2.58,p.y))
			camera.fov=49.0
		for i in frames:
			life._process(1.0/18.0)
			for mat in wind: mat.set_shader_parameter("wind_clock",float(i)/18.0)
			await process_frame
			await RenderingServer.frame_post_draw
			var image:=root.get_texture().get_image()
			var frame: int=shot*frames+i
			image.save_png(out.path_join("camp-%03d.png"%frame))
	quit()
