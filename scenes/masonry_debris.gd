extends Node3D
## Two bounded draws shared by the whole fort. Once ejected, stone and dust
## belong to the world, even if the rig has already been removed or rebuilt.
const MAX_STONES := 192
const MAX_DUST := 112
# Share a per-frame emission allowance *before* evaluating trajectories.
# Even a volley across an entire perimeter must not launch thousands of
# fragments and then overwrite them in the same ring buffer.
const MAX_BURSTS := 96
const GRAVITY := 13.5
const UP := Vector3.UP

class Fragment:
	var born: float
	var life: float
	var from: Vector3
	var rest: Basis
	var size: Vector3
	var velocity: Vector3
	var tumble: float
	var twist: float
	var hop: float
	var contact: float
	var depth: float
	var puff: bool
	var color: Color

class Cloud:
	var born: float
	var origin: Vector3
	var drift: Vector3
	var width: float
	var life: float
	var tone: Color

var game: Node3D
var stones: MultiMesh
var dust: MultiMesh
var _mist := ShaderMaterial.new()
var _rocks: Array[Fragment] = []
var _clouds: Array[Cloud] = []
var _rock_cursor := 0
var _cloud_cursor := 0
var _pending: Dictionary = {}

func setup(live: Node3D) -> void:
	game=live
	name="MasonryDebris"
	process_priority=10
	for i in MAX_STONES: _rocks.append(Fragment.new())
	for i in MAX_DUST: _clouds.append(Cloud.new())
	stones=_batch(_fracture(),MAX_STONES)
	_mist.shader=preload("res://scenes/forge_mist.gdshader")
	_mist.set_shader_parameter("brush",preload("res://assets/meadow/brush-field.png"))
	_mist.render_priority=-1
	var veil:=QuadMesh.new()
	veil.material=_mist
	dust=_batch(veil,MAX_DUST)
	clear()

func _batch(shape: Mesh, capacity: int) -> MultiMesh:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=shape
	batch.instance_count=capacity
	var layer:=MultiMeshInstance3D.new()
	layer.multimesh=batch
	if shape is QuadMesh: layer.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(layer)
	return batch

# The broad underside, torn corner and lighter chipped lip give the fragment
# three different silhouettes as it rolls. Dimensions are in half-extents.
func _fracture() -> ArrayMesh:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(-1)
	var cut: Array[Vector3]=[Vector3(-.96,.56,-.72),Vector3(-.74,.73,-1),
		Vector3(.69,.82,-1),Vector3(1,.67,-.58),Vector3(.98,.48,.32),
		Vector3(.37,.37,.96),Vector3(-.69,.69,1),Vector3(-1,.73,.79)]
	for i in cut.size():
		var a:=cut[i]
		var b:=cut[(i+1)%cut.size()]
		var low_a:=Vector3(a.x*.91-.04,-1,a.z*.89)
		var low_b:=Vector3(b.x*.91-.04,-1,b.z*.89)
		var top_a:=Vector3(a.x*.77,1,a.z*.79)
		var top_b:=Vector3(b.x*.77,1,b.z*.79)
		for v: Vector3 in [low_a,low_b,a,a,low_b,b,a,b,top_a,top_a,b,top_b,
				top_a,top_b,UP,low_b,low_a,-UP]:
			tool.set_color(Color.WHITE.darkened(.16 if v.y<0. else .06 if v.y<1. else 0.))
			tool.add_vertex(v)
	tool.generate_normals()
	var matte:=StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo=true
	matte.vertex_color_is_srgb=true
	matte.roughness=.93
	tool.set_material(matte)
	return tool.commit()

func clear() -> void:
	stones.visible_instance_count=0
	dust.visible_instance_count=0
	_rock_cursor=0
	_cloud_cursor=0
	_pending.clear()
	set_process(false)

func burst(frame: Transform3D, chunks: Array, collapse: bool, delay := 0.) -> void:
	if chunks.is_empty(): return
	set_process(true)
	# A frame can span several thresholds. Keep the last set of losses at
	# each location. The delayed timber uses a separate landing position.
	if _pending.size()>=MAX_BURSTS and not _pending.has(frame.origin):
		if not collapse: return
		_pending.erase(_pending.keys()[0])
	_pending[frame.origin]={"frame":frame,"chunks":chunks,"collapse":collapse,"at":game.now+delay}

