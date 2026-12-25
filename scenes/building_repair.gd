extends RefCounted
## One held action per player. Progress belongs to the actual model, so
## switching targets never transfers time (or a final strike) to a neighbour.
const FX = preload("res://scenes/repair_effects.gd")
const SECONDS := 5.0
const PERIOD := .50
const CONTACT := .30
const SAVED := &"_repair_progress"
const EPS := .000001

var hammer = preload("res://scenes/repair_hammer.gd").new()
var id := ""
var guest: bool
var model: Node3D
var clock := 0.0
var credit := 0.0
var rate := 0.0
var capacity := 0
var expected := 0

func _init(second_player := false) -> void:
	guest = second_player

func begin(row: Dictionary) -> bool:
	if id!="" or row.is_empty() or row.hp<=0 or row.hp>=row.max_hp: return false
	id = row.id
	model = row.node
	capacity = row.max_hp
	expected = row.hp
	var saved: Dictionary = model.get_meta(SAVED,{})
	if saved.get("hp",-1)==expected and saved.cap==capacity:
		clock = saved.clock
		credit = saved.credit
		rate = saved.rate
	else:
		clock = 0.0
		credit = 0.0
		rate = (capacity-expected)/SECONDS
	model.remove_meta(SAVED)
	return true

func stop(game: Node3D, finished := false) -> void:
	if id=="": return
	if is_instance_valid(model) and expected<capacity:
		model.set_meta(SAVED,{"hp":expected,"cap":capacity,"clock":clock,"credit":credit,"rate":rate})
	hammer.stop(game)
	if finished: game.crosshair.finish_repair(guest)
	else: game.crosshair.set_repair(guest,-1.0)
	id = ""
	model = null

func advance(game: Node3D, row: Dictionary, dt: float) -> void:
	if id=="": return
	if row.get("id","")!=id or not is_instance_valid(model) or row.node!=model or \
			row.hp<=0 or row.hp>=row.max_hp or row.max_hp!=capacity:
		stop(game)
		return

	# Apply only earned HP. Incoming hits still count, even on the last tick.
	if row.hp!=expected:
		rate = maxf(rate,(capacity-row.hp)/SECONDS)
	credit += dt*rate
	var gain := floori(credit+EPS)
	credit -= gain
	row.hp = mini(capacity,row.hp+gain)
	expected = row.hp

	var first := floori((clock-CONTACT+EPS)/PERIOD)
	clock += dt
	var last := floori((clock-CONTACT+EPS)/PERIOD)
	hammer.update(game,row,fposmod(clock,PERIOD)/PERIOD,guest)
	for i in range(first,last):
		game.events.append({"kind":"repairHit","id":id,"crew":guest})
		FX.play(game,row,false,guest,hammer.face_position())
	if expected==capacity:
		game.events.append({"kind":"repaired","id":id,"hp":expected,"crew":guest,"cost":0})
		FX.play(game,row,true,guest)
		stop(game,true)
		return

	var at := Vector2(0,26)
	if guest:
		var point := FX.contact(game,row,true)+Vector3.UP*.66
		if game.cam.is_position_behind(point):
			game.crosshair.set_repair(true,-1.0)
			return
		at = game.cam.unproject_position(point)-game.aim_pixel()
	game.crosshair.set_repair(guest,(expected+credit)/capacity,at)
