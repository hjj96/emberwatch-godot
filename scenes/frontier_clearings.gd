extends RefCounted
## Trim the authored terrain before building collision, navigation and batches.
const MAIN = preload("res://scenes/main_mode.gd")
const RADIUS := 32.0
const GLADE_RADIUS := 24.5
# Individually authored trees inside the old perimeter. Plant them in the
# four corner groves, keeping the paths and the hero's movement rim open.
const FOREST_EDGE := {
	"tree-0":Vector2(-9,23.4), "tree-1":Vector2(-18.5,16.3),
	"tree-2":Vector2(-22,15), "tree-3":Vector2(-26,8),
	"tree-4":Vector2(-23.5,17), "tree-5":Vector2(15.5,20),
	"tree-6":Vector2(24,9), "tree-7":Vector2(28,8.5),
	"tree-8":Vector2(20.5,17), "tree-12":Vector2(-19,-21),
	"fort-edge-tree-130":Vector2(-21,-14), "fort-edge-tree-131":Vector2(-25,-12),
	"fort-edge-tree-132":Vector2(-17,-18), "fort-edge-tree-133":Vector2(-22,-19),
	"fort-edge-tree-146":Vector2(-14.5,-21), "fort-edge-tree-134":Vector2(24,-10),
	"fort-edge-tree-135":Vector2(19,-16), "fort-edge-tree-136":Vector2(23,-15),
	"fort-edge-tree-137":Vector2(17,-19), "fort-edge-tree-147":Vector2(12,-23),
	"fort-edge-tree-138":Vector2(-11.9,24.8), "fort-edge-tree-139":Vector2(-18,21),
	"fort-edge-tree-140":Vector2(-14,24), "fort-edge-tree-148":Vector2(-6,26),
	"fort-edge-tree-142":Vector2(13,22),
}
const LANE := 3.2
const GATE_OFFSETS := [0.0,-.8,.4,-.4,.8]
const GATE_INSET := 2.6
const SIDES := [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]
# Lateral metres around wet ground and cliffs on the authored Frontier
# perimeter. Reserve the same lane for trees and the moving column.
const TRAIL_SHIFTS := {5:4.0,13:8.0,14:2.0,17:-4.0,18:-6.0}
# Instanced stones on the woodland margins, along the four trails and on
# the outer slopes of frontier-live.gltf. These have no harvest records.
const STONE_BATCHES := ["NativeBatch_0","NativeBatch_27","NativeBatch_92"]
const PEBBLE_LIMIT := .55

static func gate_start(gate: int, limit: float) -> Vector2:
	var axis: Vector2=SIDES[gate%SIDES.size()]
	var lateral: float=GATE_OFFSETS[gate/SIDES.size()]*limit+TRAIL_SHIFTS.get(gate,0.0)
	return axis*(limit-GATE_INSET)+Vector2(-axis.y,axis.x)*lateral

static func approach(at: Vector2, limit: float) -> bool:
	for gate in SIDES.size()*GATE_OFFSETS.size():
		var axis:=gate_start(gate,limit).normalized()
		if axis.dot(at)>0.0 and absf(axis.cross(at))<LANE: return true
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
		if FOREST_EDGE.has(id):
			at=FOREST_EDGE[id]
			row.x=at.x
			row.z=at.y
			meshes[id].position=Vector3(at.x,game.ground(at),at.y)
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
	# Reposition trunk blockers before Live builds the solid index.
	for shape: Array in data.solids:
		if FOREST_EDGE.has(shape[6]):
			var at: Vector2=FOREST_EDGE[shape[6]]
			shape[0]=at.x
			shape[1]=at.y
			shape[2]=at.x
			shape[3]=at.y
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
