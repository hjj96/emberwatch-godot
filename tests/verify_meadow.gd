extends SceneTree
# godot --headless --path . --script res://tests/verify_meadow.gd
# Set EMBERWATCH_CAPTURE_DIR and use graphical Godot for the same real game cameras.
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
	for id in ["compact","frontier"]:
		fort._open_live(id,"normal",true)
		var g:Node3D=fort.session
		g.updating=false
		await process_frame
		var meadow:Node3D=g.terrain.get_node_or_null("Meadow")
		check(is_instance_valid(meadow),id+" missing playable meadow")
		if not meadow: continue
		var batches:=meadow.get_child_count()
		var count:=0
		var near_yard:=0
		var yard_violation:=0
		var wet_violation:=0
		var route_violation:=0
		var portal_violation:=0
		var height_violation:=0
		for tile:MultiMeshInstance3D in meadow.get_children():
			count+=tile.multimesh.instance_count
			check(tile.visible and tile.multimesh.mesh.surface_get_array_index_len(0)==48,id+" wrong triangle budget or normal tile visibility")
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
			if edge<14.94: yard_violation+=1
			if edge<30.0: near_yard+=1
			if g._surface(p,g.data.wet)>.065: wet_violation+=1
			if absf(placements[i+1]-g.ground(p))>.203: height_violation+=1
			var tex:Vector2i=Vector2i((p/span+Vector2.ONE*.5)*512.0).clamp(Vector2i.ZERO,Vector2i(511,511))
			if mask.get_pixelv(tex).g<.345: route_violation+=1
			for portal in g.data.meta.portals:
				if p.distance_to(Vector2(portal.x,portal.z))<4.19: portal_violation+=1
		check(count*5==placements.size(),id+" malformed baked layout")
		var limit:=1570 if id=="compact" else 22913
		var tile_limit:=23 if id=="compact" else 196
		check(count<=limit and batches<=tile_limit and near_yard>720,id+" geometry/draw budget or near-fort density")
		check(yard_violation+wet_violation+route_violation+portal_violation+height_violation==0,id+" meadow overlaps a reserved surface or floats")
		print("MEADOW ",id," tufts=",count," near=",near_yard," normal draws=",batches," tris=",count*16,
			" yard=",yard_violation," wet=",wet_violation," paths=",route_violation," portal=",portal_violation," terrain=",height_violation)
		var directory:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
		if not directory.is_empty() and DisplayServer.get_name()!="headless":
			var mark:=Vector2(18.5,4.0) if id=="frontier" else Vector2(-23,-9)
			g.position_xz=mark
			g.yaw=-1.36 if id=="frontier" else -1.94
			g.pitch=.32
			g.distance=8.5
			g.canvas.hide()
			g._update_view(.016,true)
			for i in 3: await RenderingServer.frame_post_draw
			var img:Image=root.get_texture().get_image()
			if img.save_png(directory.path_join(id+"-meadow.png"))!=OK: failed=true
		fort._open_live(id,"orc_tide",true)
		g=fort.session
		g.updating=false
		await process_frame
		await process_frame
		meadow=g.terrain.get_node_or_null("Meadow")
		var visible_batches:=0
		var tactical:=meadow.get_node_or_null("TacticalMeadow") as MultiMeshInstance3D
		for part:MultiMeshInstance3D in meadow.get_children():
			visible_batches+=int(part.visible)
		check(is_instance_valid(tactical) and visible_batches==1,id+" tactical grass must be exactly one visible opaque batch")
		if tactical:
			check(tactical.multimesh.instance_count>=near_yard,id+" short-range tactical grass missing from its ground footprint")
		print("MEADOW OVERHEAD ",id," draws=",visible_batches," tufts=",tactical.multimesh.instance_count if tactical else 0)
		if not directory.is_empty() and DisplayServer.get_name()!="headless":
			g.canvas.hide()
			for i in 3: await RenderingServer.frame_post_draw
			var img:Image=root.get_texture().get_image()
			if img.save_png(directory.path_join(id+"-meadow-overhead.png"))!=OK: failed=true
		fort._leave_live()
		await process_frame
	quit(1 if failed else 0)
