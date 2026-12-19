extends RefCounted
## Four coordinated physical approaches, each broken into small, staggered companies.
const ORIGINS := [Vector2(-1,-20),Vector2(-21,3),Vector2(21,3),Vector2(1,24)]
const DIRECTIONS := [Vector2.UP,Vector2.LEFT,Vector2.RIGHT,Vector2.DOWN]
const ENTRANCES := [Vector2(-1,-7),Vector2(-9,3),Vector2(9,3),Vector2(1,11)]
const FLOORS := [28,24,24,24]
const FIRST := [.85,1.08,1.60,1.83]
const RANKS := [6,5,5,5]
const PALETTES := ["Moss","Crest","Slate","Ash","RedAsh","CreamCrest"]

static func opening() -> Dictionary:
	var queue: Array = []
	var id := 0
	for portal in range(4):
		for local in range(FLOORS[portal]):
			var row:=floori(float(local)/float(RANKS[portal]))
			var col: int=local%int(RANKS[portal])
			var file:=float(col)-(float(RANKS[portal])-1.0)*.5
			var lane:=file*1.52+(.44 if row%2==1 else -.44)+.26*sin(id*2.39)
			var crest:=1.0-pow(absf(lane)/6.5,2.0)
			var entry: Dictionary={"type":"orc","portal":portal,"rank":id,
				"tide_pack":portal*8+row,"tide_slot":absf(file),"tide_lane":lane,
				"tide_crest":crest,"startAt":float(FIRST[portal])+row*(.56 if portal%2==0 else .63)+.25*(1.0-crest)+.22*(.5+.5*sin(id*1.83)),
				"standard":id in [8,17,34,60,82],"step_phase":fposmod(id*2.399963,TAU),
				"bulk":.5+.5*sin(id*3.189+1.57),"tempo":.5+.5*sin(id*1.781),"pace":.5+.5*cos(id*2.17),
				"palette":PALETTES[(col*5+row*3+portal)%6]}
			if id in [21,54,78]:
				entry.type="champion"
			elif id in [19,44,69,94]:
				entry.mage=true
			elif id in [13,27,38,51,76,93]:
				entry.thrower=true
				entry.palette="Ash" if id%2==0 else "CreamCrest"
			queue.append(entry)
			id+=1
	queue.sort_custom(func(a,b): return a.startAt<b.startAt)
	return {"cap":100,"routes":[0,1,2,3],"queue":queue}

static func emergence(entry: Dictionary) -> Vector2:
	var index:=int(entry.portal)
	var axis: Vector2=DIRECTIONS[index]
	var side:=Vector2(-axis.y,axis.x)
	return ORIGINS[index]-axis*(.95+float(entry.tide_crest)*.9)+side*float(entry.tide_lane)*.99

static func wall_target(entry: Dictionary) -> Vector2:
	var index:=int(entry.portal)
	var axis: Vector2=DIRECTIONS[index]
	return ENTRANCES[index]+Vector2(-axis.y,axis.x)*float(entry.tide_lane)*1.13
