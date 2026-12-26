extends RefCounted
## Rigid assemblies in the forge GLBs. The exporter batches many separate
## objects into a lit surface and a second unlit surface. The triangle stream
## (not the vertex buffer, which the importer reorders) preserves object order.
## Each pair below gives an exclusive triangle end and its joint. A zero end
## consumes the rest. No cuts through triangles or height-based mesh warping.
## A rig is built once per model. The next instance shares those mesh resources.

static var _cache := {}

# The disc and bell families have named rigid joints in the GLB itself.
const FIRST_JOINTED := 66
const LAST_TOWER := 95
const BOWS := [1,4,5,6,7,16,18,20,31,33,51,54]
const SLINGS := [2,8,9,10,11,21,22,23,24,25,35,36,37,38,45,46,52,55]
const AXLE := Vector3(0,.88,.22)

static func _bow(id: int) -> Array:
	var start := 2680 if id in [18,20,31] else (2736 if id in [51,54] else 2708)
	var main := [start,"Base",start+324,"Stock",start+476,"Left",start+628,"Right",
		start+736,"Stock",start+748,"CordL",start+760,"CordR"]
	match id:
		7:
			# The flame belongs to the bolt tip, unlike the saddle-mounted
			# bottle and lightning fork of the other elemental bows.
			main.append_array([0,"Round"])
			return [main,[0,"Round"]]
		16:
			main.append_array([3516,"Stock",3560,"RoundR",3572,"Stock",3616,"Round",
				3628,"Stock",3672,"RoundL",0,"Stock"])
			return [main]
		18:
			main.append_array([0,"Round"])
			return [main,[0,"Round"]]
		20:
			main.append_array([3712,"Right",3984,"Left",0,"Round"])
			return [main,[40,"Right",80,"Left",0,"Round"]]
		31:
			main.append_array([3512,"Stock",0,"Round"])
			return [main,[24,"Stock",0,"Round"]]
		33:
			main.append_array([3630,"SnakeR",3904,"Snake",0,"SnakeL"])
			return [main,[40,"SnakeR",80,"Snake",0,"SnakeL"]]
		51,54:
			main.append_array([3612,"Right",3728,"Left",0,"Stock"])
			return [main]
		_:
			main.append_array([3588,"Round",0,"Stock"])
			return [main,[20,"Round",0,"Stock"]]

static func _sling(id: int) -> Array:
	var main := [1848,"Base",2548,"Stock",2980,"Base",3532,"Arm"]
	match id:
		21: main.append_array([3552,"Round",0,"Stock"])
		35: main.append_array([3572,"Arm",3606,"Round",3646,"Arm",3663,"Round",0,"Stock"])
		38: main.append_array([3572,"Round",0,"Stock"])
		52: main.append_array([0,"Arm"])
		55: main.append_array([3700,"Arm",3712,"Stock",0,"Arm"])
		_: main.append_array([0,"Round"])
	return [main,[0,"Arm" if id == 55 else "Round"]]

static func _layout(id: int) -> Array:
	if id in BOWS: return _bow(id)
	if id in SLINGS: return _sling(id)
	match id:
		12,13,14,15,53:
			return [[2836,"Base",3580,"Barrel",3672,"Charge",0,"Barrel"],[0,"Barrel"]]
		17,32:
			return [[2736,"Base",2764,"Stock",0,"Rotor"],[0,"Rotor"]]
		19:
			return [[2876,"Base",3256,"Coil",0,"Stock"],[48,"Spark",0,"Stock"]]
		26,39,40:
			return [[2836,"Base",2944,"Stock",3060,"Barrel",3516 if id==40 else 3684,"Rotor",0,"Barrel"],
				[144,"Rotor",0,"Barrel"] if id==40 else [0,"Barrel"]]
		28:
			return [[2836,"Base",2944,"Stock",3138,"Barrel",3262,"Round",0,"Stock"],[0,"Round"]]
		29:
			return [[2836,"Base",2944,"Stock",3069,"Round",3146,"RoundL",0,"Barrel"],
				[43,"Round",0,"RoundL"]]
		30:
			return [[2836,"Base",2944,"Stock",3102,"Barrel",3262,"Rotor",0,"Barrel"],[0,"Rotor"]]
		34:
			return [[2836,"Base",0,"Orb"],[192,"Base",0,"Orb"]]
		41:
			return [[2836,"Base",2944,"Stock",3124,"Barrel",3144,"Jaw",0,"Barrel"],[24,"Barrel",0,"Jaw"]]
		43:
			return [[2736,"Base",0,"Snake"],[0,"Snake"]]
		44:
			return [[2680,"Base",2840,"Rotor",2964,"Stock",0,"Rotor"],[160,"Rotor",200,"Stock",0,"Rotor"]]
		47:
			return [[2836,"Base",2944,"Stock",3020,"Barrel",3288,"HydraR",3556,"Hydra",0,"HydraL"],
				[44,"HydraR",88,"Hydra",0,"HydraL"]]
		49:
			return [[3028,"Base",3100,"Crown",0,"Base"],[0,"Base"]]
		50:
			var rack := [2736,"Base"]
			var tips := []
			for i in 5:
				# Separate each rocket and its luminous nose from its launch tube.
				var label := "Rocket%d" % i
				rack.append_array([2813+i*125,label,2861+i*125,"Barrel"])
				tips.append_array([19*(i+1),label])
			rack.append_array([0,"Barrel"])
			return [rack,tips]
		57:
			# Keep the mounting collar fixed. The cone and molten streams
			# turn together, while all three glowing rocks rise as one set.
			return [[2980,"Base",3100,"Crater",3139,"Lava",0,"Base"],[480,"Crater",0,"Lava"]]
		58:
			return [[2884,"Base",0,"Crown"],[192,"Base",0,"Crown"]]
		59:
			return [[2836,"Base",2944,"Stock",3236,"Barrel",0,"Orbit"],[28,"Barrel",0,"Orbit"]]
		60:
			return [[2836,"Base",2944,"Stock",3173,"Barrel",3709,"Glass",0,"Barrel"],[97,"Barrel",0,"Glass"]]
		61,62,64:
			return [[1848,"Base",2548,"Stock",2980,"Base",0,"Cradle"],[0,"Spark"]]
		63:
			return [[2836,"Base",3134,"Stock",0,"Barrel"],[0,"Barrel"]]
		65:
			return [[2908,"Base",0,"Wolf"],[56,"Base",0,"Wolf"]]
		_: # twin jets, flares, toxic batteries, ice drum
			return [[2836,"Base",2944,"Stock",0,"Barrel"],[0,"Barrel"]]

