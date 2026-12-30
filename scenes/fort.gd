extends Node3D
## Frontier is the only playable map. All requests go through the same gate.
const MAIN = preload("res://scenes/main_mode.gd")
const LIVE = preload("res://scenes/live.gd")
var session: Node3D
var cam: Camera3D
var menu: Control
var viewport_lighting: WorldEnvironment
var sun: DirectionalLight3D

func _ready() -> void:
	_create_lighting()
	add_to_group(&"frontier_graphics")
	var canvas := CanvasLayer.new()
	add_child(canvas)
	menu = preload("res://scenes/title_menu.gd").new()
	canvas.add_child(menu)
	menu.setup()
	menu.launch_requested.connect(_open_live)
	menu.reopen()
	if not OS.has_feature("editor"): return
	var args := OS.get_cmdline_user_args()
	if args.has("--verify") or args.has("--verify-title-menu") or args.has("--verify-live"):
		load("res://tests/verify_mode_parity.gd").verify.call_deferred(self)
	elif args.has("--verify-orc-motion") or args.has("--capture-orc-motion"):
		load("res://tests/orc_pose_qa.gd").run.call_deferred(self,args.has("--capture-orc-motion"))

func refresh_graphics() -> void:
	sun.shadow_enabled=preload("res://scenes/video_options.gd").shadows>0

func _create_lighting() -> void:
	viewport_lighting = preload("res://scenes/fort_atmosphere.gd").new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#99a8ad")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#d6dfdd")
	env.ambient_light_energy = 0.66
	viewport_lighting.environment = env
	add_child(viewport_lighting)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-49, -30, 0)
	sun.light_color = Color("#ffdfae")
	sun.light_energy = 0.94
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 55
	sun.shadow_opacity = .88
	add_child(sun)
	cam = Camera3D.new()
	# Change focal length to preserve the orbit, central ray and collision checks.
	cam.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(55.0) * .5) / MAIN.WORLD_VIEW_SCALE))
	cam.far = 275
	cam.current = true
	add_child(cam)

func _close_live() -> void:
	if is_instance_valid(session):
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		session.arcade_horde.restore_light()
		remove_child(session)
		session.queue_free()
		session = null
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _open_live(id: String = MAIN.MAP_ID, mode: String = MAIN.ID) -> void:
	if id != MAIN.MAP_ID or mode != MAIN.ID: return
	_close_live()
	session = LIVE.new()
	add_child(session)
	session.return_to_menu.connect(_leave_live)
	session.restart_fort.connect(_restart_fort.bind(session,id),CONNECT_DEFERRED)
	session.open(id,cam,true,mode,sun,viewport_lighting.environment)
	menu.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _restart_fort(_staged: bool, requester: Node3D, id: String) -> void:
	# Ignore deferred requests from the previous run after Escape or a restart.
	if is_instance_valid(requester) and requester == session:
		_open_live(id)

func _leave_live() -> void:
	_close_live()
	menu.reopen()

func _live_key(g: Node3D, code: int) -> void:
	var key := InputEventKey.new()
	key.physical_keycode=code
	key.pressed=true
	g.updating=true
	g._unhandled_input(key)
	g.updating=false

func _rune_fixture(g: Node3D, at: Vector2, kind := "champion") -> Dictionary:
	g.siege._spawn({"type":kind,"portal":0})
	var foe: Dictionary=g.siege.enemies.back()
	foe.id+=":probe-%d"%g.siege.enemies.size()
	foe.at=at
	foe.goal=at
	foe.stun=300.0
	return foe
