extends SceneTree
## Launch via title buttons, on both maps; use real gameplay keys for mode transitions and stone handling.
var failures: PackedStringArray = []
var prior_graphics: Array = []

func _initialize() -> void: call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
		push_error(message)

func _check_solo(g: Node3D,tag: String) -> void:
	check(not is_instance_valid(g.get("garrison")) and not is_instance_valid(g.get("hired_builders")),tag+"NPC controllers loaded")
	check(not is_instance_valid(g.crew.model) and not is_instance_valid(g.companion),tag+"guest actor loaded in single player")
	for node in g.terrain.find_children("Camp watch*","Node3D",true,false):
		check(not node.is_visible_in_tree(),tag+"a baked camp guard is visible")

func _legal_basket(g: Node3D) -> Vector2:
	for z in range(-12,13,2):
		for x in range(-12,13,2):
			var p:=Vector2(x,z)
			g.position_xz=p+Vector2.DOWN*2.35
			if g.build._blueprint_reason(g.build.snap("stoneBasket",p,0))=="": return p
	return Vector2.INF

func _material_signature(g: Node3D) -> Array:
	var grass: Node3D=g.terrain.get_node_or_null("Meadow")
	if not grass or not grass.get_child_count(): return []
	var batch: MultiMeshInstance3D=grass.get_child(0)
	var tips: ShaderMaterial=batch.multimesh.mesh.surface_get_material(0)
	var count:=0
	for tile in grass.get_children(): count+=tile.multimesh.instance_count
	for row in g.terrain.find_children("*","MeshInstance3D",true,false):
		if String(row.name).replace("_"," ")=="Stoneborn worn earth" and row.material_override is ShaderMaterial:
			return [row.material_override.shader.resource_path,tips.shader.resource_path,count,g.cam.fov,g.motion_keys.size(),g.actor.scene_file_path]
	return []

func _capture(g: Node3D,map_id: String,mode: String) -> void:
	var dest:=OS.get_environment("EMBERWATCH_PARITY_CAPTURE")
	if dest.is_empty(): return
	# Fixed hero/camera pose on the real terrain with the real environment/HUD.
	g.position_xz=Vector2(g.data.meta.players.host.x,g.data.meta.players.host.z)
	g._update_view(.016,true)
	g._update_hud()
	await RenderingServer.frame_post_draw
	var frame: Image=root.get_texture().get_image()
	check(frame and frame.save_png(dest.path_join(map_id+"-"+mode+".png"))==OK,map_id+"/"+mode+": image capture")

