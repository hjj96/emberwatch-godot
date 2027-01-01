extends SceneTree
## Exercise real imported meshes without menus or damage RNG.
const MOTION = preload("res://scenes/forge_motion.gd")
const PARTS = preload("res://scenes/forge_parts.gd")
var failures := PackedStringArray()

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, id: int, reason: String) -> void:
	if not ok:
		failures.append("#%d %s" % [id,reason])
		push_error(failures[-1])

func _faces(model: Node3D, id: int) -> int:
	var result := 0
	for part in model.find_children("*","MeshInstance3D",true,false):
		var mesh: Mesh = part.mesh
		for surface in mesh.get_surface_count():
			_check(part.get_active_material(surface) != null,id,"missing material")
			var arrays := mesh.surface_get_arrays(surface)
			var n: int = arrays[Mesh.ARRAY_VERTEX].size()
			_check(arrays[Mesh.ARRAY_NORMAL].size() == n,id,"missing normals")
			if id>3: _check(arrays[Mesh.ARRAY_COLOR].size() == n,id,"missing vertex colors")
			result += mesh.surface_get_array_index_len(surface) if arrays[Mesh.ARRAY_INDEX] != null else n
	return result

func _sample(rig: Dictionary) -> Array:
	var result := []
	for part in rig.values():
		if part is Node3D:
			result.append(part.transform)
			result.append(part.visible)
	return result

