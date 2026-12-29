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
				# The pupil and glint are siblings of the bat's globe.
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
	if dt<=0 or foe.hp<=0 or game.position_xz.distance_squared_to(foe.at)>RANGE_SQUARED: return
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
	var desired:=LOOK.offset(now,float(foe.march_id),attention,focused)
	var gaze: Vector2=foe.get("gaze",Vector2.ZERO)
	gaze=gaze.lerp(desired,1.0-exp(-dt*23.0))
	foe.gaze=gaze
	if pair:
		var glow: Array=parts.EyeGlow
		var distance:=Vector2(-.024,.018) if reversed else Vector2(.016,.012)
		glow[0].position=glow[1]+Vector3(gaze.x*distance.x,gaze.y*distance.y,0)
		return
	var left: Array=parts.EyeL
	var other: Array=parts.EyeR
	if foe.family=="guardian":
		var slide:=Vector3(-gaze.x*.023,gaze.y*.017,0)
		left[0].position=left[1]+slide
		other[0].position=other[1]+slide
	else:
		# Both source rigs were exported mid-glance (pupil centers are
		# displaced by ~.045 horizontally and .03 vertically at radius .112).
		# Turn the assembly back toward center before adding the new look.
		# Preserve the original convergence and let hit acting own blink scale.
		var turn:=Vector3((.18-gaze.y*.22)*(1 if reversed else -1),-.37-gaze.x*.31,0)
		left[0].rotation=left[2]+turn
		other[0].rotation=other[2]+turn
