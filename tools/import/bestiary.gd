@tool
extends EditorScenePostImport
## Only the locomotion cycle repeats. Keep a single rule for all bestiary GLBs
## instead of per-clip import overrides and their auto-generated slice settings.
func _post_import(scene: Node) -> Object:
	var mesh:=scene.find_child("Model",true,false) as MeshInstance3D
	if mesh:
		var rig:=mesh.get_node(mesh.skeleton) as Skeleton3D
		var id:=get_source_file().get_file().get_basename()
		preload("res://scenes/bestiary/eye_rig.gd").new().bind(id,rig,mesh,true)
		preload("res://scenes/bestiary/style/finish.gd").bake(id,mesh)
	for node in scene.find_children("*", "AnimationPlayer", true, false):
		if node.has_animation(&"Move"):
			node.get_animation(&"Move").loop_mode = Animation.LOOP_LINEAR
	return scene
