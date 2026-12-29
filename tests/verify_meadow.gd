extends SceneTree
# godot --headless --path . --script res://tests/verify_meadow.gd
# Set EMBERWATCH_CAPTURE_DIR and use graphical Godot for the overhead game camera.
const MEADOW=preload("res://scenes/meadow.gd")
const FLOWERS=preload("res://scenes/meadow_flowers.gd")
var failed:=false

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,message:String)->void:
	if not ok:
		failed=true
		printerr(message)

func _run()->void:
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g:Node3D=fort.session
	g.updating=false
	var id:String=g.map_id
	check(g.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,id+" camera must be orthographic")
	await process_frame
	await process_frame
	var meadow:Node3D=g.terrain.get_node_or_null("Meadow")
	check(is_instance_valid(meadow),id+" missing playable meadow")
	if not meadow:
		quit(1)
		return
	var surface := g.terrain.find_child("Stoneborn*worn*earth*",true,false) as MeshInstance3D
	var material := surface.material_override as ShaderMaterial if surface else null
	var earth := material.get_shader_parameter("soil_detail") as Texture2D if material else null
	check(earth != null and earth.get_width() >= 1024, id+" missing high-resolution trail detail")
	if earth and DisplayServer.get_name()!="headless":
		check(earth.get_image().has_mipmaps(),id+" missing trail mipmaps")
	var batches:=0
	var count:=0
	var near_yard:=0
	var camp_quarters: Array[int]=[0,0,0,0]
	var hearth_violation:=0
	var wet_violation:=0
	var route_violation:=0
	var portal_violation:=0
	var height_violation:=0
	for tile:MultiMeshInstance3D in meadow.get_children():
		check(is_equal_approx(tile.visibility_range_end,53.0),id+" grass tile draw distance changed")
		batches+=1
		count+=tile.multimesh.instance_count
		check(tile.visible and tile.multimesh.mesh.surface_get_array_index_len(0)==48,id+" wrong triangle budget or tile visibility")
		check(tile.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,id+" meadow suddenly casts thousands of shadows")
	# Dummy rendering backends don't store instance transforms; check the
	# same deterministic render layout on the CPU, including the second pass.
	var file:=FileAccess.open("res://assets/meadow/"+id+"-tufts.resbin",FileAccess.READ)
	var seeds:=file.get_buffer(file.get_length()).to_float32_array()
	var placements:=MEADOW.placements(g,seeds)
	var original_inside:=0
	var inside:=0
	for i in range(0,MEADOW._base.size(),5):
		var at:=Vector2(MEADOW._base[i],MEADOW._base[i+2])
		if at.distance_to(g.camp_center)<=g.MAIN.HERO_RADIUS: original_inside+=1
	check(original_inside==2026,id+" baseline yard density")
	check(material != null and is_equal_approx(material.get_shader_parameter("hearth_radius"),6.225),id+" fire apron radius")
	var span:float=MEADOW.SPAN
	var mask:Image=(load("res://assets/meadow/"+id+"-coverage.png") as Texture2D).get_image()
	if mask.is_compressed(): mask.decompress()
	_check_stones(g,mask,span)
	for i in range(0,placements.size(),5):
		var p:=Vector2(placements[i],placements[i+2])
		var edge:=maxf(absf(p.x),absf(p.y))
		check(edge<=g.data.meta.limit,id+" grass past the map edge")
		if p.distance_to(g.camp_center)<=g.MAIN.HERO_RADIUS: inside+=1
		if p.length()<MEADOW.GRASS_START: hearth_violation+=1
		if edge<10.0:
			camp_quarters[int(p.x>0)+2*int(p.y>0)]+=1
			check(placements[i+4]<=.87,id+" tall grass in construction area")
		if edge<30.0: near_yard+=1
		if g._surface(p,g.data.wet)>.065: wet_violation+=1
		if absf(placements[i+1]-g.ground(p))>.203: height_violation+=1
		var tex:Vector2i=Vector2i((p/span+Vector2.ONE*.5)*512.0).clamp(Vector2i.ZERO,Vector2i(511,511))
		if mask.get_pixelv(tex).g<.345: route_violation+=1
		for portal in g.data.meta.portals:
			if p.distance_to(Vector2(portal.x,portal.z))<4.19: portal_violation+=1
	check(count*5==placements.size(),id+" malformed baked layout")
	check(inside==5*original_inside and count-inside==MEADOW._base.size()/5-original_inside,id+" yard grass density or spill")
	var limit:=20000
	var tile_limit:=64
	check(count<=limit and batches<=tile_limit and near_yard>1440,id+" geometry/draw budget or near-fort density")
	check(camp_quarters.min()>=12,id+" bare camp lawn "+str(camp_quarters))
	check(hearth_violation+wet_violation+route_violation+portal_violation+height_violation==0,id+" meadow overlaps a reserved surface or floats")
	print("MEADOW ",id," tufts=",count," yard=",inside," near=",near_yard," draws=",batches," tris=",count*16,
		" camp=",camp_quarters," hearth=",hearth_violation," wet=",wet_violation," paths=",route_violation," portal=",portal_violation," terrain=",height_violation)
	_check_flowers(g,MEADOW._base)
	var directory:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not directory.is_empty() and DisplayServer.get_name()!="headless":
		await _capture(g, directory, "spawn")
		g.canvas.hide()
		g.actor.hide()
		# Detail shots use the original perspective poses; the live shots use the game camera.
		g.cam.projection=Camera3D.PROJECTION_PERSPECTIVE
		for pose in [
			["yard",Vector3(0,22,10),Vector3.ZERO],
			["hearth",Vector3(3.12,2.4,4.1),Vector3(-.2,.65,.16)],
			["trail",Vector3(8,3.8,1.8),Vector3(21,.3,-1.7)],
			["crossing",Vector3(1,4,16),Vector3(0,.1,3)],
			["wildflowers",Vector3(4.5,1.9,-2.5),Vector3(7,.26,-6)]
		]:
			g.cam.position=pose[1]
			g.cam.look_at(pose[2])
			await _capture(g,directory,pose[0])
		g.cam.projection=Camera3D.PROJECTION_ORTHOGONAL
		g.actor.show()
		var mark:=Vector2(18.5,4.0)
		g.position_xz=mark
		g.yaw=-1.36
		g.pitch=.32
		g.distance=8.5
		g._update_view(.016,true)
		await _capture(g,directory,"meadow")
	fort._leave_live()
	await process_frame
	quit(1 if failed else 0)

