extends SceneTree
## --script res://tests/verify_creature_expression.gd
## Run once with a window to compare actual eye pixels in both renderers.
const Gaze = preload("res://scenes/mob_gaze.gd")
const Horde = preload("res://scenes/horde_render.gd")
const Units = preload("res://scenes/bestiary/threat_roster.gd").UNITS
const Actor = preload("res://scenes/bestiary/bestiary_actor.gd")
const Rig = preload("res://scenes/bestiary/eye_rig.gd")
const Clans = preload("res://scenes/orcs/raider_clans.gd")
const STEP := 1./60.
var failures := 0
var comparisons := 0
var head_cases := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if ok: return
	failures += 1
	push_error("Expression / "+what)

func timing(id: String) -> void:
	var face := Gaze.new(id,9)
	var twin := Gaze.new(id,10)
	var repeat := Gaze.new(id,9)
	var shut := false
	var blink_count := 0
	var different := false
	var spacing := 0.
	for i in 861:
		var t := i*STEP
		var frame := face.advance(t,STEP,Vector2.ZERO,false)
		if frame!=repeat.advance(t,STEP,Vector2.ZERO,false):
			check(false,id+" non-deterministic gaze")
			break
		if not frame.is_finite() or frame.z<0. or frame.z>1. or absf(frame.w)>1. or face.gaze.length_squared()>1.0001:
			check(false,id+" out of range")
			break
		if absf(frame.z-twin.advance(t,STEP,Vector2.ZERO,false).z)>.7: different=true
		if frame.z>.82 and not shut:
			blink_count += 1
			shut = true
		if frame.z<.14: shut = false
		spacing = maxf(spacing,absf(frame.x))
	check(different and blink_count>=2 and spacing>.21,id+" missed blink or synchronized expressions")
	var paused := face.frame
	check(face.advance(27.,0.,Vector2.LEFT,true,.06)==paused,id+" changed during pause")
	for i in 180:
		var frame := face.advance(14.5+i*STEP,STEP,Vector2(.79,.3),true)
		if i>=19 and (frame.w<.59 or frame.z>.06 or frame.x<.61):
			check(false,id+" looked away mid-strike")
			break
	var recoil := face.advance(17.67,.092,Vector2.RIGHT,false,.073)
	check(recoil.z>.95 and recoil.w<.26,id+" missed flinch")
	var recovered := face.advance(18.5,.67,Vector2.LEFT,true)
	check(recovered.z<.05 and recovered.x<-.8,id+" failed to recover")

func secondary(id: String) -> void:
	var actor := Actor.new(id,22)
	root.add_child(actor)
	var rig := actor.eyes
	var obj := actor._mesh
	var info := actor._face
	check(rig.eyes.size()==Rig.TRACKS[id].size(),id+" incomplete socket map")
	check(rig.secondary.size()==Rig.PERIPHERY[id].size(),id+" incomplete attention map")
	var blinking := {}
	var diverged := {}
	for tick in 650:
		rig.advance(actor.rig,obj,info,tick*STEP,STEP,Vector2.ZERO,false,10.)
		for i in rig.secondary.size():
			var aux: Gaze = rig.secondary[i]
			if aux.gaze.distance_to(info.gaze)>.36: diverged[i] = true
			if aux.frame.z>.78 and info.frame.z<.27: blinking[i] = true
			if DisplayServer.get_name()!="headless":
				if obj.get_instance_shader_parameter(Rig.CHANNELS[i])!=aux.frame:
					check(false,id+" wrong secondary channel")
					actor.free()
					return
	check(blinking.size()==rig.secondary.size(),id+" secondary blink synchronized")
	check(diverged.size()==rig.secondary.size(),id+" no independent gaze")
	var target := Vector2(-.72,.18)
	for tick in 36:
		rig.advance(actor.rig,obj,info,11.+STEP*tick,STEP,target,true,10.)
	for face: Gaze in rig.secondary:
		check(face.gaze.distance_to(target)<.09 and face.frame.z<.1,id+" lost target")
	rig.advance(actor.rig,obj,info,11.8,.03,target,false,.072)
	for face: Gaze in rig.secondary: check(face.frame.z>.9,id+" missed impact")
	rig.open_far(obj,info)
	for face: Gaze in rig.secondary: check(face.frame.z==0.,id+" far blink stuck shut")
	check(info.frame.z==0.,id+" far primary blink stuck shut")
	actor.free()

