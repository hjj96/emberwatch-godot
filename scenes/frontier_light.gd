extends RefCounted
## Frontier's light follows simulation time. The menu and the next session share
## both resources, so keep the full set of changed properties reversible.
const PERIOD := 192.0
const SUN_FIELDS := [&"rotation", &"light_energy", &"light_color", &"shadow_opacity",
	&"directional_shadow_mode", &"directional_shadow_max_distance", &"shadow_normal_bias",
	&"shadow_bias", &"shadow_blur"]
const SKY_FIELDS := [&"ambient_light_energy", &"ambient_light_color", &"background_color",
	&"fog_depth_begin", &"fog_depth_end"]
var night := 0.0
var sunset := 0.0
var camera: Camera3D
var _far: float
var sun: DirectionalLight3D
var world: Environment
var sky: ShaderMaterial
var soil: ShaderMaterial
var lantern: OmniLight3D
var landscape:=preload("res://scenes/frontier_landscape.gd").new()
var omen:=preload("res://scenes/frontier_omen.gd").new()
var dust: ShaderMaterial
var local_shadows: MultiMeshInstance3D
var _key := {}
var _fill := {}

func setup(g: Node3D, key: DirectionalLight3D, light: Environment) -> void:
	if not is_instance_valid(key) or not is_instance_valid(light): return
	camera=g.cam
	_far=camera.far
	sun=key
	world=light
	for field in SUN_FIELDS: _key[field]=sun.get(field)
	for field in SKY_FIELDS: _fill[field]=world.get(field)
	# Spend the existing atlas on the playable area in the overhead view.
	sun.shadow_bias=.075
	sun.shadow_normal_bias=1.48
	sun.shadow_blur=1.35
	var dome := g.terrain.find_child("Clearing*sky",true,false) as MeshInstance3D
	if dome: sky=dome.material_override as ShaderMaterial
	var ground := g.terrain.find_child("Stoneborn*worn*earth",true,false) as MeshInstance3D
	if ground: soil=ground.material_override as ShaderMaterial
	if DisplayServer.get_name()!="headless":
		lantern=OmniLight3D.new()
		lantern.name="Hearthlight"
		lantern.light_color=Color("#ffd19a")
		lantern.light_specular=.18
		lantern.omni_range=4.8
		lantern.omni_attenuation=1.8
		g.add_child(lantern)
		landscape.setup(g)
		_motes(g)
		local_shadows=preload("res://scenes/fire_shadows.gd").new()
		g.add_child(local_shadows)
		local_shadows.build()
	sample(g)

