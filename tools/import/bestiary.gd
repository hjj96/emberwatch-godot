@tool
extends EditorScenePostImport
## Only the locomotion cycle repeats. Keep a single rule for all bestiary GLBs
## instead of per-clip import overrides and their auto-generated slice settings.
func _post_import(scene: Node) -> Object:
	for node in scene.find_children("*", "AnimationPlayer", true, false):
		if node.has_animation(&"Move"):
			node.get_animation(&"Move").loop_mode = Animation.LOOP_LINEAR
	return scene
