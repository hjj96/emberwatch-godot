extends SceneTree
## Verify movement on the real Frontier during play, including long physics
## steps, the hero's dash, and pushes by a crowd at the invisible rim.
const MAIN = preload("res://scenes/main_mode.gd")
const CONTACTS = preload("res://scenes/body_contacts.gd")
const R := 26.
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		push_error("Frontier bounds / "+what)
		errors+=1

func check_speed(g: Node3D) -> void:
	# Two dry lanes, away from the camp and the edge. Measure real travel
	# after acceleration, including the mode multiplier and the guest stick.
	g.position_xz=Vector2(-7,5)
	g.crew.at=Vector2(-7,-5)
	g.crew.local_input(Vector2.RIGHT,false)
	for sprint in [false,true]:
		for i in 20: g.tick(.025,Vector2.RIGHT,sprint)
		var host: Vector2=g.position_xz
		var guest: Vector2=g.crew.at
		for i in 20: g.tick(.025,Vector2.RIGHT,sprint)
		var speed:=host.distance_to(g.position_xz)*2.
		var second:=guest.distance_to(g.crew.at)*2.
		var expected: float=(8.7 if sprint else 6.1)*1.28*.70
		check(absf(speed-expected)<.001,"host speed %s sprint=%s"%[speed,sprint])
		check(absf(second-6.1*.70)<.001,"guest speed %s"%second)
		print("FRONTIER SPEED sprint=",sprint," hero=",speed," guest=",second)

func run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var g: Node3D=fort.session
	g.updating=false
	g.set_physics_process(false)
	g.arcade_horde.auto_spawn=false
	var source_heroes: Node3D=load("res://assets/frontier-live-heroes.glb").instantiate()
	var host: Node3D=source_heroes.find_child("Hero_host",true,false)
	var guest: Node3D=source_heroes.find_child("Hero_guest",true,false)
	check(g.actor.scale.is_equal_approx(host.scale*.64),"host model scale")
	g.crew.set_local(true)
	check(g.crew.model.scale.is_equal_approx(guest.scale*.64),"guest model scale")
	check_speed(g)
	g.crew.set_local(false)
	source_heroes.free()
	var center: Vector2=g.camp_center
	var source: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/frontier-live.json"))
	var edge:=int(g.data.meta.limit)
	check(2*edge==int(source.meta.limit) and 2*R==edge and MAIN.HERO_RADIUS==R,"map or play radius")
	for key in ["ground","wet"]:
		check(g.data[key].size()==(2*edge+1)*(2*edge+1),key+" size")
		for z in range(-edge,edge+1):
			var start: int=(z+2*edge)*(4*edge+1)+edge
			var offset: int=(z+edge)*(2*edge+1)
			check(source[key].slice(start,start+2*edge+1)==g.data[key].slice(offset,offset+2*edge+1),key+" shifted")
	for gate: Dictionary in g.raid_forest.gates:
		var at: Vector2=gate.start
		check(maxf(absf(at.x),absf(at.y))<=edge and at.distance_to(center)>R,"gate confined by hero wall")
		check(g.raid_forest._link(at,gate.leave,g.raid_forest.WIDTH),"blocked gate")
	check(g.raid_forest.gates.size()==20,"gate count")
	for degree in 360:
		var dir:=Vector2.RIGHT.rotated(deg_to_rad(degree))
		g.position_xz=center+dir*82
		check(g.position_xz.distance_to(center+dir*R)<.0001,"circle at %d"%degree)
		g.position_xz=center+dir*25.9
		check(g.position_xz.distance_to(center+dir*25.9)<.0001,"clamped inside")
	var checked:=0
	for dir in [Vector2.RIGHT,Vector2.UP,Vector2.LEFT,Vector2.DOWN]:
		var rim: Vector2=center+dir*R
		if g._blocked(rim,rim,0.,.55,"",false): continue
		g.position_xz=rim-dir*.35
		g.pace=Vector2.ZERO
		for i in 12: g.tick(.025,dir,true)
		check(g.position_xz.distance_to(rim)<.001,"sprint "+str(dir))
		g.position_xz=rim-dir*.35
		g.pace=Vector2.ZERO
		g.hero_kit.dash_ready=-1.
		check(g.hero_kit.dash(dir),"dash did not start")
		g.tick(.32,Vector2.ZERO)
		check(g.position_xz.distance_to(rim)<.001,"dash "+str(dir))
		var crowd:=CONTACTS.new()
		crowd.limit=edge
		for kind in [CONTACTS.HOST,CONTACTS.ALLY]:
			crowd.add_body(rim,MAIN.HERO_BODY,0.,kind)
			check(not crowd.shift(g,crowd.bodies.back(),dir*.35),"crowd pushed player out")
		for i in 6: g.tick(.025,dir.orthogonal(),true)
		check(g.position_xz.distance_to(center)<=R+.0001 and g.position_xz.distance_to(rim)>.25,"slide "+str(dir))
		for i in 9: g.tick(.025,-dir,true)
		check(g.position_xz.distance_to(center)<R-.5,"return from boundary")
		checked+=1
	check(checked==4,"missing clear cardinal approach")
	print("FRONTIER BOUNDS side=",edge*2," radius=",R," angles=360 approaches=",checked," errors=",errors)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(1 if errors else 0)
