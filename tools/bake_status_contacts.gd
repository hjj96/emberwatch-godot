extends SceneTree
## Regenerate with --headless --script res://tools/bake_status_contacts.gd -- --write
## Without --write, check the committed contacts against the imported triangles.
const ACTOR = preload("res://scenes/bestiary/bestiary_actor.gd")
const ROSTER = preload("res://scenes/bestiary/threat_roster.gd")
const PATH := "res://data/forge_contacts.json"
# The torso is rigidly weighted to one joint, even in the skinned models.
# Select that joint, excluding held weapons, wings and secondary heads.
const HEADS := ["flyer","12-hexer","32-banshee","34-skull","53-imp","55-grinder"]
const CORE := {
	"08":"Thorax", "11":"Carapace", "13":"Trunk", "14":"Toad",
	"15":"Stem", "16":"Citadel", "17":"Throat", "18":"Bloom",
	"19":"Thorax", "20":"Block", "21":"Drake", "22":"Abdomen",
	"23":"Disc", "24":"Envelope", "25":"Mantle", "26":"Chest",
	"27":"Spine", "28":"Belfry", "29":"Ram", "30":"Kiln",
	"32":"Head", "34":"Head", "40":"Whorl1", "49":"Belly",
	"50":"Coil3", "51":"Warden", "52":"Gel", "53":"Imp",
	"54":"Torso", "55":"Mask", "56":"Trebuchet", "57":"Brew",
	"58":"Grimoire", "59":"MorningStar", "60":"Throne", "B02":"Thorax",
	"B04":"Bastion", "B05":"AncientOak", "B07":"Mantle", "B08":"Stampede",
	"B09":"Avalanche", "B10":"Drake",
}
var records := {}
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func fail(reason: String) -> void:
	errors += 1
	push_error(reason)

static func body_faces(mesh: MeshInstance3D, joint: String) -> PackedVector3Array:
	var slot := -1
	for i in mesh.skin.get_bind_count():
		if mesh.skin.get_bind_name(i) == joint:
			slot = i
			break
	if slot < 0: return PackedVector3Array()
	var arrays := mesh.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var result := PackedVector3Array()
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		if joints[a*4] != slot or joints[b*4] != slot or joints[c*4] != slot: continue
		if minf(weights[a*4], minf(weights[b*4], weights[c*4])) < .999: continue
		result.append(positions[a])
		result.append(positions[b])
		result.append(positions[c])
	return result

func sample(id: String, bone: String, verts: PackedVector3Array) -> void:
	var mesh := TriangleMesh.new()
	if verts.is_empty() or not mesh.create_from_faces(verts):
		fail(id + " missing body " + bone)
		return
	var box := AABB(verts[0],Vector3.ZERO)
	for v in verts: box = box.expand(v)
	var mid := box.get_center()
	var height := box.size.y
	if id == "flyer":
		mid = Vector3.ZERO
		height = .71
	elif id == "brute":
		mid = Vector3(0,.71,0)
		height = .82
	elif id == "orc":
		mid = Vector3.ZERO
		height = 1.05
	elif id == "bone":
		mid = Vector3(0,1.04,0)
		height = .84
	var span := minf(height*1.55, (box.size.x+box.size.z)*.5)
	if id == "bone": span = .88
	if id == "flyer": span = .70
	if id == "orc": span = 1.1
	if id in HEADS: span *= .73
	elif id in ["19-hornet","08-reaver","22-moth"]: span *= 1.16
	var profile := [bone, roundi(span*1000)]
	# Smoke starts exactly at four ray hits on the animated torso.
	# Store bind-space millimetres and outward normals in thousandths.
	var row := []
	for i in 4:
		var angle := TAU*(i+.5)/4
		var axis := Vector3(sin(angle),0,cos(angle))
		var y := .14 + .085*sin(i*2.35)
		if id in HEADS: y -= .25
		elif id in ["15-cap","19-hornet","25-wraith"]: y -= .09
		var hit := {}
		for delta in [0.,.04,-.04,.10,-.1,.16,-.16,.22,-.22,.30,-.3]:
			var center := mid + Vector3.UP*height*(y+float(delta))
			hit = mesh.intersect_segment(center+axis*box.size.length(),center-axis*.01)
			if not hit.is_empty(): break
		if hit.is_empty() and id == "bone":
			# Shoot between the ribs from a slight lateral offset.
			for x in [.06,-.06,.12,-.12,.18,-.18,.24,-.24]:
				var center := mid + Vector3.UP*height*y + axis.cross(Vector3.UP)*float(x)
				hit = mesh.intersect_segment(center+axis*box.size.length(),center-axis*.20)
				if not hit.is_empty(): break
		if hit.is_empty():
			fail("%s point %d misses torso" % [id,i])
			return
		var normal: Vector3 = hit.normal
		if normal.dot(axis)<0: normal = -normal
		for v: Vector3 in [hit.position, normal]:
			row.append(roundi(v.x*1000))
			row.append(roundi(v.y*1000))
			row.append(roundi(v.z*1000))
	profile.append(row)
	records[id] = profile