func cancel(origin: Vector3) -> void:
	_pending.erase(origin)

func _emit(frame: Transform3D, chunks: Array, collapse: bool, now: float, quota: int) -> void:
	var axes:=frame.basis.orthonormalized()
	var scale_3d:=frame.basis.get_scale().abs()
	var count:=mini(quota,chunks.size())
	for k in count:
		var i:=floori((k+.5)*chunks.size()/count)
		var block: Dictionary=chunks[i]
		var center: Vector3=block.center
		var half: Vector3=block.half
		var whole: bool=collapse or block.get("lost",false)
		var seed:=i*2.4+frame.origin.x*3.61+frame.origin.z*.83+center.y*3.05
		var face: Vector3=block.get("normal",Vector3(center.x,0,center.z))
		if face.is_zero_approx(): face=Vector3.RIGHT.rotated(UP,seed)
		var lip:=center+half*face
		if not collapse: lip.y+=half.y*.68
		var edge:=frame*lip
		var out:=axes*face
		out.y=0.
		out=out.normalized() if out.length_squared()>.01 else Vector3.RIGHT.rotated(UP,seed)
		var tone: Color=block.color
		var radius:=clampf(half.y*scale_3d.y,.10,.24)
		if whole:
			# Bottom courses give way first. Keep every upper course visible
			# in its original pose until it loses its support.
			var delay:=maxf(0.,center.y*scale_3d.y)*.079 if collapse else 0.
			_launch(frame*center,axes,half*scale_3d*.95,out,tone,seed,now+delay,true)
		if not collapse or k%3==0:
			_plume(edge,out,now,seed,.67 if collapse else .48)
			for j in (1 if collapse or whole or quota<=3 else 2):
				var chip:=Vector3(.56,.35,.68)*radius*(.82+.25*sin(seed+j*2.))
				var tip:=edge+out.cross(UP)*radius*(j-.5)*.69
				_launch(tip,axes,chip,out,tone.lightened(.16),seed+1.7+j*2.,now,false)

func _launch(p: Vector3, axes: Basis, half: Vector3, out: Vector3, tone: Color, seed: float, born: float, large: bool) -> void:
	var slot:=stones.visible_instance_count
	if slot==MAX_STONES:
		slot=_rock_cursor
		_rock_cursor=(_rock_cursor+1)%MAX_STONES
	else: stones.visible_instance_count=slot+1
	var rock:=_rocks[slot]
	rock.born=born
	rock.rest=axes*Basis(UP,PI if sin(seed)<0. else 0.)
	rock.size=half
	rock.color=tone
	rock.from=p
	var push:=out.rotated(UP,.81*sin(seed))
	var strength:=1.42+.78*sin(seed*2.3)
	var rise:=.72+.49*cos(seed*1.4)
	rock.velocity=push*strength+UP*rise
	if not large: rock.velocity*=1.61
	var upright:=half.y>maxf(half.x,half.z)*1.75
	rock.depth=half.z if upright else half.y
	# One heightfield sample at the predicted landing, never a ray per frame.
	var air_time:=(rock.velocity.y+sqrt(rock.velocity.y**2+2.*GRAVITY*maxf(0.,p.y-rock.depth)))/GRAVITY
	var landing:=p+rock.velocity*air_time
	var floor_y: float=game.ground(Vector2(landing.x,landing.z))+rock.depth*.89
	var speed:=rock.velocity.y
	var impact:=sqrt(speed*speed+2.*GRAVITY*maxf(0.,p.y-floor_y))
	rock.contact=(speed+impact)/GRAVITY
	rock.hop=impact*(.41 if large else .58)/GRAVITY
	rock.puff=large
	rock.twist=sin(seed*1.9)*(1.64 if large else 4.22)
	rock.tumble=PI if rock.contact>.43 else 0.
	if upright: rock.tumble=PI*.5
	elif not large: rock.tumble=TAU
	if cos(seed)<0.: rock.tumble*=-1.
	rock.life=rock.contact+rock.hop+(.77 if large else .26)+.20*cos(seed)

