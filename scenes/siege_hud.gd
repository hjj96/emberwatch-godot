extends PanelContainer
## A glanceable objective band. Actor inventory and key prompts stay separate.
const CARVED: Font = preload("res://assets/ember-hewn.ttf")
const INK:=Color("#fff0db")
const MUTED:=Color("#d4beb4")
const AMBER:=Color("#edb06e")
const ALERT:=Color("#ffa199")
const SAFE:=Color("#aeddaf")
var title: Label
var fire_text: Label
var cue: Label
var bar: ProgressBar
var fill: StyleBoxFlat

func setup() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left=-195
	offset_right=195
	offset_top=18
	var back:=_box(Color("#150f19ee"),8)
	back.border_color=Color("#886448")
	back.set_border_width_all(1)
	back.content_margin_left=15
	back.content_margin_right=15
	back.content_margin_top=8
	back.content_margin_bottom=8
	add_theme_stylebox_override("panel",back)
	var rows:=VBoxContainer.new()
	rows.mouse_filter=Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation",4)
	add_child(rows)
	var line:=HBoxContainer.new()
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation",16)
	rows.add_child(line)
	title=_label(19,INK)
	title.uppercase=true
	title.add_theme_font_override("font",CARVED)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.add_child(title)
	fire_text=_label(16,AMBER)
	line.add_child(fire_text)
	bar=ProgressBar.new()
	bar.custom_minimum_size.y=7
	bar.show_percentage=false
	bar.mouse_filter=Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background",_box(Color("#413137"),4))
	fill=_box(AMBER,4)
	bar.add_theme_stylebox_override("fill",fill)
	rows.add_child(bar)
	cue=_label(15,MUTED)
	cue.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	rows.add_child(cue)

func _box(color: Color,radius: int) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	return style

func _label(px: int,color: Color) -> Label:
	var label:=Label.new()
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",color)
	return label

func update_state(g: Node3D) -> void:
	var raid: Node3D=g.siege
	var phase: String=raid.phase
	var total: int=raid.opening.queue.size()
	var fire_ratio:=clampf(float(raid.fire)/maxf(1.0,float(raid.campaign.maxFire)),0.0,1.0)
	var danger:=fire_ratio<=.25 and phase in ["prep","wave"]
	var free_build: bool=g.creator!=null and phase=="prep"
	var tint:=ALERT if danger or phase=="lose" else AMBER
	fire_text.visible=not free_build
	bar.visible=not free_build
	fire_text.text="Костёр  %d%%"%roundi(fire_ratio*100.0)
	fire_text.add_theme_color_override("font_color",tint)
	bar.value=fire_ratio*100.0
	fill.bg_color=tint
	var tactical: bool=g.tactical_siege()
	var first: String=raid._portal_name(int(raid.opening.queue[0].portal)) if total else "—"
	var cue_color:=MUTED
	match phase:
		"prep":
			title.text="Creator" if g.creator else ("Орда орков" if g.fort_test.orc_tide else "Тест форта") if g.fort_test else "Волна %d"%raid.wave
			if g.creator:
				cue.text="Свободная стройка  ·  Enter — испытание"
			elif g.fort_test:
				cue.text="Enter — начать осаду" if g.fort_test.staged else "Запуск осады…"
			else:
				cue.text="Орда: %d  ·  %s  ·  Enter — начать"%[total,first]
		"wave":
			var mode_name: String="Испытание" if g.creator else ("Орда орков" if g.fort_test.orc_tide else "Тест форта") if g.fort_test else "Волна %d"%raid.wave
			title.text="%s   ·   %d/%d"%[mode_name,raid.kills,total]
			if tactical:
				var count: Array=g.fort_test.fronts
				cue.text="С %d   ·   З %d   ·   В %d   ·   Ю %d"%[count[0],count[1],count[2],count[3]]
				cue_color=ALERT if danger else AMBER
			elif raid.warning!="" and raid.elapsed<raid.warning_until:
				cue.text=raid.warning
				cue_color=ALERT
			elif not raid.first_shot and raid.first_rig!="":
				cue.text="Q — первый залп  ·  "+first
			elif danger:
				cue.text="Костёр под угрозой"
				cue_color=ALERT
			elif g.creator:
				cue.text="Backspace — закончить испытание"
			else:
				cue.text="Защити костёр  ·  "+first
		"done":
			var won: bool=g.fort_test and g.fort_test.status=="victory"
			title.text="Форт устоял" if won else "Костёр пал"
			cue_color=SAFE if won else ALERT
			cue.text="Отбито %d/%d  ·  Backspace — повторить"%[raid.kills,total]
		_:
			title.text="Костёр погас"
			cue.text="Волна %d  ·  Esc — меню"%raid.wave
			cue_color=ALERT
	cue.add_theme_color_override("font_color",cue_color)