func rigid(id: String, pivot: Node3D) -> void:
	var faces := PackedVector3Array()
	for part: MeshInstance3D in pivot.find_children("*","MeshInstance3D",true,false):
		if not part.mesh or part.mesh.get_aabb().size.y<.001: continue
		# All eleven orcs share the torso. A sash only fits one outfit.
		if id == "orc" and part.name == &"ClanBody": continue
		if id == "flyer" and not part.name.begins_with("Bat · round cranium"): continue
		if id == "brute" and part.mesh.get_aabb().size.y <= .80: continue
		if id == "bone" and part.mesh.get_aabb().size.y < 1.30: continue
		var rel := pivot.global_transform.affine_inverse() * part.global_transform
		# The live rig recentres the bat mount on its flight path.
		if id == "flyer": rel.origin.y -= (rel*part.get_aabb()).get_center().y
		faces.append_array(rel * part.mesh.get_faces())
	sample(id,"",faces)

func run() -> void:
	for id: String in ROSTER.UNITS:
		var model := ACTOR.new(id,0)
		root.add_child(model)
		var bone: String = CORE.get(id.get_slice("-",0),"Body")
		var mesh: MeshInstance3D = model.actor.find_children("*","MeshInstance3D",true,false)[0]
		sample(id,bone,body_faces(mesh,bone))
		model.free()
	var cast: Node3D = load("res://assets/enemy-cast.glb").instantiate()
	root.add_child(cast)
	# Apply the same adjustments to boots and torso as in the live cast.
	preload("res://scenes/frontier_finish.gd").apply(cast)
	var orc: Node3D = cast.find_child("Foe__runner_orc__Moss",true,false)
	rigid("orc",orc.find_child("BodyPivot*",true,false))
	rigid("bone",cast.find_child("Foe_forest_skeleton_orc___",true,false))
	rigid("brute",cast.find_child("Foe__brute_spider__",true,false))
	rigid("flyer",cast.find_child("Foe__flyer_bat__",true,false))
	cast.free()
	var guardian: Node3D = load("res://assets/runic-guardian.glb").instantiate()
	var torso: MeshInstance3D = guardian.find_child("Ancient slate torso*",true,false)
	sample("guardian","",torso.mesh.get_faces())
	guardian.free()
	var wool := SphereMesh.new()
	wool.radial_segments = 7
	wool.rings = 3
	sample("sheep","",Transform3D(Basis.from_scale(Vector3(.96,.84,1.20)),Vector3(0,.64,0))*wool.get_faces())
	if records.size() != ROSTER.UNITS.size()+6: fail("incomplete set of contacts")
	var lines := PackedStringArray()
	for id in records:
		lines.append("\t"+JSON.stringify(id)+": "+JSON.stringify(records[id]))
	var content := "{\n"+",\n".join(lines)+"\n}\n"
	if not errors:
		if OS.get_cmdline_user_args().has("--write"):
			var file := FileAccess.open(PATH,FileAccess.WRITE)
			file.store_string(content)
			file.close()
		elif FileAccess.get_file_as_string(PATH).replace("\r","") != content:
			fail("Rebake contact anchors after changing enemy meshes")
	print("STATUS CONTACTS models=",records.size()," points=",records.size()*4," failures=",errors)
	quit(1 if errors else 0)