func _check_stones(g: Node3D, mask: Image, span: float) -> void:
	const ROAD = preload("res://scenes/road_stones.gd")
	var group := g.terrain.get_node_or_null("RoadStones") as Node3D
	check(group != null,"missing volume on trails")
	if not group: return
	var points := FileAccess.get_file_as_bytes(ROAD.PATH).to_float32_array()
	var count := 0
	var apron := 0
	var roads := 0
	var misplaced := 0
	for tile: MultiMeshInstance3D in group.get_children():
		check(tile.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"individual stone shadow passes")
		check(tile.multimesh.mesh.get_aabb().size.y>.8,"flat stone mesh")
		check(tile.multimesh.mesh.surface_get_array_index_len(0)<=105,"stone triangle budget")
		count+=tile.multimesh.instance_count
	var expected:=0
	for i in range(0,points.size(),ROAD.STRIDE):
		var p := Vector2(points[i],points[i+2])
		if maxf(absf(p.x),absf(p.y))>g.data.meta.limit: continue
		expected+=1
		var zone := mask.get_pixelv(Vector2i((p/span+Vector2.ONE*.5)*Vector2(mask.get_size())))
		if p.length()<2.44 or zone.b>.031 or points[i+5]>.196: misplaced+=1
		if p.length()<MEADOW.HEARTH_RADIUS: apron+=1
		elif zone.g*9.0<=1.28: roads+=1
		else: misplaced+=1
	check(count==expected and count>1000 and count<=5000,"invalid trail instance data")
	check(apron>35 and roads>850 and misplaced==0,"stone coverage on dry trails and camp")
	print("STONES total=",count," camp=",apron," trails=",roads," misplaced=",misplaced," tiles=",group.get_child_count())

func _check_flowers(g: Node3D, placements: PackedFloat32Array) -> void:
	var flowers := g.terrain.get_node_or_null("MeadowFlowers") as Node3D
	check(flowers != null,"missing flowers and shrubs")
	if not flowers: return
	var kinds: Array[int]=[0,0,0,0]
	var quarters: Array[int]=[0,0,0,0]
	for index in FLOWERS.sites(placements,g):
		var x := placements[index*5]
		var z := placements[index*5+2]
		kinds[FLOWERS.species(index)]+=1
		quarters[int(x>0)+2*int(z>0)]+=1
	var vertices := 0
	for tile: MeshInstance3D in flowers.get_children():
		check(tile.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"flowers cast shadows")
		check(tile.mesh.get_surface_count()==1,"split flower draw")
		vertices+=maxi(tile.mesh.surface_get_array_len(0),tile.mesh.surface_get_array_index_len(0))
	check(kinds.min()>=25 and quarters.min()>=25,"missing flora "+str(kinds))
	check(flowers.get_child_count()<=64 and vertices>0 and vertices<=360000,"flower budget")
	print("FLOWERS daisies/poppies/lupines/bushes=",kinds," tiles=",flowers.get_child_count()," triangles=",vertices/3)

func _capture(g: Node3D, directory: String, shot: String) -> void:
	for i in 3: await RenderingServer.frame_post_draw
	var img: Image=root.get_texture().get_image()
	check(img.save_png(directory.path_join(g.map_id+"-"+shot+".png"))==OK, "save "+shot)
