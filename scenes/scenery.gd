extends RefCounted
## Trees and boulders use the same local solid index for movement, melee and flight.
## Their HP counts contacts, not combat damage. They are never added to enemies.
var game: Node3D

func setup(live: Node3D) -> void:
	game = live
	# The old 100 m walking blockers cannot be used as projectile heights.
	# Read both forms of the map art once, including procedural grove batches.
	for row: Dictionary in game.resources.values():
		if row.type not in ["tree", "rock"]: continue
		var floor_y: float = game.ground(Vector2(row.x, row.z))
		var top := floor_y
		var holder: Node3D = game.meshes.get(row.id)
		if holder:
			for part: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
				top = maxf(top, (part.global_transform * part.get_aabb()).end.y)
		for slot in game.data.slots.get(row.id, {}).get("parts", []):
			var batch: MultiMeshInstance3D = game.batches.get(slot[0])
			if not batch: continue
			var pose: Transform3D = game._matrix(game.batch_matrices[slot[0]], int(slot[1])*16)
			top = maxf(top, (batch.global_transform * pose * batch.multimesh.mesh.get_aabb()).end.y)
		row.hit_height = top - floor_y if top > floor_y else (1.0 if row.type == "rock" else 4.0)

func swing(heading: float) -> void:
	if game.hp <= 0 or game.air > .55 or game.siege.phase not in ["prep", "wave"]: return
	var origin: Vector2 = game.position_xz
	var axis := Vector2.UP.rotated(-heading)
	var cell := Vector2i((origin/5.0).floor())
	var best := INF
	var target := {}
	for x in range(cell.x-1, cell.x+2):
		for z in range(cell.y-1, cell.y+2):
			for shape: Array in game.buckets.get(Vector2i(x,z), []):
				if shape[6] == null: continue
				var row: Dictionary = game.resources[shape[6]]
				if not row.has("hit_height") or row.hp <= 0: continue
				var at := Vector2(row.x,row.z)
				var delta := at-origin
				if delta.length_squared() > 3.25*3.25 or delta.normalized().dot(axis) < .5: continue
				var lateral := absf(delta.cross(axis))
				if lateral > float(shape[4])+.48: continue
				var score := delta.length()-float(shape[4])+lateral*.65
				if score >= best or absf(game.ground(origin)+game.air-game.ground(at)) > .85: continue
				if not game._line_clear(at,row.id): continue
				best = score
				target = row
	if not target.is_empty(): hit(target,"hero")

func hit(row: Dictionary, source: String) -> void:
	if row.hp <= 0 or not row.has("hit_height"): return
	var at := Vector2(row.x,row.z)
	row.hp = int(row.hp)-1
	game._chips(at,"wood" if row.type=="tree" else "stone")
	game.events.append({"kind":"sceneryHit","target":row.id,"type":row.type,"source":source,"at":at,"hp":row.hp})
	if row.hp > 0:
		game._shake(row.id)
		return
	game._fell(row)
	game.raid_forest.depleted(row.id)

func refresh_navigation(row: Dictionary) -> void:
	var siege: Node3D = game.siege
	if not siege or not siege.nav_ready: return
	var center := Vector2i((Vector2(row.x,row.z)/1.4).round())
	for x in range(center.x-2,center.x+3):
		for z in range(center.y-2,center.y+3):
			var cell := Vector2i(x,z)
			if siege.paths.region.has_point(cell):
				siege.paths.set_point_solid(cell,siege._static_at(Vector2(cell)*1.4,.48))
