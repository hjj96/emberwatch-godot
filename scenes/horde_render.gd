extends Node3D
## Each rigid detail keeps its imported mesh, material and shadow settings.
## Copy only the animated hierarchy per actor. A draw group is one skin.
const NATIVE_PIVOTS := 8
const Flash = preload("res://scenes/hit_flash.gd")
var skins := {}
var accelerated := false

class DrawGroup:
	var rig: Node3D
	var names: Array[String] = []
	var paths: Array[NodePath] = []
	var actors: Array[Array] = []
	var offsets: Array[Transform3D] = []
	var indices: Array[int] = []
	var meshes: Array[MultiMesh] = []
	var capacity := 64
	var uploader: RefCounted
	var white: DrawGroup
	var instances: Array[MultiMeshInstance3D] = []
	var matrices: Array[Transform3D] = []

	func attach(parts: Dictionary) -> Node3D:
		var body := rig.duplicate(0) as Node3D
		var points: Array = [body]
		for i in paths.size():
			var joint := body.get_node(paths[i]) as Node3D
			points.append(joint)
			parts[names[i]] = [joint, joint.position, joint.rotation]
		actors.append(points)
		body.set_meta(&"crowd_skin",self)
		body.set_meta(&"crowd_joints",points)
		return body

	# Switch the actor between batches, preserving the original native
	# transform format and drawing each piece only once, also on a kill.
	func flash(points: Array, on: bool) -> void:
		var before := self if on else white
		var after := white if on else self
		before.actors.erase(points)
		if before.actors.is_empty():
			for mesh in before.meshes: mesh.visible_instance_count=0
		if white.actors.is_empty():
			for instance in white.instances: instance.visible=on
		after.actors.append(points)

	func draw(to_local_space: Transform3D) -> void:
		if actors.is_empty(): return
		var count := 0
		for i in range(actors.size() - 1, -1, -1):
			if not is_instance_valid(actors[i][0]): actors.remove_at(i)
		if actors.size() > capacity:
			capacity = actors.size() * 2
			for mesh in meshes: mesh.instance_count = capacity
		if uploader:
			uploader.draw(actors, to_local_space)
			return
		if matrices.is_empty() and not actors.is_empty(): matrices.resize(actors[0].size())
		for points in actors:
			if not (points[0] as Node3D).is_visible_in_tree(): continue
			for i in matrices.size():
				matrices[i] = to_local_space * (points[i] as Node3D).global_transform
			for j in meshes.size():
				meshes[j].set_instance_transform(count, matrices[indices[j]] * offsets[j])
			count += 1
		for mesh in meshes:
			if mesh.visible_instance_count != count: mesh.visible_instance_count = count

func _enter_tree() -> void:
	RenderingServer.frame_pre_draw.connect(_draw_skins)

func _exit_tree() -> void:
	RenderingServer.frame_pre_draw.disconnect(_draw_skins)

func _draw_skins() -> void:
	if not is_visible_in_tree(): return
	var inverse := global_transform.affine_inverse()
	for skin: DrawGroup in skins.values():
		skin.draw(inverse)
		if not skin.white.actors.is_empty(): skin.white.draw(inverse)

func prepare(source: Node3D, stash: Node3D, parts: Dictionary) -> void:
	# The spider has eight legs plus one eye-cluster pivot. Its transforms
	# use the scripted MultiMesh uploader, keeping the native 8-pivot ABI.
	if parts.is_empty() or parts.size() > NATIVE_PIVOTS + 1: return
	var skin := DrawGroup.new()
	skin.white = DrawGroup.new()
	skin.white.capacity = 16
	var pivots := [source]
	for key: String in parts:
		var pivot: Node3D = parts[key][0]
		if pivot is MeshInstance3D: return
		skin.names.append(key)
		pivots.append(pivot)
		skin.paths.append(source.get_path_to(pivot))
	# The post-import script leaves empty marker nodes where rigid
	# surfaces were combined. Their geometry lives on RigidCrowdGroup.
	var details: Array[MeshInstance3D] = []
	for model: MeshInstance3D in source.find_children("*", "MeshInstance3D", true, false):
		if model.mesh: details.append(model)
	if details.is_empty(): return
	for detail: MeshInstance3D in details:
		if detail.skin or detail.skeleton != NodePath("") and detail.get_node_or_null(detail.skeleton) is Skeleton3D: return
		for i in detail.get_surface_override_material_count():
			if detail.get_surface_override_material(i): return
	skin.rig = source.duplicate(0)
	stash.add_child(skin.rig)
	# Strip static branches from the copy, leaving the original pivots.
	var keep := {skin.rig:true}
	for path in skin.paths:
		var node := skin.rig.get_node(path)
		while not keep.has(node):
			keep[node] = true
			node = node.get_parent()
	_prune(skin.rig, keep)
	for detail: MeshInstance3D in details:
		var parent: Node3D = detail
		var offset := Transform3D.IDENTITY
		var shown := true
		while not parent in pivots:
			shown = shown and parent.visible
			offset = parent.transform * offset
			parent = parent.get_parent_node_3d()
		if not shown: continue
		var group := MultiMeshInstance3D.new()
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.mesh = detail.mesh
		# Allocate before the first portal opens, while loading the map.
		mesh.instance_count = skin.capacity
		mesh.visible_instance_count = 0
		group.multimesh = mesh
		group.material_override = detail.material_override
		group.material_overlay = detail.material_overlay
		group.cast_shadow = detail.cast_shadow
		group.layers = detail.layers
		group.lod_bias = detail.lod_bias
		add_child(group)
		skin.meshes.append(mesh)
		skin.indices.append(pivots.find(parent))
		skin.offsets.append(offset)
		var lit := MultiMeshInstance3D.new()
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = mesh.mesh
		instances.instance_count = skin.white.capacity
		instances.visible_instance_count = 0
		lit.multimesh = instances
		lit.material_override = Flash.WHITE if Flash.tintable(detail) else group.material_override
		lit.cast_shadow = group.cast_shadow
		lit.layers = group.layers
		lit.lod_bias = group.lod_bias
		lit.hide()
		add_child(lit)
		skin.white.instances.append(lit)
		skin.white.meshes.append(instances)
	skin.white.offsets = skin.offsets
	skin.white.indices = skin.indices
	if accelerated and parts.size()<=NATIVE_PIVOTS:
		for batch: DrawGroup in [skin,skin.white]:
			batch.uploader = ClassDB.instantiate("EmberDraw")
			for i in batch.meshes.size():
				batch.uploader.add_detail(batch.meshes[i],batch.indices[i],batch.offsets[i])
	skins[source] = skin

func _prune(node: Node, keep: Dictionary) -> void:
	for child in node.get_children():
		if keep.has(child): _prune(child, keep)
		else: child.free()

func spawn(source: Node3D, parts: Dictionary) -> Node3D:
	if not skins.has(source): return source.duplicate(0)
	return skins[source].attach(parts)