func source(stash: Node3D) -> Node3D:
	var model := Node3D.new()
	stash.add_child(model)
	var pivot := Node3D.new()
	pivot.name = "Eye"
	model.add_child(pivot)
	var eye := MeshInstance3D.new()
	var globe := SphereMesh.new()
	globe.radius = .422
	globe.height = .844
	eye.mesh = globe
	var dye := ShaderMaterial.new()
	dye.shader = Gaze.EYE
	dye.set_shader_parameter(&"radius",Vector3.ONE*.422)
	dye.set_shader_parameter(&"iris",Color("58bd82"))
	dye.set_shader_parameter(&"eyelid",Color("883427"))
	eye.material_override = dye
	pivot.add_child(eye)
	return model

func capture(port: SubViewport) -> Image:
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	return port.get_texture().get_image()

func graphics(port: SubViewport, batch: Horde, singles: Node3D) -> void:
	var assembled := await capture(port)
	batch.hide()
	singles.show()
	var direct := await capture(port)
	batch.show()
	singles.hide()
	var discrepancy := 0.
	var bright := 0
	var dark := 0
	for y in range(12,85,2):
		for x in range(8,280,2):
			var a := assembled.get_pixel(x,y)
			var b := direct.get_pixel(x,y)
			discrepancy += absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)
			if a.g>.68: bright += 1
			if a.g<.17 and a.r>.235: dark += 1
	check(bright>150 and dark>32,"expected at least one open and one closed eye")
	check(discrepancy<14.,"crowd does not match individual eyes, difference "+str(discrepancy))
	comparisons += 1

func crowd() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(288,96)
	port.own_world_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(port)
	var cam := Camera3D.new()
	port.add_child(cam)
	cam.position = Vector3.BACK*3.
	cam.set_orthogonal(1.,.05,10.)
	cam.current = true
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color.BLACK
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color.WHITE
	sky.ambient_light_energy = 1.
	cam.environment = sky
	var stash := Node3D.new()
	port.add_child(stash)
	stash.hide()
	var original := source(stash)
	var group := Horde.new()
	port.add_child(group)
	group.accelerated = ClassDB.class_exists(&"EmberDraw")
	group.prepare(original,stash,{"Eye":[original.get_node("Eye")]})
	var batch: Horde.DrawGroup = group.skins[original]
	var singles := Node3D.new()
	port.add_child(singles)
	singles.hide()
	var actors: Array[Node3D] = []
	var copies: Array[Node3D] = []
	var poses := [Vector4(-1.,0.,0.,.1),Vector4(.71,.3,.04,.5),Vector4(0.,-.12,1.,-.66)]
	for i in 68:
		var actor := group.spawn(original,{})
		port.add_child(actor)
		actor.position.x = i-1.
		actor.set_meta(Gaze.CHANNEL,poses[i%3])
		actors.append(actor)
		if i>=3:
			actor.hide()
			continue
		var other := original.duplicate(0) as Node3D
		singles.add_child(other)
		other.position = actor.position
		var face := Gaze.new("runner",i)
		face.bind(other)
		face.frame = poses[i]
		face.display(other)
		copies.append(other)
	for step in 4:
		if step==1:
			actors[1].hide()
			copies[1].hide()
		elif step==2:
			actors[1].show()
			copies[1].show()
			batch.flash(actors[0].get_meta(&"crowd_joints"),true)
			batch.flash(actors[0].get_meta(&"crowd_joints"),false)
			actors[4].free()
		elif step==3:
			actors[0].free()
			copies[0].free()
		group._draw_skins()
		check(batch.capacity>64 and batch.expressions.pixels.get_width()==batch.capacity,"row did not grow")
		var index := 0
		for row in batch.actors:
			var body := row[0] as Node3D
			if not body.is_visible_in_tree(): continue
			var packed := batch.expressions.pixels.get_pixel(index,0)
			var decoded := Vector4((packed.r*255.-128.)/127.,(packed.g*255.-128.)/127.,
				packed.b,(packed.a*255.-128.)/127.)
			check(decoded.distance_to(body.get_meta(Gaze.CHANNEL))<.015,"row order or precision")
			index += 1
		check(index==batch.meshes[0].visible_instance_count,"row size differs from visible instances")
		if DisplayServer.get_name()!="headless": await graphics(port,group,singles)
	port.queue_free()
	await process_frame