func _run() -> void:
	var artillery := preload("res://assets/artillery-v430.glb").instantiate()
	for id in range(1,PARTS.LAST_TOWER+1):
		var model: Node3D
		var row := {"ammo":6}
		if id<=3:
			row.type = ["turret","catapult","cannon"][id-1]
			model = artillery.find_child("Artillery_"+row.type+"*",true,false).duplicate(0)
		else:
			row.forge_id = id
			model = load("res://assets/forge/preview/%d.glb" % id).instantiate()
			model.scale = Vector3.ONE*.88
		root.add_child(model)
		row.node = model
		model.position = Vector3(3.2,2.4,-5.7)
		model.rotation.y = .81
		if id >= PARTS.FIRST_JOINTED:
			_check(not model.has_node("TimberPlatform"),id,"duplicated platform in preview GLB")
		var installed := model.transform
		var faces := _faces(model,id)
		var rig := MOTION.fit(row)
		_check(not rig.is_empty(),id,"missing rig")
		if rig.is_empty():
			model.free()
			continue
		_check(MOTION.fit(row).head == rig.head,id,"not idempotent")
		_check(faces == _faces(model,id),id,"lost or duplicated faces")
		if id >= PARTS.FIRST_JOINTED:
			_check(rig.Base.get_parent()==model and rig.Head.get_parent()==rig.head,id,"bad attachment")
			_check(rig.fittings.instance_count==2,id,"missing shield pair")
			_check(rig.seal_light.g>.99,id,"initial rune dark")
		if id<=3:
			for branch in ["power","control"]:
				_check(model.find_child("Upgrade_"+branch+"*",true,false)!=null,id,"lost upgrade")
			if id>1: _check(row.get("head")==rig.head,id,"missing compatibility joint")
		var base: Node3D = rig.get("Base",model)
		var fixed := base.global_transform
		MOTION.tick(row,1.0)
		for heading in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
			var previous: Transform3D = rig.head.transform
			var port := MOTION.muzzle(row,heading)
			_check(port.is_finite() and port.y>model.position.y+.55,id,"invalid shot origin")
			_check(rig.head.transform==previous,id,"line-of-sight query moved the rig")
			if not MOTION.aligned(row,heading):
				var before := _sample(rig)
				_check(MOTION.fire(row,heading,2.0,2.5)==Vector3.INF,id,"shot before alignment")
				_check(_sample(rig)==before,id,"rejected shot changed the pose")
			for i in 50:
				var yaw: float = rig.head.rotation.y
				var ready := MOTION.track(row,heading,.03)
				_check(absf(angle_difference(yaw,rig.head.rotation.y))<=PI*.03+.00001,id,"exceeded turn speed")
				_check(base.global_transform.is_equal_approx(fixed) and model.transform == installed,id,"base rotated during aim")
				if ready: break
			_check(MOTION.aligned(row,heading),id,"did not finish aiming")
			var aimed: float = rig.head.rotation.y
			var shot := MOTION.fire(row,heading,2.0,2.5)
			_check(is_equal_approx(aimed,rig.head.rotation.y),id,"head snapped on release")
			_check(port.is_equal_approx(shot),id,"prediction and launch disagree")
			var forward: Vector3 = rig.head.global_basis * Vector3.FORWARD.rotated(Vector3.UP,-rig.bias)
			_check(Vector2(forward.x,forward.z).normalized().dot(heading)>.999,id,"wrong orientation")
			if id in [51,52,53,54,55,56,61,62,64]:
				_check(not rig.Round.visible and rig.Round.global_position.is_equal_approx(shot),id,"detached payload")
			if id >= PARTS.FIRST_JOINTED:
				var flash: Color = rig.seal_light
				_check(flash.r>.99 and flash.g<.01,id,"missing rune flash")
				if id==68: _check(not rig.Hook.visible,id,"harpoon stayed on rail")
				if id==89: _check(not rig.Star.visible,id,"star stayed on bow")
				if id==94: _check(not rig.Whale.visible,id,"whale left on socket")
				if id==95:
					_check(not rig.Phoenix.visible and not rig.Wing.visible and not rig.Twin.visible,
						id,"phoenix left on socket")
			var released := _sample(rig)
			MOTION.tick(row,2.09)
			var moving := _sample(rig)
			_check(moving!=released,id,"no moving joints during release")
			if id in [16,26,29,39,40,50,61,63,64,65]:
				_check(not MOTION.track(row,-heading,.03) and is_equal_approx(aimed,rig.head.rotation.y),id,"turned during salvo")
				_check(MOTION.fire(row,heading,2.09,2.5)==Vector3.INF,id,"restarted unfinished salvo")
			MOTION.tick(row,2.09)
			_check(moving==_sample(rig),id,"paused pose drift")
			if id == 29:
				_check(not rig.Round.visible and rig.RoundL.visible,id,"signal rockets left together")
				MOTION.tick(row,2.41)
				_check(not rig.RoundL.visible,id,"second rocket not fired")
			if id == 50:
				for i in 5:
					MOTION.tick(row,2.02+i*.36)
					for j in 5:
						_check(rig["Rocket%d" % j].visible==(j>i),id,"rocket volley order")
			if id in PARTS.BOWS:
				_check(absf(rig.Left.rotation.y)>.1 and absf(rig.Right.rotation.y)>.1 and
					not rig.CordR.transform.is_equal_approx(Transform3D.IDENTITY),id,"bow or string static")
			if id in PARTS.SLINGS: _check(rig.Arm.rotation.x>.6,id,"arm not lifting")
			_check(base.global_transform.is_equal_approx(fixed) and model.transform == installed,id,"base moved")
			MOTION.tick(row,4.5)
			if id >= PARTS.FIRST_JOINTED:
				var charged: Color = rig.seal_light
				_check(charged.r<.01 and charged.g>.99,id,"rune did not refill")
				for node in rig.head.get_children():
					_check(node.visible and node.transform.is_equal_approx(Transform3D.IDENTITY),id,
						"joint did not return to rest: "+node.name)
			if id == 50:
				for i in 5: _check(rig["Rocket%d" % i].visible,id,"empty rocket rack after reload")
			if rig.has("Round"):
				_check(rig.Round.visible and rig.Round.transform.is_equal_approx(rig.rest),id,"round not reloaded")
				row.ammo = 0
				MOTION.tick(row,4.6)
				_check(not rig.Round.visible,id,"empty rig shows round")
				row.ammo = 6
				MOTION.tick(row,4.7)
				_check(rig.Round.visible,id,"resupply failed")
		if id in [17,32]:
			var before: Transform3D = rig.Rotor.transform
			MOTION.tick(row,4.75)
			_check(not before.is_equal_approx(rig.Rotor.transform),id,"stalled wheel")
		if id in MOTION.BURSTS or id in MOTION.HOLD_BEARING or id==43:
			# Even if the target disappears immediately, the last recoil
			# and the payload must return to rest on a short cooldown.
			var ready := _sample(rig)
			var cycle := .10 if id==43 else .16 if id==16 else .34
			_check(MOTION.fire(row,Vector2.DOWN,5.0,cycle).is_finite(),id,"fast release blocked")
			MOTION.tick(row,5.0+cycle+.001)
			_check(_sample(rig)==ready and not rig.volley and rig.seal_light.r<.01,id,"stuck after fast reload")
		model.free()
	artillery.free()
	print("Forge motion | towers=",PARTS.LAST_TOWER," directions=4 failures=",failures.size())
	quit(0 if failures.is_empty() else 1)
