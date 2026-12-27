extends SceneTree
## --script res://tests/verify_orc_clans.gd [-- --individual-meshes]
## Inspect the live rigs without changing the triangle-count contract of
## the imported cast. The same head/body transform must reach both batches.
const FINISH = preload("res://scenes/frontier_finish.gd")
const CLANS = preload("res://scenes/orcs/raider_clans.gd")
const CROWDS = preload("res://scenes/horde_render.gd")
const DAMAGE = preload("res://scenes/damage_type.gd")
const FLASH = preload("res://scenes/hit_flash.gd")
const MOUNTS := {"ClanBody":"BodyPivot","ClanHead":"HeadPivot"}
var errors:=0
var maximum:=0
var graphical:=false
var batch:=false

func _initialize() -> void: _run.call_deferred()

func _check(valid:bool,what:String) -> void:
	if not valid:
		push_error(what)
		errors+=1

func _inventory(rig:Node3D) -> int:
	var total:=0
	for child:MeshInstance3D in rig.find_children("*","MeshInstance3D",true,false):
		if not child.mesh: continue
		var part:Node3D=child
		while part!=rig and part.visible: part=part.get_parent_node_3d()
		if part==rig: total+=child.mesh.get_surface_count()
	return total

func _detail(model:MeshInstance3D) -> int:
	var shape:=model.mesh as ArrayMesh
	_check(model.material_override.shader==CLANS.EQUIPMENT and shape.get_surface_count()==1,"gear surface")
	var imported:=ImporterMesh.from_mesh(shape)
	var count:=imported.get_surface_lod_count(0)
	var full:int=shape.surface_get_array_index_len(0)
	_check(count>0 and full>0,"detail levels missing")
	for i in count:
		var low:=imported.get_surface_lod_indices(0,i)
		_check(low.size()>0 and low.size()<full and low.size()%3==0,"invalid detail indices")
	var a:=shape.get_aabb()
	_check(a.is_finite() and a.size.x<2.35 and a.size.y<2.1 and a.size.z<2.1,"equipment escaped pivot")
	return full/3

func _templates() -> void:
	var src:PackedScene=load("res://assets/enemy-cast.glb")
	var cast:=src.instantiate() as Node3D
	var untouched:=src.instantiate() as Node3D
	root.add_child(cast)
	root.add_child(untouched)
	cast.hide()
	untouched.hide()
	FINISH.apply(cast)
	var meshes:={}
	var marker:Material
	var seen:=0
	for rig:Node3D in cast.find_children("Foe_*","Node3D",true,false):
		var key:=String(rig.name).trim_prefix("Foe_")
		var other:=untouched.get_node(cast.get_path_to(rig)) as Node3D
		_check(not other.has_meta("clan_height") and not other.find_child("Clan*",true,false),"edited shared cast")
		if not CLANS.LOOKS.has(key):
			_check(not rig.find_child("Clan*",true,false) and _inventory(rig)==_inventory(other),"changed "+key)
			continue
		seen+=1
		var total:=0
		_check(_inventory(rig)==_inventory(other)-2,"unexpected draw count "+key)
		for name:String in MOUNTS:
			var shell:=rig.find_child(name,true,false) as MeshInstance3D
			_check(shell!=null and shell.get_parent().name.begins_with(MOUNTS[name]),"wrong mount "+key)
			if not shell: continue
			if not marker: marker=shell.material_override
			_check(marker==shell.material_override,"materials not shared")
			total+=_detail(shell)
			meshes[shell.mesh]=true
		maximum=maxi(maximum,total)
		var parent:=rig.find_child("HeadPivot*",true,false) as Node3D
		var ornament:=parent.get_node("ClanHead") as MeshInstance3D
		var frame:=rig.global_transform.affine_inverse()*parent.global_transform
		var top:float=(frame*ornament.get_aabb()).end.y
		_check(rig.get_meta("clan_height",0.)>=top,"label under crest "+key)
		for side in ["L","R"]:
			var eye:MeshInstance3D=parent.find_child("EyeWhite"+side+"*",true,false)
			var pupil:MeshInstance3D=parent.find_child("Pupil"+side+"*",true,false)
			_check(eye.material_override.shader==CLANS.EYE and not pupil.visible,"cornea or duplicate pupil "+key)
			_check(eye.get_parent().name.begins_with("Eye"+side),"eye left socket "+key)
	_check(seen==11 and meshes.size()==seen*2 and maximum<4000,"outfit coverage or triangle budget")
	CLANS.dress(cast)
	_check(cast.find_children("Clan*","MeshInstance3D",true,false).size()==22,"outfit duplication")
	CLANS.dress(untouched)
	for detail in untouched.find_children("Clan*","MeshInstance3D",true,false):
		_check(meshes.has(detail.mesh),"rebuilt same geometry")
	cast.free()
	untouched.free()

