extends Node3D
## Both effects apply only to registered towers. The firing controller consumes
## fire_rate_factor(tower) when advancing reload progress.
signal status_started(target: Node3D, status: StringName, multiplier: float)
signal status_ended(target: Node3D, status: StringName)
signal landed(where: Vector3)

@export var web := false
@export_range(0.5, 25.0) var radius := 5.3
@export var cooldown := 8.0
@export var duration := 1.25
@export_range(0.0,1.0) var web_fire_rate := 0.5
@export var net_height := 3.1
const CONTACT = Vector3(0,0,-6.78)
const HAMMER_TIME := 1.1
const WEB_RELEASE := .8
const WEB_CONTACT := 1.35
const FANGS = Vector3(0,4.406,-4.52)
# Authored attachment points follow Body. The area and timing are in world units.
@onready var hammer_contact: Vector3 = $Body.transform * CONTACT
@onready var web_origin: Vector3 = $Body.transform * FANGS
var player: AnimationPlayer
var elapsed := -1.0
var remaining := 0.0
var targets: Array = []
var affected: Array = []
var expires := {}
var center: Vector3
var web_end: Vector3
var web_arc: float
var silk_heights := {}
const DANGER = preload("res://scenes/danger_zone.gd")
var marker: DANGER
var field: Node3D
var ink: ImmediateMesh
var brush: StandardMaterial3D
var orb: MeshInstance3D
var manual := false
var previous := -1.0

func _ready():
	player=find_children("*","AnimationPlayer",true,false)[0]
	field=Node3D.new()
	add_child(field)
	marker=DANGER.new()
	field.add_child(marker)
	var painter=MeshInstance3D.new()
	ink=ImmediateMesh.new()
	painter.mesh=ink
	painter.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.add_child(painter)
	brush=StandardMaterial3D.new()
	brush.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	brush.vertex_color_use_as_albedo=true
	brush.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	brush.cull_mode=BaseMaterial3D.CULL_DISABLED
	orb=MeshInstance3D.new()
	orb.mesh=SphereMesh.new()
	orb.mesh.radial_segments=16
	orb.mesh.rings=8
	var coat=StandardMaterial3D.new()
	coat.albedo_color=Color("#754b9b")
	coat.emission_enabled=true
	coat.emission=Color("#572778")
	coat.roughness=.32
	orb.material_override=coat
	field.add_child(orb)
	orb.hide()

func cast(aim: Vector3, candidates: Array, live: Node3D = null) -> bool:
	if remaining>0.0 or elapsed>=0.0 or not is_inside_tree():return false
	if player.assigned_animation=="Death":return false
	targets.clear()
	for tower in candidates:
		if _is_tower(tower) and not targets.has(tower):targets.append(tower)
	if targets.is_empty():return false
	# Anchor the zone in world space even if the actor resumes movement.
	field.top_level=true
	field.global_transform=global_transform
	center=field.to_local(aim) if web else hammer_contact
	center.y=0.0
	center=center.limit_length(15.)
	if web:
		# The targeting circle stays on the floor. The first threads catch
		# the top of the weapon, even on a tower standing on a platform.
		silk_heights.clear()
		web_end=center+Vector3.UP*.055
		for actor in targets:
			if actor.global_position.is_equal_approx(aim):
				web_end=field.to_local(aim)+Vector3.UP*(_height(actor)+.09)
				break
		web_arc=clampf(1.2+web_origin.distance_to(web_end)*.10,1.25,2.7)
	marker.position=center+Vector3.UP*.11
	marker.mark(radius,PI,live)
	elapsed=0.0
	previous=-1.0
	remaining=cooldown
	player.play("Skill")
	_tick(0.0)
	return true

func is_casting() -> bool:
	return elapsed>=0.0 and elapsed<2.0

func fire_rate_factor(tower: Node3D) -> float:
	if not _is_tower(tower) or not affected.has(tower):return 1.0
	return web_fire_rate if web else 0.0

func _is_tower(actor) -> bool:
	return is_instance_valid(actor) and actor is Node3D and actor.is_inside_tree() and not actor.is_queued_for_deletion() and actor.is_in_group(&"emberwatch_towers")

func _exit_tree():
	_release()

func _release():
	for actor in affected.duplicate():
		_unmark(actor)
	silk_heights.clear()

func _unmark(actor):
	affected.erase(actor)
	expires.erase(actor)
	if is_instance_valid(actor):status_ended.emit(actor,&"web_fire_rate" if web else &"tower_jam")

func cancel():
	_release()
	remaining=0.0
	elapsed=-1.0
	targets.clear()
	if is_instance_valid(ink):ink.clear_surfaces()
	if is_instance_valid(orb):orb.hide()
	if is_instance_valid(marker):marker.hide()
	if is_instance_valid(player) and player.current_animation=="Skill":player.stop(true)

