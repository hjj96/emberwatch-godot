extends RefCounted
## Trim the authored terrain before building collision, navigation and batches.
const MAIN = preload("res://scenes/main_mode.gd")
const RADIUS := 32.0
const LANE := 3.2
const GATE_OFFSETS := [0.0,-.8,.4,-.4,.8]
const GATE_INSET := 2.6
# Instanced stones on the woodland margins, along the four trails and on
# the outer slopes of frontier-live.gltf. These have no harvest records.
const STONE_BATCHES := ["NativeBatch_0","NativeBatch_27","NativeBatch_92"]
const PEBBLE_LIMIT := .55

# The twenty approaches are symmetric across both diagonals. Reserve their
# centre lines even where the edge of a tree clump would otherwise survive.
static func approach(at: Vector2, limit: float) -> bool:
	var major:=maxf(absf(at.x),absf(at.y))
	var minor:=minf(absf(at.x),absf(at.y))
	for offset: float in GATE_OFFSETS:
		if offset<0: continue
		var slope:=offset*limit/(limit-GATE_INSET)
		if absf(minor-major*slope)<LANE*sqrt(1.0+slope*slope): return true
	return false

static func inside(x: float, z: float) -> bool:
	return maxf(absf(x),absf(z))<=MAIN.MAP_LIMIT

static func _crop(data: Dictionary) -> void:
	# Preserve one sample per metre. Rescaling the grid would move the ground
	# relative to the imported meshes, trails, trees and the level building site.
	var old_limit:=int(data.meta.limit)
	var edge:=MAIN.MAP_LIMIT
	var side:=old_limit*2+1
	for key in ["ground","wet"]:
		var field: Array=data[key]
		var clipped: Array=[]
		for z in range(old_limit-edge,old_limit+edge+1):
			var start:=z*side+old_limit-edge
			clipped.append_array(field.slice(start,start+2*edge+1))
		data[key]=clipped
	data.meta.limit=edge
	for portal: Dictionary in data.meta.portals:
		portal.x*=float(edge)/old_limit
		portal.z*=float(edge)/old_limit

static func _keep_solid(shape: Array, keep: Dictionary) -> bool:
	if shape[6]!=null: return keep.has(shape[6])
	if shape[7] in ["cache","watchfort cache","hollow boulder","hollow waystone","portal pillar"]: return false
	return inside(shape[0],shape[1]) and inside(shape[2],shape[3])

static func apply(game: Node3D) -> void:
	var data: Dictionary=game.data
	var meshes: Dictionary=game.meshes
	_crop(data)
	var keep:={}
	for row: Dictionary in data.resources:
		var at:=Vector2(row.x,row.z)
		var id: String=row.id
		# Stable IDs keep repeated visits identical and do not consume the
		# procedural forest or wave RNG. Keep camp supplies even if moved.
		var outer_tree: bool=row.type=="tree" and not row.get("campSupply",false) and at.length_squared()>RADIUS*RADIUS
		if row.type=="rock" or not inside(at.x,at.y) or (outer_tree and (approach(at,data.meta.limit) or id.hash()%2==1)):
			if meshes.has(id):
				meshes[id].free()
				meshes.erase(id)
		else:
			keep[id]=true
	data.resources=data.resources.filter(func(row): return keep.has(row.id))
	data.solids=data.solids.filter(func(shape): return _keep_solid(shape,keep))
	_compact(game,keep)

# A single tree may span several batches plus an initially hidden stump.
# Preserve unrelated scenery sharing the batches, even beyond the map edge.
static func _compact(game: Node3D, keep: Dictionary) -> void:
	var data: Dictionary=game.data
	var slots:={}
	for id in data.slots.keys():
		var entry: Dictionary=data.slots[id]
		var parts: Array=entry.parts.duplicate()
		if entry.has("stump"): parts.append(entry.stump)
		for part: Array in parts:
			slots.get_or_add(part[0],{})[int(part[1])]=part if keep.has(id) else null
		if not keep.has(id): data.slots.erase(id)
	for batch: Dictionary in data.instanceSets:
		var stone: MeshInstance3D
		if batch.key in STONE_BATCHES:
			stone=game.terrain.find_child(batch.key,true,false)
		if not stone and not slots.has(batch.key): continue
		var indices: Dictionary=slots.get(batch.key,{})
		var transforms: Array=batch.matrices
		var count:=0
		for i in transforms.size()/16:
			if stone:
				var bounds: AABB=game._matrix(transforms,i*16)*stone.get_aabb()
				if bounds.get_longest_axis_size()>PEBBLE_LIMIT: continue
				if not inside(bounds.get_center().x,bounds.get_center().z): continue
			if indices.has(i):
				if indices[i]==null: continue
				indices[i][1]=count
			if count!=i:
				for j in 16: transforms[count*16+j]=transforms[i*16+j]
				if batch.colors!=null:
					for j in 3: batch.colors[count*3+j]=batch.colors[i*3+j]
			count+=1
		transforms.resize(count*16)
		if batch.colors!=null: batch.colors.resize(count*3)
