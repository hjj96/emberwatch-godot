extends SceneTree
## Rebuild the same bell into a Phoenix with real donors. Capture all three
## forge colours with EMBERWATCH_CAPTURE_DIR and a graphical display.
const SITE := Vector2(-4,4)
const DONOR := Vector2(0,6)
const INGREDIENTS := [1,5,11]
var errors := 0
var game: Node3D

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> bool:
	if not ok:
		errors += 1
		push_error("Fusion FX / "+message)
	return ok

func _capture(tag: String) -> void:
	var dir := OS.get_environment("EMBERWATCH_CAPTURE_DIR")
	if dir.is_empty() or DisplayServer.get_name()=="headless": return
	DirAccess.make_dir_recursive_absolute(dir)
	game._update_hud()
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(image.save_png(dir.path_join("fusion-"+tag+".png"))==OK,"save "+tag)

func _exercise() -> void:
	var forge: Node = game.battle_forge
	var fx: Node3D = forge.upgrade_fx
	game.position_xz = SITE+Vector2.DOWN*2.7
	game.pitch = .55
	game.yaw = 0
	game.distance = 6.1
	game._update_view(.016,true)
	forge.grant_card(67)
	var target: String = forge.place_card(67,SITE)
	if not _check(not target.is_empty(),"place bell"): return
	var previous := 0
	for i in INGREDIENTS.size():
		var tier := i+2
		var id: int = INGREDIENTS[i]
		forge.grant_card(id)
		var donor: String = forge.place_card(id,DONOR)
		if not _check(not donor.is_empty(),"place donor %d"%id): return
		if not _check(forge.fuse_rigs(target,donor),"fusion tier %d"%tier): return
		await process_frame
		var pulse = fx.pulses[0]
		if not _check(pulse.tier==tier and not pulse.parts.is_empty() and not pulse.etched.is_empty(),
				"missing transfer or reveal"): return
		var echo: MeshInstance3D = pulse.etched[0]
		var piece: MeshInstance3D = pulse.parts[0]
		_check(game.build.records.get(donor,{}).get("hp",0)==0 and piece.mesh!=null,"detached part")
		game.now += .18
		fx._process(.18)
		_check(fx.pieces>previous and fx.pieces*fx.LIMIT<=fx.solids.instance_count,"tier strokes")
		_check(fx.lights*fx.LIMIT<=fx.glows.instance_count,"light budget")
		previous = fx.pieces
		if DisplayServer.get_name()!="headless":
			var color: Color = fx.solids.get_instance_color(0)
			_check(color.to_rgba32()==fx.FUSION_TONES[tier].to_rgba32(),"tier colour")
		var pose := piece.global_transform
		fx._process(.34)
		_check(echo.material_override==pulse.overlay and piece.global_transform==pose,"frozen clock")
		await _capture("tier-%d-link"%tier)
		game.now += .13
		fx._process(.13)
		_check(piece.global_transform!=pose,"stationary part")
		game.now += .20
		fx._process(.20)
		_check(not piece.visible and not piece.mesh,"part outlived the transfer")
		await _capture("tier-%d-reveal"%tier)
		game.now += .5
		fx._process(.5)
		game.arcade_horde.tick()
		await process_frame
		_check(not is_instance_valid(echo) and not fx.is_processing(),"stale reveal")
	_check(fx.get_child_count()<=2+fx.MAX_PARTS,"transfer pool grew on successive fusions")

func _run() -> void:
	var fort: Node3D = load("res://scenes/fort.tscn").instantiate()
	root.add_child(fort)
	await process_frame
	fort._open_live()
	game = fort.session
	game.updating = false
	await _exercise()
	print("FUSION FX Frontier errors=",errors)
	fort._leave_live()
	await process_frame
	await fort.menu.stop_music_for_exit()
	quit(1 if errors else 0)