func _process(delta):
	if manual:return
	remaining=maxf(0.,remaining-delta)
	if elapsed<0.:return
	if is_casting() and player.is_playing() and player.current_animation!="Skill":
		cancel()
		return
	_tick(elapsed+delta)

func _tick(t: float):
	elapsed=t
	# Keep exact frame boundaries stable for repeated fractional time steps.
	t=roundf(t*10000000.)/10000000.
	var hit=WEB_CONTACT if web else HAMMER_TIME
	var age=t-hit
	var life=duration if web else duration+.42
	if t>=hit and previous<hit:
		marker.hide()
		landed.emit(field.to_global(center))
	if age>=0.0 and previous<hit+(.0 if web else .42):
		for actor in targets:
			if not _is_tower(actor):continue
			var dr=field.to_local(actor.global_position)-center
			var distance=Vector2(dr.x,dr.z).length()
			var inside=distance<=radius and absf(dr.y)<2.5
			var contact=hit if web else hit+.42*distance/radius
			if inside and previous<contact and t>=contact and t<contact+duration and not affected.has(actor):
				affected.append(actor)
				expires[actor]=contact+duration
				status_started.emit(actor,&"web_fire_rate" if web else &"tower_jam",fire_rate_factor(actor))
	for actor in affected.duplicate():
		if not _is_tower(actor) or t>=expires.get(actor,INF):_unmark(actor)
	if age>=life:
		_release()
		targets.clear()
		ink.clear_surfaces()
		orb.hide()
		elapsed=-1.
		return
	previous=t
	_draw(t,age,life)

func _triangle(a,b,c,col):
	ink.surface_set_color(col)
	ink.surface_add_vertex(a)
	ink.surface_set_color(col)
	ink.surface_add_vertex(b)
	ink.surface_set_color(col)
	ink.surface_add_vertex(c)

func _line(a,b,width,col):
	var d=(b-a).normalized().cross(Vector3.UP)*width*.5
	_triangle(a-d,a+d,b+d,col)
	_triangle(b+d,b-d,a-d,col)

func _p(angle,r):
	return Vector3(cos(angle)*r,0,sin(angle)*r)

func _ring(c,r,width,col,n=48,gaps=false):
	for i in n:
		if gaps and i%3==2:continue
		_line(c+_p(i*TAU/n,r),c+_p((i+1)*TAU/n,r),width,col)

# Sample each tower once per cast. Rigs have their origin on the deck.
func _height(actor: Node3D) -> float:
	if silk_heights.has(actor): return silk_heights[actor]
	var height:=float(actor.get_meta("net_height",0.))
	if height<=0.:
		for mesh: MeshInstance3D in actor.find_children("*","MeshInstance3D",true,false):
			# Upgrade branches can have visible children under a hidden parent.
			if not mesh.is_visible_in_tree() or not mesh.mesh: continue
			var bounds:=mesh.global_transform*mesh.get_aabb()
			height=maxf(height,bounds.end.y-actor.global_position.y)
	silk_heights[actor]=clampf(height,.55,4.8) if height>0. else net_height
	return silk_heights[actor]

func _flight(u: float) -> Vector3:
	return web_origin.lerp(web_end,u)+Vector3.UP*web_arc*sin(PI*u)

# Unlike ground markings, a moving thread can be seen edge-on.
func _thread(a: Vector3,b: Vector3,width: float,col: Color) -> void:
	var dir:=a.direction_to(b)
	var side:=dir.cross(Vector3.RIGHT if absf(dir.y)>.9 else Vector3.UP).normalized()*width*.5
	for d: Vector3 in [side,dir.cross(side)]:
		_triangle(a-d,a+d,b+d,col)
		_triangle(b+d,b-d,a-d,col)

# Three wraps of spun silk, each on a different plane, pull threads
# behind the knot. The strands shorten to the fangs on the first frame.
func _silk(u: float) -> void:
	var axis: Vector3=(web_end-web_origin+Vector3.UP*web_arc*PI*cos(PI*u)).normalized()
	var side:=axis.cross(Vector3.UP).normalized()
	if side.is_zero_approx(): side=Vector3.RIGHT
	var radius:=orb.scale.x*.55
	for i in 3:
		var ray:=side.rotated(axis,u*6.+TAU*i/3.)
		var hoop:=axis.rotated(ray,.57)
		var last:=orb.position+ray*radius
		for j in range(1,17):
			var a:=TAU*j/16.
			var next:=orb.position+(ray*cos(a)+hoop*sin(a))*radius
			_thread(last,next,.035,Color("f5e8ff"))
			last=next
		for j in range(1,7):
			var r:=j/6.
			var next:=_flight(maxf(0.,u-.34*r))+ray.rotated(axis,r*3.)*radius*(1.-r*r)
			_thread(last,next,.067-.044*r,Color(.93,.72,1.,1.-r*.67))
			last=next