func _draw_rock(i: int, rock: Fragment, age: float) -> void:
	var flight:=minf(age,rock.contact)
	var bounce:=clampf(age-rock.contact,0.,rock.hop)
	var t:=flight/rock.contact
	var v:=rock.velocity
	var p:=rock.from+v*flight-UP*(.5*GRAVITY*flight*flight)
	if age>=rock.contact and rock.puff:
		rock.puff=false
		_plume(p-UP*rock.depth*.39,Vector3(v.x,0,v.z),rock.born+rock.contact,rock.twist,1.07)
	p+=Vector3(v.x,0,v.z)*bounce*.43+UP*(.5*GRAVITY*bounce*(rock.hop-bounce))
	var roll:=rock.tumble*t+sin(t*PI)*.45+sin(bounce*PI/rock.hop)*.29
	var pose:=Basis(UP,rock.twist*(t+bounce*.64))*rock.rest*Basis(Vector3.RIGHT,roll)
	var sink:=smoothstep(rock.life-.42,rock.life,age)
	p.y-=rock.depth*1.68*sink
	stones.set_instance_color(i,rock.color)
	stones.set_instance_transform(i,Transform3D(pose.scaled_local(rock.size*(1.-.6*sink)),p))

func _plume(p: Vector3, direction: Vector3, born: float, seed: float, size: float) -> void:
	var slot:=dust.visible_instance_count
	if slot==MAX_DUST:
		slot=_cloud_cursor
		_cloud_cursor=(_cloud_cursor+1)%MAX_DUST
	else: dust.visible_instance_count=slot+1
	var puff:=_clouds[slot]
	puff.born=born
	puff.origin=p
	puff.drift=direction*.24+Vector3(.17,.32+.12*cos(seed),.07)
	puff.width=size*(1.+.27*sin(seed))
	puff.life=.46+.34*size+.14*cos(seed*2.)
	puff.tone=Color("ab9e90").lerp(Color("e6cb9b"),.5+.5*sin(seed*3.))

func _draw_cloud(i: int, puff: Cloud, t: float, view: Basis) -> void:
	var grow:=1.-(1.-t)*(1.-t)
	var p:=puff.origin+puff.drift*grow-UP*(t*t*.12)
	var width:=puff.width*(.52+grow*1.14)
	var pose:=view.scaled_local(Vector3(width,width*(.73+t*.17),1.))
	var alpha:=(.35+.48*smoothstep(0.,.15,t))*(1.-smoothstep(.18,1.,t))
	dust.set_instance_color(i,Color(puff.tone,alpha))
	dust.set_instance_transform(i,Transform3D(pose,p))

func _process(_delta: float) -> void:
	var now: float=game.now
	if not _pending.is_empty():
		var quota:=maxi(1,MAX_BURSTS/_pending.size())
		for key: Vector3 in _pending.keys():
			var event: Dictionary=_pending[key]
			if now<event.at: continue
			_pending.erase(key)
			if now-event.at<2.:
				_emit(event.frame,event.chunks,event.collapse,event.at,quota)
	_mist.set_shader_parameter("clock",now)
	# Swap expired entries with the last live slot, retaining both pools.
	var count:=stones.visible_instance_count
	var i:=0
	while i<count:
		var rock:=_rocks[i]
		var age:=maxf(0.,now-rock.born)
		if age>=rock.life:
			count-=1
			_rocks[i]=_rocks[count]
			_rocks[count]=rock
			continue
		_draw_rock(i,rock,age)
		i+=1
	stones.visible_instance_count=count
	var view: Basis=game.cam.global_basis
	count=dust.visible_instance_count
	i=0
	while i<count:
		var puff:=_clouds[i]
		var t:=(now-puff.born)/puff.life
		if t>=1.:
			count-=1
			_clouds[i]=_clouds[count]
			_clouds[count]=puff
			continue
		_draw_cloud(i,puff,t,view)
		i+=1
	dust.visible_instance_count=count
	if count==0 and stones.visible_instance_count==0 and _pending.is_empty(): clear()
