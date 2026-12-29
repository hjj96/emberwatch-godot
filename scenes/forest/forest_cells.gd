extends RefCounted
## The two long-range batches wrap around the whole map. Give the renderer
## smaller bounds for frustum culling and LOD without renumbering map slots.
## The source remains a visible parent (used by WoodlandMotion). Only the
## children draw. Neutral instance colours also keep vertex paint intact
## with custom data on the OpenGL compatibility renderer.
const CELL:=38.
const SLOTS:=&"forest_cells"

static func build(node:MultiMeshInstance3D,split:bool) -> void:
	if DisplayServer.get_name()=="headless":return
	var source:=node.multimesh
	var groups:Dictionary={}
	for i in source.instance_count:
		var p:=source.get_instance_transform(i).origin
		var cell:=Vector2i((Vector2(p.x,p.z)/CELL).floor()) if split else Vector2i.ZERO
		groups.get_or_add(cell,[]).append(i)
	var links:Dictionary={}
	for cell:Vector2i in groups:
		var ids:Array=groups[cell]
		var out:=MultiMesh.new()
		out.transform_format=MultiMesh.TRANSFORM_3D
		out.use_colors=true
		out.use_custom_data=true
		out.mesh=source.mesh
		out.instance_count=ids.size()
		for j in ids.size():
			var index:int=ids[j]
			var data:=source.get_instance_custom_data(index)
			out.set_instance_transform(j,source.get_instance_transform(index))
			out.set_instance_color(j,Color.WHITE)
			out.set_instance_custom_data(j,data)
			if data.a>.5:links[index]=[out,j]
		var section:=MultiMeshInstance3D.new()
		section.multimesh=out
		if split:section.lod_bias=.44
		section.extra_cull_margin=node.extra_cull_margin
		section.material_override=node.material_override
		node.add_child(section)
	node.set_meta(SLOTS,links)
	source.visible_instance_count=0

static func place(node:MultiMeshInstance3D,index:int,pose:Transform3D) -> void:
	node.multimesh.set_instance_transform(index,pose)
	if not node.has_meta(SLOTS):return
	var link:Array=node.get_meta(SLOTS)[index]
	var cell:MultiMesh=link[0]
	# Hidden slots retain the local position so their cell doesn't stretch
	# all the way back to the camp after a tree on the horizon is felled.
	if pose.basis.y.is_zero_approx():
		pose.origin=cell.get_instance_transform(link[1]).origin
	cell.set_instance_transform(link[1],pose)
