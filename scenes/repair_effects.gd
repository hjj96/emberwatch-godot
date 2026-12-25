extends RefCounted
## Repair strikes are visual only. A single batch exists for the life of each
## strike. The finishing pass uses the structure's own meshes, outside the
## model hierarchy so aim, damage, joints and upgrade materials stay intact.
const GLOW = preload("res://scenes/repair_glow.gdshader")
const GOLD := Color("#ffc44d")
const MINT := Color("#67ffb1")
const HOT := Color("#ffefac")

# Keep the hammer and the burst on the same near face. Work in the
# foundation frame, independent of the model scale or the weapon's bearing.
static func contact(game: Node3D, row: Dictionary, guest := false) -> Vector3:
	var center := Vector2(row.x,row.z)
	var right: Vector3 = game.cam.global_basis.x
	var hero: Vector2 = game.crew.at if guest else game.position_xz
	var from_hand := hero+Vector2(right.x,right.z)*.40-center
	var side := from_hand.rotated(-row.yaw)
	var y := .93
	var at := side.clamp(Vector2(-.95,-.95),Vector2(.95,.95))
	if game.build.is_barrier(row.type):
		# The wooden top rail sits below the tops of the vertical stakes.
		var fence: bool = row.type=="fence"
		var depth := .17 if fence else .28
		at.x = clampf(side.x,-.89,.89)
		at.y = depth if side.y>=0.0 else -depth
		if absf(side.x)>1.0 and absf(side.y)<depth:
			at.x = signf(side.x)*.97
			at.y = .085 if fence else 0.0
		var point := center+at.rotated(row.yaw)
		var height: float = game.build.panel_height(row,point)
		y = .69*(height/.966 if row.has("sockets") else 1.0) if fence else minf(.94,.78*height)
	elif absf(side.x)>absf(side.y):
		at.x = signf(side.x)*.96
	else:
		at.y = signf(side.y)*.96
	var world := center+at.rotated(row.yaw)
	return Vector3(world.x,game.build.mounts.datum(row)+y,world.y)

static func play(game: Node3D, row: Dictionary, complete: bool, guest := false, tool := Vector3.INF) -> void:
	if DisplayServer.get_name()=="headless" or not is_instance_valid(row.get("node")): return
	if row.hp<=0 or (game.crew.hp if guest else game.hp)<=0 or game.siege.phase not in ["prep","wave"]: return
	var fx := Strike.new()
	fx.name = "RepairStrike"
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.add_child(fx)
	fx.global_transform = Transform3D.IDENTITY
	fx.tool = tool
	fx.start(game,row,contact(game,row,guest),complete,guest)

class Strike extends MeshInstance3D:
	var game: Node3D
	var model: Node3D
	var key: String
	var began: float
	var second_player: bool
	var tool: Vector3
	var contact: Vector3
	var sparks := ImmediateMesh.new()
	var ink := StandardMaterial3D.new()
	var sheen: ShaderMaterial
	var parts: Array[MeshInstance3D] = []
	var copies: Array[MeshInstance3D] = []

	func start(live: Node3D, row: Dictionary, point: Vector3, complete: bool, guest: bool) -> void:
		game = live
		model = row.node
		key = row.id
		began = game.now
		second_player = guest
		contact = point
		ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ink.vertex_color_use_as_albedo = true
		ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ink.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh = sparks
		if complete: _finish()
		_process(0.0)

	func _finish() -> void:
		sheen = ShaderMaterial.new()
		sheen.shader = GLOW
		sheen.set_shader_parameter("contact",contact)
		for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if not part.mesh or not part.is_visible_in_tree() or part.get_aabb().size.y<.01: continue
			var layer := MeshInstance3D.new()
			layer.mesh = part.mesh
			layer.material_override = sheen
			layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(layer)
			parts.append(part)
			copies.append(layer)

	func _process(_delta: float) -> void:
		var age: float = game.now-began
		var life := .60 if sheen else .36
		var row: Dictionary = game.build.records.get(key,{})
		var alive: bool = game.crew.local_player and game.crew.hp>0 if second_player else game.hp>0
		if age>=life or age<0.0 or not alive or game.siege.phase not in ["prep","wave"] or \
				not is_instance_valid(model) or row.get("node")!=model or row.hp<=0 or not model.is_visible_in_tree():
			hide()
			queue_free()
			return
		var t := age/life
		if sheen:
			sheen.set_shader_parameter("progress",t)
			# Track firing and traverse. A newly joined section may swap its mesh.
			for i in parts.size():
				var source := parts[i]
				var layer := copies[i]
				layer.visible = is_instance_valid(source) and source.is_visible_in_tree()
				if not layer.visible: continue
				if layer.mesh!=source.mesh: layer.mesh = source.mesh
				layer.global_transform = source.global_transform
		_draw_sparks(t)

	func _draw_sparks(t: float) -> void:
		var view: Basis = game.cam.global_basis.orthonormalized()
		var fade := 1.0-smoothstep(.35,1.0,t)
		var rise := 1.0-(1.0-t)*(1.0-t)
		sparks.clear_surfaces()
		sparks.surface_begin(Mesh.PRIMITIVE_TRIANGLES,ink)
		# At the edge of service range the hero can strike from farther
		# than arm's length. A short trail bridges only that gap.
		if tool.is_finite() and t<.34 and tool.distance_squared_to(contact)>.09:
			var u := t/.34
			var along := contact-tool
			var side := along.cross(view.z).normalized()*.026*(1.0-u)
			sparks.surface_set_color(Color(HOT,.82*(1.0-u)))
			_diamond(tool.lerp(contact,.5+.5*u),side,along*(.5-.5*u))
		for i in (10 if sheen else 6):
			var angle := i*2.39996+began*3.1
			var energy := .6+.4*sin(i*1.72+began)
			var spread := (.08+.37*rise)*(.75 if not sheen else 1.0)
			var p := contact+view.x*(cos(angle)*spread)+view.z*(.06+rise*(.15+.09*sin(angle)))
			p += Vector3.UP*((.22+.42*energy)*rise+(.3*t if sheen else 0.0))
			var size := (.035+.034*energy)*(.45+.55*fade)
			var tone := HOT if i%3==2 else GOLD
			if i%(2 if sheen else 3)==0: tone = MINT
			sparks.surface_set_color(Color(tone,fade))
			var right := view.x*size
			var up := view.y*size
			_diamond(p,right*.42,up*1.26)
			if i%3==0: _diamond(p,right,up*.31)
		sparks.surface_end()

	func _diamond(p: Vector3, right: Vector3, up: Vector3) -> void:
		for v: Vector3 in [p+up,p+right,p-up,p+up,p-up,p-right]:
			sparks.surface_add_vertex(v)
