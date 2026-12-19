extends RefCounted
## One advancing army rather than a hundred single-file path followers.
## All enemies are the existing playable raid actors; no crowd stand-ins.
const FILES := 10
const RANKS := 10
const START := .85

static func opening() -> Dictionary:
	var queue: Array = []
	for row in RANKS:
		for col in FILES:
			var id := row * FILES + col
			var lane := (float(col)-4.5)*1.52 + (.44 if row%2==1 else -.44)
			lane += .16*sin(id*2.39)
			var crest := 1.0-pow(absf(lane)/8.0,2.0)
			var entry := {"type":"orc","portal":0,"rank":id,"tide_lane":lane,
				"tide_crest":crest,"startAt":START+row*.54 + .23*(1.0-crest) + .13*(.5+.5*sin(id*1.83)),
				"standard":id in [13,26,45,65,84], "step_phase":fposmod(id*2.399963,TAU),
				"bulk":.5+.5*sin(id*3.189+1.57), "tempo":.5+.5*sin(id*1.781),"pace":.5+.5*cos(id*2.17),
				"palette":["Moss","Crest","Slate","Ash","RedAsh","CreamCrest"][(col*5+row*3+floori(col*.35))%6]}
			if id in [21,54,78]:
				entry.type="champion"
			elif id in [43,60,72,87]:
				entry.mage=true
			elif id in [27,38,51,64,76,93]:
				entry.thrower=true
				entry.palette="Ash" if id%2==0 else "CreamCrest"
			queue.append(entry)
	queue.sort_custom(func(a,b): return a.startAt<b.startAt)
	return {"cap":FILES*RANKS,"routes":[0],"queue":queue}

## The crest curves towards the fort, so outer files don't read as a grid.
static func emergence(origin: Vector2, axis: Vector2, side: Vector2, entry: Dictionary) -> Vector2:
	return origin - axis*(2.5+float(entry.tide_crest)*.9) + side*float(entry.tide_lane)*.78

static func wall_target(axis: Vector2, side: Vector2, entry: Dictionary) -> Vector2:
	return axis*7.0 + side*float(entry.tide_lane)*1.08
