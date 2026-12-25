extends RefCounted
## Thin the outer Frontier before creating MultiMeshes, collision buckets or
## navigation. The 44 m circle contains the full inner woodland and workshop
## approaches. Farther out, reserve 6.4 m across each lane and keep about half
## the growth between lanes. Persistent landmarks do not use resource IDs.
const RADIUS := 44.0
const LANE := 3.2
const GATE_OFFSETS := [0.0,-.8,.4,-.4,.8]
const GATE_INSET := 2.6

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

static func apply(data: Dictionary, meshes: Dictionary) -> void:
	var keep:={}
	var removed:={}
	for row: Dictionary in data.resources:
		var at:=Vector2(row.x,row.z)
		var id: String=row.id
		# Stable IDs keep repeated visits identical and do not consume the
		# procedural forest or wave RNG. Keep camp supplies even if moved.
		if row.type in ["tree","rock"] and not row.get("campSupply",false) and at.length_squared()>RADIUS*RADIUS \
				and (approach(at,data.meta.limit) or id.hash()%2==1):
			removed[id]=true
			if meshes.has(id):
				meshes[id].free()
				meshes.erase(id)
		else:
			keep[id]=true
	data.resources=data.resources.filter(func(row): return keep.has(row.id))
	data.solids=data.solids.filter(func(shape): return not removed.has(shape[6]))
	_compact(data,keep)

# A single tree may span several batches plus an initially hidden stump.
# Preserve unrelated scenery sharing the batches, even beyond the map edge.
static func _compact(data: Dictionary, keep: Dictionary) -> void:
	var slots:={}
	for id in data.slots.keys():
		var entry: Dictionary=data.slots[id]
		var parts: Array=entry.parts.duplicate()
		if entry.has("stump"): parts.append(entry.stump)
		for part: Array in parts:
			slots.get_or_add(part[0],{})[int(part[1])]=part if keep.has(id) else null
		if not keep.has(id): data.slots.erase(id)
	for batch: Dictionary in data.instanceSets:
		if not slots.has(batch.key): continue
		var indices: Dictionary=slots[batch.key]
		var transforms: Array=batch.matrices
		var count:=0
		for i in transforms.size()/16:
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
