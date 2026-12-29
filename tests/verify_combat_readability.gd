extends SceneTree
## Exercise the actual warning and impact batches. To see the overlap and
## the three materials set EMBERWATCH_CAPTURE_DIR and run with graphics.
const FIXTURE = preload("res://tests/fusion_fixture.gd")
const ZONE = preload("res://scenes/danger_zone.gd")
var errors: Array[String]=[]
var battle: Node3D
var fx: Node3D
var ring: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)
		push_error(message)

func _capture(label: String) -> void:
	var folder:=OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if DisplayServer.get_name()=="headless" or folder.is_empty(): return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(folder.path_join(label+".png"))==OK,label)

func _advance(dt: float) -> void:
	battle.elapsed+=dt
	fx._process(dt)
	ring._process(dt)

func _order(spot: Vector2, kind: String, radius: float) -> Dictionary:
	var to: Vector3=battle._world(spot,.55)
	var shot:={"from":to+Vector3(1,1,-4),"to":to,"start":battle.elapsed,"contact":battle.elapsed+.8}
	battle.enemy_fx.aim(battle,shot,kind,radius)
	return shot

func _zones(live: Node3D) -> void:
	var order:=_order(Vector2(6,4),"rock",1.54)
	var duplicate:=_order(Vector2(6,4),"rock",1.54)
	var small:=_order(Vector2(3,6),"venom",.52)
	var guard:=ZONE.new()
	var mount:=Node3D.new()
	live.add_child(mount)
	mount.scale=Vector3.ONE*.8
	mount.add_child(guard)
	mount.position=battle._world(Vector2(2,2),.11)
	guard.mark(2.45,acos(.56),live)
	guard.progress(.73)
	guard.rotation.y=.34
	_advance(.51)
	_check(is_equal_approx(guard.global_basis.x.length(),2.45),"actor scale changed attack size")
	_check(fx.count[fx.Shape.DANGER_ZONE]==2,"overlapping targets doubled the marker")
	_check(ring._zones.size()==3,"friendly overlay not suppressed at attacks")
	_check(Vector3(6,4,1.54) in ring._zones,"marker changed the locked rock radius")
	await _capture("danger-overlap")
	battle.enemy_fx.stop(order)
	guard.hide()
	small.merge({"launch":battle.elapsed,"duration":.6,"arc":.53,"last":small.from})
	battle.enemy_fx.release(small,"venom")
	_advance(.15)
	_check(fx.count[fx.Shape.DROPLET]>0 and fx.count[fx.Shape.STREAK]>0,"poison wake")
	_check(ring._zones.size()==2 and fx.danger_spots[Vector3(3,6,.52)]>.55,"shot lost at release")
	var frozen: Dictionary=fx.danger_spots.duplicate()
	fx._process(.25)
	_check(fx.danger_spots==frozen,"warnings advanced while paused")
	battle.enemy_fx.stop(duplicate)
	battle.enemy_fx.stop(small)
	_advance(.26)
	_check(fx.danger_spots.is_empty() and ring._zones.is_empty(),"stale warning mask")
	_check(fx.count[fx.Shape.DANGER_ZONE]==0,"stale attack geometry")
	mount.queue_free()

func _impacts() -> void:
	fx.clear()
	var p: Vector3=battle._world(Vector2(-2,4),.38)
	fx.standard_hit(p,"catapult","",2.5,true)
	_advance(.09)
	_check(fx.count[fx.Shape.BLOCK]>0 and fx.count[fx.Shape.MIST]>0,"intercepted stone lost its chips")
	var q: Vector3=battle._world(Vector2(2,4),.68)
	var r: Vector3=battle._world(Vector2(6,4),.73)
	fx._contact(q,6,fx.ICE,.6,false)
	fx._contact(r,4,fx.VENOM,.6,false)
	_advance(.09)
	_check(fx.count[fx.Shape.DROPLET]>0 and fx.count[fx.Shape.ROD]>0,"electric and toxic contact")
	_check(fx.lights[fx.LightSlot.IMPACT].visible,"missing local light")
	await _capture("allied-contact")
	fx.clear()
	for i in 3:
		var label: String=["rock","storm","venom"][i]
		var order:=_order(Vector2(-2+4*i,4),label,.52)
		battle.enemy_fx.hit(order,label,order.to)
	_advance(.11)
	_check(fx.count[fx.Shape.BLOCK]>0 and fx.count[fx.Shape.DROPLET]>0 and fx.count[fx.Shape.ROD]>0,"enemy materials")
	_check(fx.lights[fx.LightSlot.IMPACT].visible,"enemy flash")
	await _capture("enemy-contact")
	_advance(.65)
	_check(not fx.is_processing() and fx.skipped==0,"impact expiry")

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	var live: Node3D=fort.session
	live.updating=false
	live.canvas.hide()
	battle=live.siege
	fx=live.battle_forge.combat.fx
	if not fx.visible_fx: fx.setup(live.battle_forge.combat,true)
	battle.begin()
	live.position_xz=Vector2(-6,4)
	live._update_view(.1,true)
	var focus:=Vector3(2,.5,4)
	live.cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	live.cam.size=9.
	live.cam.position=focus+Vector3(0,12,8)
	live.cam.look_at(focus)
	var id:=FIXTURE.deploy(live.battle_forge,2,Vector2(-4,4))
	var rig: Dictionary=live.build.records[id]
	ring=live.build.tower_range
	ring.present(live.build,rig,rig.node)
	await _zones(live)
	ring.hide()
	await _impacts()
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	print("COMBAT READABILITY zones, cancellation, materials, trails errors=",errors)
	quit(0 if errors.is_empty() else 1)
