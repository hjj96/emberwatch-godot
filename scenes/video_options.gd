extends RefCounted
## Shared title/pause preferences. Keep simulation, HUD coordinates and hit
## tests independent of the 3D render target and display mode.
const LENS = preload("res://scenes/frontier_lens.gd")
const MSAA := [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X]
const SCALES := [.7, .85, 1.0, 1.25]
const LIMITS := [0, 30, 60, 90, 120, 144, 165, 240]
const RESOLUTIONS := [Vector2i.ZERO, Vector2i(960,540), Vector2i(1280,720), Vector2i(1366,768),
	Vector2i(1440,810), Vector2i(1600,900), Vector2i(1920,1080), Vector2i(2560,1440), Vector2i(3840,2160)]
# Each row controls MSAA, render scale, effects, texture filtering and shadows.
const PRESETS := [[0,.7,0,0,0], [0,.85,1,1,1], [1,1.0,2,2,2], [2,1.25,2,2,2]]
static var msaa := Viewport.MSAA_2X
static var scale_3d := 1.0
static var textures := 2
static var shadows := 2
static var brightness := 100
static var sensitivity := 100
static var invert_y := false
static var dynamic_camera := true
static var vsync := true
static var max_fps := 0
static var fullscreen := true
static var resolution := Vector2i.ZERO
static var changed_display := false

static func _integer(config: ConfigFile, group: String, key: String, fallback: int, first: int, last: int) -> int:
	var value: Variant = config.get_value(group,key,fallback)
	return value if value is int and value>=first and value<=last else fallback

static func _flag(config: ConfigFile, group: String, key: String, fallback: bool) -> bool:
	var value: Variant = config.get_value(group,key,fallback)
	return value if value is bool else fallback

static func load_config(config: ConfigFile, window: Window) -> void:
	msaa = _integer(config,"graphics","msaa_3d",Viewport.MSAA_2X,Viewport.MSAA_DISABLED,Viewport.MSAA_4X)
	var saved: Variant = config.get_value("graphics","scaling_3d_scale",1.0)
	scale_3d = float(saved) if (saved is float or saved is int) and saved in SCALES else 1.0
	LENS.quality = _integer(config,"graphics","effects",LENS.Quality.CINEMA,0,LENS.Quality.CINEMA)
	textures = _integer(config,"graphics","textures",2,0,2)
	shadows = _integer(config,"graphics","shadows",2,0,2)
	brightness = _integer(config,"graphics","brightness",100,65,135)
	sensitivity = _integer(config,"input","sensitivity",100,20,250)
	invert_y = _flag(config,"input","invert_y",false)
	dynamic_camera = _flag(config,"input","dynamic_camera",true)
	vsync = _flag(config,"display","vsync",not OS.get_cmdline_args().has("--disable-vsync"))
	max_fps = _integer(config,"display","max_fps",0,0,240)
	if max_fps not in LIMITS: max_fps=0
	changed_display = config.has_section_key("display","fullscreen")
	var use_override := OS.get_cmdline_args().has("--windowed") or OS.get_cmdline_args().has("--resolution") or OS.get_cmdline_args().has("--fullscreen")
	fullscreen = window.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]
	resolution=Vector2i.ZERO
	if changed_display and not use_override:
		fullscreen=_flag(config,"display","fullscreen",fullscreen)
		var pixels: Variant=config.get_value("display","resolution",Vector2i.ZERO)
		if pixels is Vector2i and pixels in RESOLUTIONS: resolution=pixels
		apply_window(window)
	elif use_override:
		changed_display=false
	apply(window)

static func write(config: ConfigFile) -> void:
	config.set_value("graphics","msaa_3d",msaa)
	config.set_value("graphics","scaling_3d_scale",scale_3d)
	config.set_value("graphics","effects",LENS.quality)
	config.set_value("graphics","textures",textures)
	config.set_value("graphics","shadows",shadows)
	config.set_value("graphics","brightness",brightness)
	config.set_value("input","sensitivity",sensitivity)
	config.set_value("input","invert_y",invert_y)
	config.set_value("input","dynamic_camera",dynamic_camera)
	config.set_value("display","vsync",vsync)
	config.set_value("display","max_fps",max_fps)
	if changed_display:
		config.set_value("display","fullscreen",fullscreen)
		config.set_value("display","resolution",resolution)

static func quality() -> int:
	return PRESETS.find([msaa,scale_3d,LENS.quality,textures,shadows])

static func preset(index: int) -> void:
	var row: Array = PRESETS[index]
	msaa=row[0]
	scale_3d=row[1]
	LENS.quality=row[2]
	textures=row[3]
	shadows=row[4]

static func apply_window(window: Window) -> void:
	if DisplayServer.get_name()=="headless": return
	if fullscreen:
		window.mode=Window.MODE_FULLSCREEN
	else:
		window.mode=Window.MODE_WINDOWED
		var bounds := DisplayServer.screen_get_usable_rect(window.current_screen)
		var target := resolution if resolution!=Vector2i.ZERO else Vector2i(1440,810)
		var available := bounds.size-Vector2i(24,64)
		var ratio := minf(1,minf(float(available.x)/target.x,float(available.y)/target.y))
		window.size=Vector2i(Vector2(target)*maxf(.1,ratio))
		window.position=bounds.position+(bounds.size-window.size)/2

static func apply(window: Window) -> void:
	window.msaa_3d = msaa
	# Fullscreen uses the monitor's native timing. Render the chosen pixel
	# budget in 3D only, leaving menus and subtitles at native resolution.
	var factor := scale_3d
	if fullscreen and resolution!=Vector2i.ZERO and DisplayServer.get_name()!="headless":
		var screen := DisplayServer.screen_get_size(window.current_screen)
		if screen.x>0 and screen.y>0:
			factor*=minf(float(resolution.x)/screen.x,float(resolution.y)/screen.y)
	window.scaling_3d_scale = clampf(factor,.25,2.0)
	window.texture_mipmap_bias = [1.25,.5,0.0][textures]
	window.anisotropic_filtering_level = [0,2,4][textures]
	Engine.max_fps = max_fps
	if DisplayServer.get_name()!="headless":
		var mode := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode()!=mode: DisplayServer.window_set_vsync_mode(mode)
	window.get_tree().call_group(&"frontier_graphics",&"refresh_graphics")
