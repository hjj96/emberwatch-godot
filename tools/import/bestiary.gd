@tool
extends EditorScenePostImport
## Only the locomotion cycle repeats. Keep a single rule for all bestiary GLBs
## instead of per-clip import overrides and their auto-generated slice settings.
func _post_import(scene: Node) -> Object:
	var mesh:=scene.find_child("Model",true,false) as MeshInstance3D
	if mesh:
		var rig:=mesh.get_node(mesh.skeleton) as Skeleton3D
		preload("res://scenes/bestiary/eye_rig.gd").new().bind(get_source_file().get_file().get_basename(),rig,mesh,true)
	for node in scene.find_children("*", "AnimationPlayer", true, false):
		if node.has_animation(&"Move"):
			node.get_animation(&"Move").loop_mode = Animation.LOOP_LINEAR
	return scene
