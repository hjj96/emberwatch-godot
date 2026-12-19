extends SceneTree
## Guard the four exported world variants, without making a white-material sweep.
var failed := false
func _initialize() -> void: _run.call_deferred()

func _expect(condition: bool, message: String) -> void:
	if not condition:
		failed = true
		printerr(message)

func _run() -> void:
	var fort = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	for id in ["compact","frontier"]:
		fort._open_live(id, "normal")
		_check(fort.session.terrain, false, id)
		fort._open_map(id)
		_check(fort.arena, true, id)
	# A similarly sized, deliberately white decorative plate must not disappear.
	var plate := MeshInstance3D.new()
	var shape := QuadMesh.new()
	shape.size = Vector2(1.7,1.42)
	plate.mesh = shape
	plate.position.y = .022
	plate.rotation.x = -PI/2
	preload("res://scenes/camp_decals.gd").discard_baked_actor_shadow(plate)
	_expect(plate.visible, "unrelated white object changed")
	plate.free()
	quit(1 if failed else 0)

func _check(world: Node3D, replay: bool, map_id: String) -> void:
	var found := {&"obsolete_actor_stamp":0, &"hearth_ground":0, &"hearth_air":0, &"replay_ground":0}
	for node in world.find_children("*","GeometryInstance3D",true,false):
		if not node.has_meta(&"camp_decal"): continue
		var role: StringName = node.get_meta(&"camp_decal")
		if role == &"obsolete_actor_stamp":
			_expect(not node.visible, "baked actor stamp left on terrain")
			found[role] += 1
		else:
			var mat := node.material_override as ShaderMaterial
			_expect(mat != null and mat.shader == preload("res://scenes/camp_ink.gdshader"), "missing procedural alpha")
			_expect(node.visible and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "ink shadow or visibility")
			found[role] += node.multimesh.instance_count
	var expected := {&"obsolete_actor_stamp":2, &"hearth_ground":1, &"hearth_air":2, &"replay_ground":46 if replay else 0}
	_expect(found == expected, "%s replay=%s %s != %s" % [map_id,replay,found,expected])
	print("CAMP_INK ",map_id," replay=",replay," counts=",found," ok=",found==expected)