func sample(g: Node3D) -> void:
	if not is_instance_valid(sun): return
	var t:=fposmod(g.now,PERIOD)
	var dusk:=smoothstep(8.0,48.0,t)*(1.0-smoothstep(48.0,86.0,t))
	var dawn:=smoothstep(123.0,149.0,t)*(1.0-smoothstep(149.0,186.0,t))
	night=smoothstep(50.0,89.0,t)*(1.0-smoothstep(119.0,158.0,t))
	sunset=dusk+.76*dawn
	omen.sample(g)
	var eclipse:=omen.phase
	sun.rotation_degrees=Vector3(-36.0+19.5*sunset-9.0*night,-119.0-30.0*dusk-41.0*night+16.0*dawn,0)
	sun.light_color=Color("#ffdeaa").lerp(Color("#ffac62"),sunset).lerp(Color("#82c5ff"),night)
	sun.light_energy=lerpf(1.15+.36*sunset,.64,night)
	sun.shadow_opacity=.79-.12*night
	# At a shallow pitch the orthographic eye can retreat past the fog.
	# Keep the fight clear for 18 m beyond the hero, preserving the fade.
	var fog_start:float=_fill.fog_depth_begin
	if g.overhead:
		var depth:float=(camera.global_position-g.actor.global_position).dot(camera.global_basis.z)
		fog_start=maxf(fog_start,depth+18.0)
	if not is_equal_approx(world.fog_depth_begin,fog_start):
		world.fog_depth_begin=fog_start
		world.fog_depth_end=fog_start+(_fill.fog_depth_end-_fill.fog_depth_begin)
	# Godot fits an orthographic shadow map to the full camera frustum.
	# Keep one pass at regular zoom and clip it to the wider ground view.
	var close_view:bool=g.overhead and g.pitch>.42 and camera.size*g.MAIN.WORLD_VIEW_SCALE<19.0
	var far_plane:=_far
	if close_view:
		# Allow for the top edge of the view at max zoom and for high decks.
		var clearance:float=(camera.global_position.y+camera.size*.5*cos(g.pitch)+6.0)/sin(g.pitch)
		far_plane=minf(_far,maxf(48.0,clearance))
	if camera.far!=far_plane: camera.far=far_plane
	var mode:=DirectionalLight3D.SHADOW_ORTHOGONAL if close_view else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	if sun.directional_shadow_mode!=mode: sun.directional_shadow_mode=mode
	sun.directional_shadow_max_distance=clampf(g.cam.size*1.6,26.0,54.0) if g.overhead else 46.0
	world.ambient_light_color=Color("#91acd2").lerp(Color("#908aba"),sunset).lerp(Color("#6a83c5"),night)
	world.ambient_light_energy=lerpf(.66,.48,night)
	world.background_color=Color("#9ecae5").lerp(Color("#efae84"),sunset).lerp(Color("#162649"),night)
	if eclipse.x>0.:
		var key:=Color("#ffac88").lerp(Color("#ff6944"),eclipse.y)
		sun.light_color=sun.light_color.lerp(key,eclipse.x*.87)
		sun.light_energy=lerpf(sun.light_energy,.95+.16*eclipse.y,eclipse.x)
		world.ambient_light_color=world.ambient_light_color.lerp(Color("#897db6"),eclipse.x)
		world.ambient_light_energy=lerpf(world.ambient_light_energy,.55,eclipse.x)
		world.background_color=world.background_color.lerp(Color("#492443"),eclipse.x)
	if sky:
		sky.set_shader_parameter("omen",eclipse)
		sky.set_shader_parameter("sky_clock",g.now)
		sky.set_shader_parameter("sunlight",sun.global_basis.z)
		sky.set_shader_parameter("night_amount",night)
		# Cross the east/west swap at zero colour weight.
		var horizon:=1.0-smoothstep(164.,186.,t)+smoothstep(186.,PERIOD,t)
		sky.set_shader_parameter("sunset_amount",lerpf(.34,.95,sunset)*(1.0-night)*horizon)
		sky.set_shader_parameter("dawn_side",t>119.0 and t<186.0)
	var wave:Node3D=g.hearth_call
	if soil:
		soil.set_shader_parameter("air_clock",g.now)
		soil.set_shader_parameter("night_amount",night)
		soil.set_shader_parameter("ward_charge",wave.charge)
		soil.set_shader_parameter("hearth_flame",g.camp_life.strength)
		soil.set_shader_parameter("hearth_wave",wave.front if wave.age>=0. and wave.origin.is_zero_approx() else -1.)
	if lantern:
		lantern.visible=g.hp>0
		var bounce:=camera.global_basis.z
		bounce.y=0.
		lantern.global_position=g.actor.global_position+Vector3.UP*2.7+bounce.normalized()*1.85
		lantern.light_energy=.45+.52*night+.28*sunset
		local_shadows.visible=preload("res://scenes/video_options.gd").shadows==2
		if local_shadows.visible: local_shadows.sample(g,night,sunset)
		landscape.sample(g,sun.global_basis.z,night,sunset,wave.front,wave.intensity)
		_mantle(g.mantle,wave,g.now)
		if g.crew.local_player: _mantle(g.crew.mantle,wave,g.now)
		dust.set_shader_parameter("eye",g.position_xz)
		dust.set_shader_parameter("clock",g.now)
		dust.set_shader_parameter("night",night)
		dust.set_shader_parameter("omen",eclipse)

func _mantle(mantle:MeshInstance3D, wave:Node3D, time:float) -> void:
	if not is_instance_valid(mantle): return
	var cloth:ShaderMaterial=mantle.material_override
	cloth.set_shader_parameter("charge",wave.charge)
	cloth.set_shader_parameter("clock",time)
	cloth.set_shader_parameter("burst",wave.age)

func _motes(g: Node3D) -> void:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=QuadMesh.new()
	batch.instance_count=164
	for i in batch.instance_count: batch.set_instance_transform(i,Transform3D.IDENTITY)
	var swarm:=MultiMeshInstance3D.new()
	swarm.name="ForestMotes"
	swarm.multimesh=batch
	swarm.custom_aabb=AABB(Vector3(-118,-8,-118),Vector3(236,30,236))
	swarm.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust=ShaderMaterial.new()
	dust.shader=preload("res://scenes/frontier_air.gdshader")
	swarm.material_override=dust
	g.add_child(swarm)

func restore() -> void:
	if is_instance_valid(camera): camera.far=_far
	if is_instance_valid(sun):
		for field in _key: sun.set(field,_key[field])
	if is_instance_valid(world):
		for field in _fill: world.set(field,_fill[field])
	sun=null
	world=null
	_key.clear()
	_fill.clear()
