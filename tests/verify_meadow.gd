extends SceneTree
# godot --headless --path . --script res://tests/verify_meadow.gd
# Set EMBERWATCH_CAPTURE_DIR and use graphical Godot for the third-person game camera.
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
	check(g.cam.projection==Camera3D.PROJECTION_PERSPECTIVE,id+" camera must be perspective")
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
		check(tile.visible and tile.multimesh.mesh.surface_get_array_index_len(0)==48,id+" wrong triangle budget or perspective tile visibility")
		check(tile.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,id+" meadow suddenly casts thousands of shadows")
	# Dummy rendering backends don't store instance transforms; check the
	# exact serialized placements read by the gameplay renderer.
	var file:=FileAccess.open("res://assets/meadow/"+id+"-tufts.resbin",FileAccess.READ)
	var placements:=file.get_buffer(file.get_length()).to_float32_array()
	var span:float=2.0*float(g.data.meta.limit)
	var mask:Image=(load("res://assets/meadow/"+id+"-coverage.png") as Texture2D).get_image()
	if mask.is_compressed(): mask.decompress()
	for i in range(0,placements.size(),5):
		var p:=Vector2(placements[i],placements[i+2])
		var edge:=maxf(absf(p.x),absf(p.y))
		if p.length()<5.2: hearth_violation+=1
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
	var limit:=22913
	var tile_limit:=196
	check(count<=limit and batches<=tile_limit and near_yard>720,id+" geometry/draw budget or near-fort density")
	check(camp_quarters.min()>=12,id+" bare camp lawn "+str(camp_quarters))
	check(hearth_violation+wet_violation+route_violation+portal_violation+height_violation==0,id+" meadow overlaps a reserved surface or floats")
	print("MEADOW ",id," tufts=",count," near=",near_yard," perspective draws=",batches," tris=",count*16,
		" camp=",camp_quarters," hearth=",hearth_violation," wet=",wet_violation," paths=",route_violation," portal=",portal_violation," terrain=",height_violation)
	var directory:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if not directory.is_empty() and DisplayServer.get_name()!="headless":
		await _capture(g, directory, "spawn")
		g.canvas.hide()
		g.actor.hide()
		for pose in [
			["yard",Vector3(0,22,10),Vector3.ZERO],
			["hearth",Vector3(3.12,2.4,4.1),Vector3(-.2,.65,.16)],
			["trail",Vector3(8,3.8,1.8),Vector3(21,.3,-1.7)],
			["crossing",Vector3(1,4,16),Vector3(0,.1,3)]
		]:
			g.cam.position=pose[1]
			g.cam.look_at(pose[2])
			await _capture(g,directory,pose[0])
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

func _capture(g: Node3D, directory: String, shot: String) -> void:
	for i in 3: await RenderingServer.frame_post_draw
	var img: Image=root.get_texture().get_image()
	check(img.save_png(directory.path_join(g.map_id+"-"+shot+".png"))==OK, "save "+shot)
