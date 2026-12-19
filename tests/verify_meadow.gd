extends SceneTree
# godot --headless --path . --script tests/verify_meadow.gd
# Set EMBERWATCH_CAPTURE_DIR and use graphical Godot for real gameplay screenshots.
func _initialize()->void:
	call_deferred("_run")

func _run()->void:
	var failed:=false
	var fort:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for id in ["compact","frontier"]:
		fort._open_live(id)
		var g:Node3D=fort.session
		g.updating=false
		var meadow:Node3D=g.terrain.get_node_or_null("Meadow")
		if not meadow:
			print("FAIL ",id," missing playable meadow");failed=true;continue
		var count:=0
		var yard_violation:=0
		var wet_violation:=0
		for tile:MultiMeshInstance3D in meadow.get_children():
			count+=tile.multimesh.instance_count
		# Dummy rendering backends don't store instance transforms; check the same serialized placements used by the renderer.
		var file:=FileAccess.open("res://assets/meadow/"+id+"-tufts.resbin",FileAccess.READ)
		var placements:=file.get_buffer(file.get_length()).to_float32_array()
		for i in range(0,placements.size(),5):
			var p:=Vector2(placements[i],placements[i+2])
			if maxf(absf(p.x),absf(p.y))<13.9:yard_violation+=1
			if g._surface(p,g.data.wet)>.20:wet_violation+=1
		if count*5!=placements.size():failed=true
		print("MEADOW ",id," tufts=",count," tile batches=",meadow.get_child_count()," build yard overlaps=",yard_violation," wet overlaps=",wet_violation)
		if count<300 or yard_violation>0 or wet_violation>0: failed=true
		var directory:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
		if not directory.is_empty() and DisplayServer.get_name()!="headless":
			var mark:=Vector2(41,9) if id=="frontier" else Vector2(-23,-9)
			g.position_xz=mark
			g.yaw=1.35 if id=="frontier" else -1.94
			g.pitch=.32
			g.distance=9.4
			g._update_view(.016,true)
			g._update_hud()
			for i in 3: await RenderingServer.frame_post_draw
			var img:Image=root.get_texture().get_image()
			if img.save_png(directory.path_join(id+"-meadow.png"))!=OK:failed=true
		fort._leave_live()
		await process_frame
	quit(1 if failed else 0)
