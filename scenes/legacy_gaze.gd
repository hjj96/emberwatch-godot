extends RefCounted
## Rigid rigs share the bestiary's gaze, but their eyes are separate assemblies.
const LOOK = preload("res://scenes/mob_gaze.gd")
const Faces = preload("res://scenes/bestiary/style/rigid_faces.gd")
const RANGE_SQUARED := 29.0 * 29.0

# A skeleton's ember pair and the spider's cluster are baked meshes. Insert
# one transform in the hidden source once so both renderers can use it.
static func mount_glow(model: Node3D, key: String) -> void:
	if key=="_flyer_bat__":
		Faces.bat(model)
		return
	var glow: MeshInstance3D
	if key=="forest_skeleton_orc___":
		glow=model.find_child("Skeleton ember eyes*",true,false)
	elif key=="_brute_spider__":
		# This mesh is unnamed in enemy-cast.glb. Only the small orange lights
		# are emissive, centered on the front of the carapace.
		for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if not mesh.mesh or mesh.mesh.get_surface_count()==0: continue
			var mat:=mesh.get_active_material(0) as BaseMaterial3D
			if mat and mat.emission_enabled and mesh.get_aabb().get_center().z<-.7:
				glow=mesh
				break
	if not glow: return
	if key=="_brute_spider__":
		Faces.spider(glow)
	else:
		Faces.pair(glow,false)
		Faces.scarf(model)
	var pivot:=Node3D.new()
	pivot.name="EyeGlow"
	glow.get_parent().add_child(pivot)
	glow.reparent(pivot,false)

static func bind(parts: Dictionary, model: Node3D, guardian:=false) -> void:
	if guardian or parts.has("WingL"):
		for side in ["L","R"]:
			var joint: Node3D
			if guardian:
				joint=model.find_child("Glowing oval eye "+side+"*",true,false)
			else:
				var globe: Node3D=model.find_child("Stoneborn eye globe "+side+"*",true,false)
				# The authored bat still uses its original eye pivot.
				if globe: joint=globe.get_parent_node_3d()
			if joint: parts["Eye"+side]=[joint,joint.position,joint.rotation]
	elif not parts.has("EyeL"):
		var glow: Node3D=model.find_child("EyeGlow",true,false)
		if glow: parts.EyeGlow=[glow,glow.position,glow.rotation]

# EmberGait only accepts the 4, 6 or 8 locomotion joints. Its setup stores
# object IDs and rest poses, so this temporary view shares all live joints.
static func gait_view(foe: Dictionary) -> Dictionary:
	var joints: Dictionary=foe.parts.duplicate()
	for key in ["EyeL","EyeR","EyeGlow"]: joints.erase(key)
	return foe.merged({"parts":joints},true)

static func pose(foe: Dictionary, forward: Vector2, now: float, dt: float, game: Node3D) -> void:
	if dt<=0 or foe.hp<=0: return
	var face: LOOK=foe.get("expression")
	if game.position_xz.distance_squared_to(foe.at)>RANGE_SQUARED:
		if face and face.frame.z>0.:
			face.frame.z=0.
			face.display(foe.node)
		return
	var parts: Dictionary=foe.parts
	var pair:=parts.has("EyeGlow")
	if not pair and (not parts.has("EyeL") or not parts.has("EyeR")): return
	# Siege has already resolved the attack direction, including locked
	# windups and wall targets. Read it relative to the moving face.
	var parent: Node3D=parts["EyeGlow" if pair else "EyeL"][0].get_parent_node_3d()
	var right:=parent.global_basis.x
	var reversed: bool=foe.family!="brute" and foe.family!="flyer"
	var across:=Vector2(right.x,right.z).normalized().dot(forward)*(-1.0 if reversed else 1.0)
	var focused: bool=foe.has("actor_attack") or foe.has("hero_swing") or foe.has("bow_order") or \
		foe.has("heavy_order") or foe.has("hex_order") or foe.has("throw_order") or \
		foe.has("bat_hunt") or now-float(foe.strike)<.29
	var up:=0.0
	if focused:
		up=-.28
		if foe.family=="flyer": up=-.72
		elif foe.family=="brute": up=.22
		if foe.has("hero_swing") or foe.has("bow_order"): up+=clampf(float(game.air)*.60,0.0,1.1)
	var attention:=Vector2(clampf(across*2.7,-1,1),up)
	if not face:
		var role: String="archer" if foe.get("carries_bow",false) else ("thrower" if foe.get("thrower",false) else foe.family)
		face=LOOK.new(role,foe.march_id)
		if not foe.node.has_meta(&"crowd_skin"): face.bind(foe.node)
		foe.expression=face
	var health: int=foe.hp
	# A visible orc can take damage between pose samples. Use the same
	# clock as the recoil, including a hit before its first eye update.
	var previous: float=foe.get("look_hit",-1.)
	var contact: float=foe.hurt_acting.start if foe.has("hurt_acting") else -1.
	if contact-previous>.23 and now-contact<.36:
		foe.look_hit=contact
	elif health<foe.get("look_health",health) and now-previous>.23:
		foe.look_hit=now
	foe.look_health=health
	face.advance(now,dt,attention,focused,now-foe.get("look_hit",-1.))
	face.display(foe.node)
	var gaze:=face.gaze
	foe.gaze=gaze
	if pair:
		var glow: Array=parts.EyeGlow
		var distance:=Vector2(-.009,.008) if reversed else Vector2(.008,.006)
		glow[0].position=glow[1]+Vector3(gaze.x*distance.x,gaze.y*distance.y,0)
		return
	var left: Array=parts.EyeL
	var other: Array=parts.EyeR
	if foe.family=="guardian":
		var slide:=Vector3(-gaze.x*.009,gaze.y*.007,0)
		left[0].position=left[1]+slide
		other[0].position=other[1]+slide
	else:
		# The original off-centre pupils are hidden. The new iris starts
		# straight ahead, with the convergence built into the shader.
		var turn:=Vector3(gaze.y*(-.105 if reversed else .105),-gaze.x*.119,0)
		left[0].rotation=left[2]+turn
		other[0].rotation=other[2]+turn
