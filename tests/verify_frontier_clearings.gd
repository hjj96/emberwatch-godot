extends SceneTree
## Check final gameplay data and render slots, independent of the thinning rule.
const CLEARINGS = preload("res://scenes/frontier_clearings.gd")
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, why: String) -> void:
	if ok: return
	errors+=1
	push_error(why)

func check_batches(g: Node3D, source: Dictionary) -> void:
	var old:={}
	var current:={}
	for row: Dictionary in source.instanceSets: old[row.key]=row
	for row: Dictionary in g.data.instanceSets: current[row.key]=row
	var used:={}
	for id: String in source.slots:
		var before: Dictionary=source.slots[id]
		var kept: bool=g.resources.has(id)
		check(kept==g.data.slots.has(id),"stale or missing tree slot "+id)
		var original: Array=before.parts.duplicate()
		if before.has("stump"): original.append(before.stump)
		var updated: Array=[]
		if kept:
			var after: Dictionary=g.data.slots[id]
			updated=after.parts.duplicate()
			if after.has("stump"): updated.append(after.stump)
			check(updated.size()==original.size(),"tree parts "+id)
		for j in original.size():
			var key: String=original[j][0]
			var src:=int(original[j][1])
			var indices: Dictionary=used.get_or_add(key,{})
			if not kept:
				indices[-1]=indices.get(-1,0)+1
				continue
			var dst:=int(updated[j][1])
			check(key==updated[j][0] and not indices.has(dst),"shared render slot "+id)
			indices[dst]=true
			var a: Dictionary=old[key]
			var b: Dictionary=current[key]
			check(a.matrices.slice(16*src,16*src+16)==b.matrices.slice(16*dst,16*dst+16),"misplaced mesh "+id)
			if a.colors!=null:
				check(a.colors.slice(3*src,3*src+3)==b.colors.slice(3*dst,3*dst+3),"mismatched colour "+id)
	for key: String in used:
		var expected:=int(old[key].matrices.size()/16)-int(used[key].get(-1,0))
		check(g.batches[key].multimesh.instance_count==expected,"incorrect compacted count "+key)
	for key in CLEARINGS.STONE_BATCHES:
		var points: Array=current[key].matrices
		var box: AABB=g.batches[key].multimesh.mesh.get_aabb()
		check(points.size()<old[key].matrices.size(),"decorative boulders still active "+key)
		check(current[key].colors.size()*16==points.size()*3,"stone colors out of sync "+key)
		for i in range(0,points.size(),16):
			var bounds: AABB=g._matrix(points,i)*box
			check(bounds.get_longest_axis_size()<=.55,"large stone "+key)

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g: Node3D=fort.session
	g.set_physics_process(false)
	var source: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/frontier-live.json"))
	var close:=0
	var far:=0
	var forest: Node3D=g.raid_forest
	check(forest.gates.size()==20,"missing approaches")
	for row: Dictionary in g.resources.values():
		var at:=Vector2(row.x,row.z)
		check(row.type!="rock" and maxf(absf(at.x),absf(at.y))<=g.data.meta.limit,"unexpected resource "+row.id)
		check(g._blocked(at,at,0.0,.1,"",false),"missing solid "+row.id)
		check(at.distance_to(g.camp_center)>=24.5,"tree inside glade "+row.id)
		if g.meshes.has(row.id):
			var root_at:Vector3=g.meshes[row.id].position
			check(Vector2(root_at.x,root_at.z).is_equal_approx(at),"art and trunk differ "+row.id)
		if at.length()<=CLEARINGS.RADIUS:
			close+=1
			continue
		far+=1
		for gate: Dictionary in forest.gates:
			var axis: Vector2=gate.start.normalized()
			if axis.dot(at)>0: check(absf(axis.cross(at))>=CLEARINGS.LANE-.001,"blocked approach "+row.id)
	for bucket: Array in g.buckets.values():
		for solid: Array in bucket:
			check(solid[6]==null or g.resources.has(solid[6]),"stale solid "+str(solid[6]))
	for shape: Array in source.solids:
		if shape[6]!=null: continue
		var keep: bool=shape[7] not in ["chest","workbench","cache","watchfort cache","portal pillar","hollow boulder","hollow waystone"]
		for i in 4:
			if absf(shape[i])>52.: keep=false
		check((shape in g.data.solids)==keep,"unexpected landmark collision "+str(shape[7]))
	for row: Dictionary in source.resources:
		var old:=Vector2(row.x,row.z)
		if row.type=="tree" and old.length()<24.5:
			check(not g._blocked(old,old,0.0,.1,"",false),"ghost trunk "+row.id)
		if row.type!="rock" and old.length()<=CLEARINGS.RADIUS:
			check(g.resources.has(row.id),"missing near resource "+row.id)
		if not g.resources.has(row.id):
			check(not g.meshes.has(row.id) and not forest.renewable.has(row.id),"hidden blocker or regrowth "+row.id)
	check_batches(g,source)
	check(close>=110 and close<=130 and far>=80 and far<=100,"unexpected density at forest edge")
	for group: Dictionary in forest.groves:
		check(group.trees.size()==7,"portal grove density")
		if group.trees.is_empty(): continue
		var id: String=group.trees.front()
		var row: Dictionary=g.resources[id]
		var p:=Vector2(row.x,row.z)
		row.hp=0
		g._fell(row,false)
		forest.depleted(id)
		check(not g._blocked(p,p,0.0,.1,"",false),"stale stump "+id)
		g.now+=forest.TREE_REST+1.0
		forest.renew()
		check(row.hp==row.maxHp and g._blocked(p,p,0.0,.1,"",false),"missing regrowth "+id)
	print("FRONTIER CLEARINGS near=",close," far=",far," errors=",errors)
	fort._leave_live()
	await process_frame
	quit(1 if errors else 0)
