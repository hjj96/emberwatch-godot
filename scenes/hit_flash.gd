extends RefCounted
## Active hits only. Use simulation time so a menu freezes the flash and
## the number together. A dying enemy can outlive its entry in siege.enemies.
const WHITE = preload("res://scenes/hit_white.tres")
const DURATION := .065
var active: Array[Node3D] = []

static func tintable(part: MeshInstance3D) -> bool:
	if not part.mesh or not part.mesh.get_surface_count(): return false
	# The contact shadow under each enemy is a translucent mesh in its rig.
	var mat := part.get_active_material(0) as BaseMaterial3D
	return not mat or mat.transparency==BaseMaterial3D.TRANSPARENCY_DISABLED

func strike(foe: Dictionary, now: float) -> void:
	var model: Node3D = foe.node
	if not is_instance_valid(model): return
	# A volley is a single short pulse, even for rapid or overlapping hits.
	if model.has_meta(&"flash_until"): return
	model.set_meta(&"flash_until",now+DURATION)
	active.append(model)
	if model.has_meta(&"crowd_skin"):
		model.get_meta(&"crowd_skin").flash(model.get_meta(&"crowd_joints"),true)
		return
	# Individual models can include a separate ground attack indicator.
	# Tint only their visible body, preserving any existing overrides.
	if not model.has_meta(&"flash_parts"):
		var body: Node3D = model.actor if foe.family=="guardian" else model
		var parts: Array[MeshInstance3D] = []
		for part: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
			if tintable(part): parts.append(part)
		model.set_meta(&"flash_parts",parts)
	for part: MeshInstance3D in model.get_meta(&"flash_parts"):
		if not is_instance_valid(part): continue
		if part.material_override: part.set_meta(&"flash_previous",part.material_override)
		part.material_override = WHITE

func advance(now: float) -> void:
	for i in range(active.size()-1,-1,-1):
		var model := active[i]
		if not is_instance_valid(model):
			active.remove_at(i)
			continue
		if now < float(model.get_meta(&"flash_until")): continue
		active.remove_at(i)
		model.remove_meta(&"flash_until")
		if model.has_meta(&"crowd_skin"):
			model.get_meta(&"crowd_skin").flash(model.get_meta(&"crowd_joints"),false)
			continue
		for part: MeshInstance3D in model.get_meta(&"flash_parts"):
			if not is_instance_valid(part): continue
			if part.material_override==WHITE:
				part.material_override = part.get_meta(&"flash_previous") if part.has_meta(&"flash_previous") else null
			part.remove_meta(&"flash_previous")
