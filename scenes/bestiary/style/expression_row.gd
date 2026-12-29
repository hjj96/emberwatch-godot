extends RefCounted
## Rigid actors share their eye and brow draws. Keep their
## per-face state in one RGBA texel, in the same compact order used by
## EmberDraw and the GDScript fallback. Never change the native 12-float stride.
const Gaze = preload("res://scenes/mob_gaze.gd")
var materials: Array[ShaderMaterial] = []
var texture: ImageTexture
var pixels: Image
var last := PackedVector4Array()

func attach(group: MultiMeshInstance3D, source: ShaderMaterial) -> void:
	var local := source.duplicate() as ShaderMaterial
	local.set_shader_parameter(&"in_crowd",true)
	materials.append(local)
	group.material_override = local

func sync(actors: Array[Array], capacity: int) -> void:
	var resized := last.size()!=capacity
	if resized:
		pixels = Image.create_empty(capacity,1,false,Image.FORMAT_RGBA8)
		last.resize(capacity)
		last.fill(Vector4.INF)
	var n := 0
	var changed := false
	for points in actors:
		var actor := points[0] as Node3D
		if not actor.is_visible_in_tree(): continue
		var face: Vector4 = actor.get_meta(Gaze.CHANNEL,Vector4.ZERO)
		if last[n]!=face:
			last[n] = face
			var data := Color((face.x*127.+128.)/255.,(face.y*127.+128.)/255.,face.z,(face.w*127.+128.)/255.)
			pixels.set_pixel(n,0,data)
			changed = true
		n+=1
	if resized:
		texture = ImageTexture.create_from_image(pixels)
		for material in materials:
			material.set_shader_parameter(&"face_row",texture)
	elif changed:
		texture.update(pixels)