# Compare real head meshes, not only the isolated eye. A failed
# binding on the tusks or earring must also be visible in this check.
func clan_heads() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(168,168)
	port.own_world_3d = true
	port.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(port)
	var cam := Camera3D.new()
	port.add_child(cam)
	cam.current = true
	cam.set_orthogonal(1.38,.05,12.)
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color.BLACK
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color.WHITE
	sky.ambient_light_energy = 1.
	cam.environment = sky
	var cast := load("res://assets/enemy-cast.glb").instantiate() as Node3D
	port.add_child(cast)
	cast.hide()
	preload("res://scenes/frontier_finish.gd").apply(cast)
	var group := Horde.new()
	port.add_child(group)
	group.accelerated = ClassDB.class_exists(&"EmberDraw")
	for key: String in Clans.LOOKS:
		var template := cast.find_child("Foe_"+key,true,false) as Node3D
		var head := template.find_child("HeadPivot*",true,false)
		group.prepare(template,cast,{"HeadPivot":[head],"EyeL":[head.find_child("EyeL*",true,false)],"EyeR":[head.find_child("EyeR*",true,false)]})
	# Prepare all skins in advance, as the siege does before the first spawn.
	await capture(port)
	for key: String in Clans.LOOKS:
		var template := cast.find_child("Foe_"+key,true,false) as Node3D
		var single := template.duplicate(0) as Node3D
		var batch := group.spawn(template,{})
		for model: Node3D in [single,batch]:
			port.add_child(model)
			model.position=Vector3.ZERO
			model.rotation=Vector3.ZERO
		var middle := (single.find_child("HeadPivot*",true,false) as Node3D).global_position
		cam.position = middle+Vector3(.34,.38,-3.)
		cam.look_at(middle)
		var face := Gaze.new("orc",3)
		# A first contact can occur before the first gaze update.
		var flash := preload("res://scenes/hit_flash.gd").new()
		flash.strike({"family":"orc","node":single},0.)
		face.bind(single)
		flash.advance(1.)
		check(face.surfaces.size()==7,key+" missing eyes, brows or attached parts")
		check(batch.has_meta(&"crowd_skin"),key+" did not enter the horde")
		var earlier: Image
		for pose: Vector4 in [Vector4(.8,.19,0.,.32),Vector4(-.91,-.25,0.,.95),Vector4(.1,0.,1.,-.66)]:
			face.frame=pose
			face.display(single)
			face.display(batch)
			group.show()
			single.hide()
			# Let the production frame_pre_draw signal upload the matrices.
			var many := await capture(port)
			group.hide()
			single.show()
			var lone := await capture(port)
			var delta: float = many.compute_image_metrics(lone,false).mean/255.
			check(delta<.001,key+" different crowd face "+str(delta))
			if earlier:
				var motion: float = earlier.compute_image_metrics(lone,false).mean/255.
				check(motion>.002,key+" static face "+str(motion))
			earlier = lone
			head_cases += 1
		# Empty the group for one frame, then reintroduce the same pose.
		group.show()
		single.hide()
		batch.hide()
		await capture(port)
		batch.show()
		var again := await capture(port)
		check(again.compute_image_metrics(earlier,false).mean/255.<.001,key+" missing on reactivation")
		head_cases+=1
		batch.free()
		single.free()
	port.queue_free()
	await process_frame

func run() -> void:
	var roster := Units.keys()
	roster.append_array(["runner","mage","thrower","champion","brute","flyer","guardian","archer","bone"])
	for id: String in roster: timing(id)
	for id: String in Rig.TRACKS: secondary(id)
	await crowd()
	if DisplayServer.get_name()!="headless": await clan_heads()
	print("EXPRESSION profiles=",roster.size()," multi=",Rig.TRACKS.size()," pixel comparisons=",comparisons," orc faces=",head_cases," failures=",failures)
	quit(1 if failures>0 else 0)