static func _split(mesh: Mesh, key: int, cuts: Array) -> Dictionary:
	if _cache.has(key):
		return _cache[key]
	var groups := {}
	for surface in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(surface)
		var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var positions: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var ranges: Array = cuts[surface]
		var start := 0
		var sets := {}
		for j in range(0,ranges.size(),2):
			var end: int = ranges[j]*3 if ranges[j] else indices.size()
			var part: String = ranges[j+1]
			if end > start:
				if not sets.has(part): sets[part] = PackedInt32Array()
				sets[part].append_array(indices.slice(start,end))
			start = end
		assert(start == indices.size(), "Unexpected forge mesh topology")
		for part in sets:
			if not groups.has(part): groups[part] = ArrayMesh.new()
			var target: ArrayMesh = groups[part]
			var pick: PackedInt32Array = sets[part]
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var c := PackedColorArray()
			v.resize(pick.size())
			n.resize(pick.size())
			c.resize(pick.size())
			for i in pick.size():
				var idx := pick[i]
				v[i] = positions[idx]
				n[i] = normals[idx]
				c[i] = colors[idx]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = v
			arrays[Mesh.ARRAY_NORMAL] = n
			arrays[Mesh.ARRAY_COLOR] = c
			var index := target.get_surface_count()
			target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			target.surface_set_material(index,mesh.surface_get_material(surface))
	_cache[key] = groups
	return groups

static func _attach(rig: Dictionary, source: MeshInstance3D, key: int, cuts: Array) -> void:
	var groups := _split(source.mesh,key,cuts)
	for part in groups:
		var piece := MeshInstance3D.new()
		piece.name = part
		piece.mesh = groups[part]
		piece.cast_shadow = source.cast_shadow
		if part == "Base":
			source.get_parent().add_child(piece)
		else:
			rig.head.add_child(piece)
		rig[part] = piece
	source.free()

static func install(model: Node3D, id: int) -> Dictionary:
	var rig := {"id":id}
	if id<=3:
		var prefix: String = ["Ballista traverse head","Catapult traverse frame","Cannon traverse bell"][id-1]
		var head := model.find_child(prefix+"*",true,false) as Node3D
		if not head: return {}
		rig.head = head
		if id == 1:
			var parts := head.find_children("*","MeshInstance3D",true,false)
			_attach(rig,parts[0],-1,[[324,"Stock",476,"Left",628,"Right",0,"Stock"]])
			_attach(rig,parts[1],-2,[[12,"CordL",0,"CordR"]])
			rig.Round = parts[2]
		elif id == 2:
			rig.Arm = model.find_child("Catapult release arm*",true,false)
			rig.Round = model.find_child("Catapult ready stone*",true,false)
		else:
			rig.Barrel = head.get_child(0)
			rig.Charge = model.find_child("Loaded ember heart*",true,false)
	elif id >= FIRST_JOINTED:
		# Keep the post and separately attached deck fixed. All exposed pieces
		# share model-space coordinates, including the pivots used at release.
		var swivel := model.get_node_or_null("Forge_%d" % id) as Node3D
		if not swivel or not swivel.has_node("Head"): return {}
		var base := swivel.get_node_or_null("Chassis") as MeshInstance3D
		if not base: return {}
		base.owner = null
		base.reparent(model,false)
		rig.head = swivel
		rig.Base = base
		for part in swivel.get_children():
			rig[String(part.name)] = part
	else:
		var payload := model.get_node_or_null("Payload") as Node3D
		var source := model.get_child(0) as MeshInstance3D
		if not source or not source.mesh: return {}
		var swivel := Node3D.new()
		swivel.name = "Traverse"
		model.add_child(swivel)
		rig.head = swivel
		_attach(rig,source,id,_layout(id))
		if payload:
			payload.owner = null
			payload.reparent(swivel,false)
			rig.Round = payload
	if rig.has("Round"): rig.rest = rig.Round.transform
	return rig
