extends SceneTree
# godot --headless --path . --script res://tests/verify_hero_finish.gd

const MODE = preload("res://scenes/main_mode.gd")
var errors := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr(message)
		errors += 1

func check_hero(hero: Node3D) -> void:
	var prefix := String(hero.name) + " "
	for key in ["BodyPivot", "HeadPivot", "HandL", "HandR", "FootL", "FootR", "PalmR", "GripR"]:
		check(hero.find_child(key + "*", true, false) != null, prefix + key + " missing")

	# Both players share body geometry but their beard materials are different.
	for key in ["Body", "Beard0", "HeroHeadSkull", "HeroBeltLeatherBand"]:
		var part := hero.find_child(key, true, false) as MeshInstance3D
		if not part:
			# Some importer versions number the duplicated guest's mesh nodes.
			for node in hero.find_children(key + "*", "MeshInstance3D", true, false):
				part = node as MeshInstance3D
				break
		if not part:
			check(false, prefix + key + " mesh missing")
			continue
		var material := part.get_active_material(0) as BaseMaterial3D
		check(material != null and material.vertex_color_use_as_albedo and material.roughness > 0.70,
			prefix + key + " matte material or contact colors missing")
		var data := part.mesh.surface_get_arrays(0)
		if data[Mesh.ARRAY_COLOR] == null:
			check(false, prefix + key + " vertex colors missing")
			continue
		var darkest := 1.0
		var lightest := 0.0
		var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
		for tint in colors:
			darkest = minf(darkest, tint.r)
			lightest = maxf(lightest, tint.r)
		check(lightest - darkest > 0.07, prefix + key + " flat shading")

	var palm := hero.find_child("PalmR*", true, false)
	var axe: Node = palm.find_child("Floating axe*", true, false) if palm else null
	var blade: Array = axe.find_children("*", "MeshInstance3D", true, false) if axe else []
	if blade.size() != 1:
		check(false, prefix + " axe missing or detached")
		return
	var model := blade[0] as MeshInstance3D
	check(model.mesh.get_surface_count() == 1, prefix + " extra axe draw call")
	check(model.mesh.get_aabb().size.distance_to(Vector3(.126, 1.166, .754)) < .003, prefix + " axe size changed")
	var vertices: PackedVector3Array = model.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var edge := false
	var shoulder := false
	for p in vertices:
		if p.z < -.48:
			edge = edge or absf(absf(p.x) - .011) < .001
			shoulder = shoulder or absf(absf(p.x) - .059) < .001
	check(edge and shoulder, prefix + " axe bevel missing")

func _initialize() -> void:
	var heroes := load("res://assets/%s-live-heroes.glb" % MODE.MAP_ID) as PackedScene
	if not heroes:
		printerr("Frontier hero resource missing")
		quit(1)
		return
	var pair := heroes.instantiate()
	for key in ["Hero_host", "Hero_guest"]:
		var hero := pair.find_child(key, true, false) as Node3D
		check(hero != null, key + " missing")
		if hero:
			check_hero(hero)
	pair.free()
	print("Frontier hero finish errors=", errors)
	quit(1 if errors else 0)