func _mounts(b:Node3D) -> void:
	# The normal headless game skips the renderer. Exercise its real packing
	# path here too, using the original game joints and per-actor flash.
	var build:=not graphical
	if build:
		var stash:Node3D=b.cast.values()[0].get_parent_node_3d()
		while stash.get_parent()!=b: stash=stash.get_parent_node_3d()
		FINISH.apply(stash)
		b.horde_render=CROWDS.new()
		b.add_child(b.horde_render)
		for key:String in CLANS.LOOKS:
			b.horde_render.prepare(b.cast[key],stash,b._motion_parts(b.cast[key]))
	batch=b.horde_render!=null
	for key:String in CLANS.LOOKS:
		var src:Node3D=b.cast[key]
		var parts:={}
		var actor:Node3D=b.horde_render.spawn(src,parts) if batch else src.duplicate(0)
		b.add_child(actor)
		if not batch: parts=b._motion_parts(actor)
		var foe:={"node":actor,"family":"orc"}
		_check(is_equal_approx(DAMAGE.crown(foe),maxf(2.,src.get_meta(&"clan_height",0.))),"lost label height "+key)
		_check(parts.has_all(["HeadPivot","BodyPivot","EyeL","EyeR","FootL","FootR","HandL","HandR"]),"missing joint "+key)
		var skin=actor.get_meta("crowd_skin") if actor.has_meta("crowd_skin") else null
		_check((skin!=null)==batch,"dropped out of crowd "+key)
		for name:String in MOUNTS:
			var shell:MeshInstance3D=src.find_child(name,true,false)
			if not shell: _check(false,"missing source shell "+key); continue
			var joint:Node3D=parts[MOUNTS[name]][0]
			joint.rotate_x(.147)
			joint.rotate_y(-.28)
			if batch and skin:
				var found:=false
				for i in skin.meshes.size():
					if skin.meshes[i].mesh!=shell.mesh: continue
					_check(skin.indices[i]==skin.names.find(MOUNTS[name])+1,"crowd gear lost joint")
					_check(skin.offsets[i].is_equal_approx(Transform3D.IDENTITY),"unexpected local offset")
					_check(skin.white.meshes[i].mesh==shell.mesh,"flash changed silhouette")
					found=true
				_check(found,"lost in batching "+key)
			else:
				var child:=actor.find_child(name,true,false) as MeshInstance3D
				_check(child and child.mesh==shell.mesh and child.global_transform.is_equal_approx(joint.global_transform),"drifting standalone gear")
		var pulse:=FLASH.new()
		pulse.strike(foe,.0)
		if skin: _check(skin.white.actors.size()==1,"missing flash")
		pulse.advance(.3)
		if skin: _check(skin.white.actors.is_empty(),"flash not cleared")
		else: _check(actor.find_child("ClanHead",true,false).material_override.shader==CLANS.EQUIPMENT,"lost original surface")
		actor.free()
	if batch: b.horde_render._draw_skins()

func _run() -> void:
	graphical=DisplayServer.get_name()!="headless"
	_templates()
	var host:Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._open_live()
	var g:Node3D=host.session
	g.set_physics_process(false)
	g.set_process_unhandled_input(false)
	var b:Node3D=g.siege
	_mounts(b)
	b.begin()
	for spec in [{"type":"runner","palette":"Crest"},{"type":"runner","mage":true},
				{"type":"champion"},{"type":"runner","palette":"RedAsh"},
				{"type":"runner","mage":true,"palette":"Slate"}]:
		b.spawn_index+=1
		b._spawn(spec.merged({"x":-6.+b.spawn_index*2.,"z":2.,"portal":0,"hp":100}))
		var f:Dictionary=b.enemies.back()
		_check(f.node.has_meta(&"clan_height") and f.hp==100,"live spawn")
		if spec.get("mage",false):
			var source:Node3D=b.cast["_runner_orc_mage_"+spec.get("palette","CreamCrest")]
			_check(f.family=="mage","mage class changed")
			if batch:
				_check(f.node.get_meta(&"crowd_skin")==b.horde_render.skins[source],"wrong crowd mage")
			else:
				var hat:MeshInstance3D=f.node.find_child("ClanHead",true,false)
				_check(hat and hat.mesh==source.find_child("ClanHead",true,false).mesh,"wrong standalone mage")
		b._pose(f,Vector2.DOWN,.62,.03)
	if graphical:
		await process_frame
		await RenderingServer.frame_post_draw
	host._leave_live()
	await process_frame
	await host.menu.stop_music_for_exit()
	host.queue_free()
	await process_frame
	print("ORC CLANS roles=",CLANS.LOOKS.size()," peak=",maximum," batch=",batch," graphical=",graphical," failures=",errors)
	quit(0 if errors==0 else 1)