func _draw(t,age,life):
	var c=center+Vector3.UP*.055
	var tint=Color("#e4abff") if web else Color("#ffad4b")
	var fade=clampf((life-age)*3.3,0.,1.)
	ink.clear_surfaces()
	orb.visible=web and t>=WEB_RELEASE and age<0.
	ink.surface_begin(Mesh.PRIMITIVE_TRIANGLES,brush)
	if age<0.:
		var ratio=t/(t-age)
		marker.progress(ratio)
		_ring(c,radius*(1.-ratio)+.01,.044,Color(tint,.42))
		if web and t>.27 and t<WEB_RELEASE:
			var tighten:=smoothstep(.27,WEB_RELEASE,t)
			for i in 3:
				_ring(web_origin+Vector3.UP*(i-1)*.11*tighten,(.5-.24*tighten)*(.8+.1*i),.035,Color(tint,tighten),18,true)
		elif orb.visible:
			var u=(t-WEB_RELEASE)/(WEB_CONTACT-WEB_RELEASE)
			orb.position=_flight(u)
			orb.scale=Vector3.ONE*(.54+.31*u)
			_silk(u)
	elif web:
		var spread=radius*(.29+.71*minf(1.,age*5.5))
		if age<.29:
			var unroll:=float(age)/.29
			for i in 12:
				var az:=i*TAU/12.
				var end: Vector3=web_end.lerp(c,smoothstep(0.,.66,unroll))+_p(az,spread*.78)
				var peak: Vector3=web_end.lerp(c,unroll)+_p(az+.11,spread*.67)+Vector3.UP*(.16+.9*sin(PI*unroll))
				_thread(web_end,peak,.069,Color(1.,.94,1.,1.-unroll))
				_thread(peak,end,.046,Color(tint,1.-unroll))
		for j in 12:
			var dir=_p(j*TAU/12,1.)
			_line(c,c+dir*spread,.069,Color("#eeeeff",.95*fade))
			for k in range(1,5):
				var r=spread*k*.25
				var mid=c+_p((j+.5)*TAU/12,r*.88)
				_line(c+dir*r,mid,.052,Color(tint,fade))
				_line(mid,c+_p((j+1)*TAU/12,r),.052,Color(tint,fade))
		_ring(c,spread,.063,Color(tint,fade))
	else:
		var r=radius*clampf(age/.42,.02,1.)
		_ring(c,r,.14,Color(tint,fade))
		_ring(c,r*.91,.06,Color("#ffdd90",fade*.78))
		for j in 15:
			var ang=j*TAU/15
			var point=c+_p(ang+.14*sin(j*77.),r*.54)
			_line(c+_p(ang,r*.18),point,.098,Color(tint,.88*fade))
			_line(point,c+_p(ang,r*(.66+.22*abs(sin(j*11.)))),.065,Color(tint,.9*fade))
			var h=(.46+.56*absf(sin(j*7.)))*sin(PI*minf(age/.65,1.))
			var base=c+_p(ang,r*.8)
			if h>.001:_triangle(base+_p(ang+1.57,.22),base-_p(ang+1.57,.22),base+Vector3.UP*h+_p(ang,.23),Color("#ffda74",fade))
	for actor in affected:
		if not is_instance_valid(actor):continue
		var point=field.to_local(actor.global_position)
		if web:
			# A net follows the tower, not the position of a moving unit.
			var h:=_height(actor)
			var grow=smoothstep(0.,.21,age)
			var width=float(actor.get_meta("net_radius",1.82))*lerpf(.18,1.,grow)
			var thread=Color("#ece2ff",.88*fade)
			for k in 6:
				var level=k*.2
				var r=width*(.72+.36*sin(level*PI)-.5*pow(level,6))
				var top=point+Vector3.UP*(.09+h*(1.-grow+grow*level))
				_ring(top,r,.055,thread,12)
				if k==5:break
				var r2=width*(.72+.36*sin((level+.2)*PI)-.5*pow(level+.2,6))
				for j in 12:
					var v=top+_p(j*TAU/12,r)
					var w=top+Vector3.UP*(h*grow*.2)+_p((j+(.5 if k%2==0 else -.5))*TAU/12,r2)
					_line(v,w,.062,Color(tint,fade))
					var e=top+Vector3.UP*(h*grow*.2)+_p((j+(-.5 if k%2==0 else .5))*TAU/12,r2)
					_line(v,e,.052,thread)
			continue
		point+=Vector3.UP*(float(actor.get_meta("net_height",net_height))+.21)
		_ring(point,.74,.065,Color(tint,fade),24)
		for j in 3:
			var a=j*TAU/3+t*4
			var dot=point+_p(a,.74)
			_triangle(dot-_p(a+1.57,.16),dot+_p(a+1.57,.16),dot+Vector3.UP*.29,Color(tint,fade))
	ink.surface_end()