func _run() -> void:
	var fort: Node3D=load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	for map_id: String in ["compact","frontier"]:
		var old_errors:=failures.size()
		fort.menu.map_buttons[map_id].pressed.emit()
		prior_graphics=[]
		var field_baseline:=0
		for mode: String in ["normal","creator","fort_test"]:
			var tag:=map_id+"/"+mode+": "
			# Prior optional overhead drill must not affect any of the three main choices.
			fort.menu.find_child("OrcTide",true,false).pressed.emit()
			check(fort.cam.projection==Camera3D.PROJECTION_ORTHOGONAL,tag+"missing tactical camera")
			fort._live_key(fort.session,KEY_ESCAPE)
			await process_frame
			fort.menu.mode_buttons[mode].pressed.emit()
			var g: Node3D=fort.session
			g.updating=false
			check(g.map_id==map_id and g.cam.projection==Camera3D.PROJECTION_PERSPECTIVE,tag+"wrong map or camera")
			var sig:=_material_signature(g)
			check(sig.size()==6 and int(sig[2])>0 and int(sig[4])==6,tag+"missing shared grass/terrain/actor rig")
			if mode=="normal": prior_graphics=sig
			check(prior_graphics==sig,tag+"terrain, grass, camera or animation rig differs")
			var b: Node3D=g.build
			var stones: Node3D=g.field_stones
			var before_stock: Dictionary=g.stock.duplicate()
			_check_solo(g,tag)
			var rocks:=stones.sources.size() as int
			check(rocks>0,tag+"no throwable stone sources")
			if mode=="normal":
				field_baseline=rocks
				check(not g.creator and not g.fort_test and b.records.is_empty(),tag+"bad campaign start")
			elif mode=="creator":
				check(g.creator and not g.fort_test and b.records.is_empty() and rocks==field_baseline,tag+"unclear editing space or missing fields")
			else:
				check(g.fort_test and not g.creator and b.records.size()>=70,tag+"missing test fortress")
			fort._live_key(g,KEY_F11)
			check(b.selected=="stoneBasket",tag+"F11 did not select basket")
			var basket: Dictionary={}
			if mode=="fort_test":
				for item in b.records.values():
					if item.type=="stoneBasket":
						basket=item
						break
			else:
				var p:=_legal_basket(g)
				check(p!=Vector2.INF,tag+"no legal basket slot")
				if p!=Vector2.INF and mode=="normal":
					var draft: String=b.stake_blueprint("stoneBasket",p,0)
					check(not draft.is_empty() and b.records.is_empty() and g.stock==before_stock,tag+"should place unfunded draft")
					if not draft.is_empty():
						var wallet: Dictionary=b.price("stoneBasket").duplicate()
						b.contribute_blueprint(draft,wallet,20)
						check(not b.blueprints.has(draft) and int(wallet.wood)==0 and int(wallet.stone)==0,tag+"basket funding didn't match price")
				elif p!=Vector2.INF:
					check(not b.place("stoneBasket",p,0).is_empty() and g.stock==before_stock,tag+"free build")
				if not b.records.is_empty(): basket=b.records.values()[0]
			check(basket.get("type","")=="stoneBasket",tag+"no playable basket")
			if not basket.is_empty():
				g.position_xz=Vector2(basket.x,basket.z)
				# Check actual shared stock and controls, including refused third stone.
				var initial:=int(basket.ammo)
				fort._live_key(g,KEY_N)
				fort._live_key(g,KEY_N)
				fort._live_key(g,KEY_N)
				check(stones.carried==2 and int(basket.ammo)==initial-2,tag+"pickup capacity/stock")
				stones.carried=0
				basket.ammo=0
				var debit:=int(g.stock.stone)
				fort._live_key(g,KEY_I)
				check(int(basket.ammo)==2 and int(g.stock.stone)==debit-(0 if mode=="creator" else 1),tag+"basket refill")
				if mode=="creator":
					var save: Dictionary=g.creator.storage.capture()
					check(g.creator.storage.apply(save),tag+"basket layout roundtrip")
					basket=b.records.values()[0]
					var slot: Node3D=basket.node.find_child("BasketSlot2*",true,false)
					check(int(basket.ammo)==2 and slot!=null and not slot.visible,tag+"basket model stock after load")
			fort._live_key(g,KEY_ENTER)
			check(g.siege.phase=="wave",tag+"wave didn't start")
			_check_solo(g,tag+"wave ")
			if mode=="fort_test":
				check(g.siege.opening.queue.size()>=90,tag+"lost mass siege")
			if not stones.sources.is_empty():
				var source: Dictionary=stones.sources[0]
				g.position_xz=Vector2(source.x,source.z)
				fort._live_key(g,KEY_N)
				check(not source.ready and not source.mesh.visible and stones.carried==1,tag+"N did not pick up a ground stone")
				g.position_xz=Vector2.ZERO
				g._update_view(.016,true)
				fort._live_key(g,KEY_Y)
				check(not stones.windup.is_empty(),tag+"Y didn't wind up")
				var launches_before: int=g.events.filter(func(e): return e.kind=="crewStoneLaunch").size()
				for i in range(20):
					g.now+=.04
					stones.tick(.04)
				check(stones.carried==0 and g.events.filter(func(e): return e.kind=="crewStoneLaunch").size()==launches_before+1,tag+"Y didn't release a projectile")
				if mode=="creator":
					fort._live_key(g,KEY_BACKSPACE)
					check(g.siege.phase=="prep" and source.ready and source.mesh.visible and stones.carried==0 and stones.projectiles.is_empty(),tag+"sandbox trial leaked stock or objects")
					_check_solo(g,tag+"after trial ")
					fort._live_key(g,KEY_ENTER)
					_check_solo(g,tag+"second trial ")
			await _capture(g,map_id,mode)
			fort._live_key(g,KEY_ESCAPE)
			await process_frame
		print("MODE PARITY ",map_id," solo/grass/rig/camera/shared controls/menu+trial checked, field stones=",field_baseline,", ok=",failures.size()==old_errors)
	quit(0 if failures.is_empty() else 1)
