extends SceneTree
## Set EMBERWATCH_CAPTURE_DIR for close-ups at normal gameplay camera angles.
const SITE := Vector2(-4,4)
var game: Node3D
var forge: Node
var fx: Node3D
var rig: Dictionary
var errors := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		push_error("Forge upgrade FX / "+message)
		errors += 1

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	DirAccess.make_dir_recursive_absolute(dir)
	game._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(dir.path_join("upgrade-"+tag+".png"))==OK,"save "+tag)

func _advance(dt: float) -> void:
	game.now += dt
	fx._process(dt)

func _check_pulse(kind: String) -> void:
	var life: float = fx.LIFE[kind]
	_check(fx.is_processing() and life>=.6 and life<=.9,kind+" duration")
	_advance(life*.32)
	_check(fx.solids.visible_instance_count>0 and fx.glows.visible_instance_count>0,kind+" empty batches")
	_check(fx.pulses[0].kind==kind and fx.pulses[0].key==rig.id,kind+" wrong tower or effect")
	var origin: Vector3 = fx.pulses[0].origin
	_check(Vector2(origin.x,origin.z).is_equal_approx(SITE),kind+" misplaced effect")
	# The dummy rendering server does not store individual MultiMesh transforms.
	var rendered := DisplayServer.get_name()!="headless"
	var pose: Transform3D = fx.solids.get_instance_transform(0) if rendered else Transform3D.IDENTITY
	if rendered:
		_check(Vector2(pose.origin.x,pose.origin.z).distance_to(SITE)<2,kind+" misplaced ring")
		# Compatibility packs instance colors at reduced precision.
		var color: Color = fx.solids.get_instance_color(0)
		_check(color.to_rgba32()==fx.TONES[kind].to_rgba32(),kind+" wrong color "+color.to_html())
	var pieces: int = fx.pieces
	fx._process(.5)
	_check(fx.pieces==pieces and (not rendered or fx.solids.get_instance_transform(0)==pose),kind+" drift on a frozen clock")
	await _capture(kind)
	_advance(life*.42)
	if rendered: _check(fx.solids.get_instance_transform(0)!=pose,kind+" static effect")
	_advance(life*.30)
	_check(not fx.is_processing() and fx.solids.visible_instance_count==0 and fx.glows.visible_instance_count==0,kind+" stale graphics")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	game = fort.session
	game.updating = false
	game.position_xz = SITE+Vector2.DOWN*2.7
	game.pitch = .43
	game.yaw = 0
	game.distance = 6.1
	game._update_view(.016,true)
	forge = game.battle_forge
	fx = forge.upgrade_fx
	var solids: MultiMesh = fx.solids
	var glows: MultiMesh = fx.glows
	forge.grant_card(1,2)
	forge.grant_card(3)
	var tower: String = forge.place_card(1,SITE)
	if tower.is_empty():
		push_error("Could not place upgrade test tower")
		quit(1)
		return
	rig = game.build.records[tower]
	_check(not fx.is_processing(),"ordinary placement triggered a level")
	_check(not forge.apply_boost(tower,{"stat":"level"}) and not fx.is_processing(),"unowned card flashed")
	_check(preload("res://tests/tower_fixture.gd").upgrade(forge,tower),"valid level rejected")
	await _check_pulse("level")
	var model: Node3D = rig.node
	var material: Material = model.find_children("*","MeshInstance3D",true,false)[0].get_active_material(0)
	for stat: String in ["damage","rate","range","size"]:
		var card := {"stat":stat,"percent":100 if stat in ["range","size"] else 25}
		forge.grant_boost(card)
		_check(not forge.apply_boost(tower,card.duplicate()) and not fx.is_processing(),"stale card flashed")
		_check(forge.apply_boost(tower,card),"valid boost rejected")
		await _check_pulse(stat)
	# +100% range is only the first card. Each remaining legal step
	# still deserves a pulse, including the one that reaches x3.
	for total in [150,175,200]:
		var more:={"stat":"range","percent":100}
		forge.grant_boost(more)
		_check(forge.apply_boost(tower,more) and rig.boosts.range==total,"range step %d"%total)
		await _check_pulse("range")
	var capped := {"stat":"range","percent":55}
	forge.grant_boost(capped)
	_check(not forge.apply_boost(tower,capped) and not fx.is_processing(),"capped stat flashed")
	_check(model==rig.node and material==model.find_children("*","MeshInstance3D",true,false)[0].get_active_material(0),"boost changed model material")
	for i in 12:
		var card := {"stat":"damage","percent":10}
		forge.grant_boost(card)
		_check(forge.apply_boost(tower,card),"repeated boost failed")
		_advance(.025)
	_check(fx.solids==solids and fx.glows==glows and fx.get_child_count()==2,"repeated use allocated another batch")
	_check(fx.pieces<=solids.instance_count/fx.LIMIT,"duplicate pulse on same tower")
	rig.hp = 0
	_advance(.02)
	_check(not fx.is_processing() and fx.pieces==0,"destroyed tower retained graphics")
	print("FORGE UPGRADE FX Frontier checks=",checks," errors=",errors)
	fort._leave_live()
	await process_frame
	quit(1 if errors else 0)
