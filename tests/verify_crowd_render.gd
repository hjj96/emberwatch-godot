extends SceneTree
## Post-import guard: original high-detail triangle counts, anatomical nodes,
## joint articulation, materials, actual LOD chains and bounded cosmetic FX.
func _initialize()->void:
	run.call_deferred()

var errors:Array=[]
func check(ok:bool,msg:String)->void:
	if not ok: errors.append(msg)

func run()->void:
	var cast:Node=load("res://assets/enemy-cast.glb").instantiate()
	var checked:=0
	var authored={"Moss":[43560,18],"Crest":[44416,18],"Slate":[43994,18],"RedAsh":[43994,18],"Ash":[43756,28],"CreamCrest":[43560,18]}
	for key:String in authored:
		var rig:Node=cast.find_child("Foe__runner_orc__"+key,true,false)
		if not rig:
			errors.append("missing "+key)
			continue
		var tris:=0
		var draws:=0
		var baked:int=0
		for part in ["BodyPivot","HeadPivot","HandL","HandR","FootL","FootR","EyeWhiteL","EyeWhiteR","BrowL","BrowR"]:
			var n:=rig.find_child(part+"*",true,false)
			check(n!=null and (not n is MeshInstance3D or n.mesh!=null),key+": unrendered animated "+part)
		for n:MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
			if n.mesh==null: continue
			draws+=n.mesh.get_surface_count()
			for i in n.mesh.get_surface_count():
				tris+=n.mesh.surface_get_array_index_len(i)/3
			if not String(n.name).begins_with("RigidCrowdGroup"): continue
			baked+=1
			var mat:=n.mesh.surface_get_material(0) as StandardMaterial3D
			check(mat!=null and mat.vertex_color_use_as_albedo and mat.vertex_color_is_srgb and mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED,key+": baked material")
			check(n.get_parent().name.begins_with("HeadPivot") or n.get_parent().name.begins_with("BodyPivot"),key+": batch escaped pivot")
			var scene_mesh:=ImporterMesh.from_mesh(n.mesh)
			check(scene_mesh.get_surface_lod_count(0)>0,key+": missing automatic LOD")
		check(baked==4 and draws==authored[key][1] and tris==authored[key][0],"%s: %d groups, %d surfaces, %d tris"%[key,baked,draws,tris])
		checked+=1
	cast.free()
	# Exercise the exact same pool and RNG order even with no graphics driver.
	var fx:=preload("res://scenes/debris_chips.gd").new()
	root.add_child(fx)
	var rng:=RandomNumberGenerator.new()
	var control:=RandomNumberGenerator.new()
	rng.seed=430
	control.seed=430
	for i in 50:
		for kind in ["wood","stone"]: fx.burst(Vector2(2,2),Vector2.ZERO,1.0,kind,rng)
		for p in 22:
			control.randf_range(-1.38,1.38)
			control.randf_range(1.25,4.35)
			control.randf_range(1.0,3.8)
			control.randf_range(.24,.56)
	check(rng.state==control.state,"FX changed gameplay RNG sequence")
	check(fx.get_child_count()==2 and fx.batches.wood.count==fx.CAPACITY and fx.batches.stone.count==fx.CAPACITY,"burst pool exceeded cap")
	for i in 40: fx.advance(1.0/60)
	check(fx.batches.wood.count==0 and fx.batches.stone.count==0,"expired FX not reclaimed")
	fx.burst(Vector2.ONE,Vector2.ZERO,2.0,"stone",rng)
	check(fx.batches.stone.count==11,"could not reuse pool")
	fx.clear()
	check(fx.batches.stone.mesh.visible_instance_count==0 and fx.batches.wood.mesh.visible_instance_count==0,"reset left debris")
	fx.free()
	for msg in errors: push_error(msg)
	print("CROWD RENDER QA palettes=",checked," FX pools=2 x 384, RNG equal, reset tested; ok=",errors.is_empty())
	quit(0 if errors.is_empty() else 1)
