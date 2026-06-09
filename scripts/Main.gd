extends Node2D

# ═══════════════════════════════════════════════════════════════════
#  CAZA BACTERIAS — Nivel 1
#  Antibióticos reales vs Bacterias reales
#  Viewport: 1080 × 1920 (portrait)
# ═══════════════════════════════════════════════════════════════════

const VW        := 1080.0
const VH        := 1920.0
const HUD_H     := 130.0
const CTRL_Y    := 1620.0
const CTRL_H    := 300.0
const PLAYER_Y  := CTRL_Y - 110.0
const PLAYER_SPD:= 740.0
const SHOT_SPD  := 1500.0
const SHOT_CD   := 0.18

# ── Bacterias ────────────────────────────────────────────────────────
const BAC_ROWS  := 3
const BAC_COLS  := 5
const BAC_START := Vector2(130.0, HUD_H + 150.0)
const BAC_SEP   := Vector2(168.0, 168.0)
const BAC_RADIUS:= 60.0
const BAC_SPD_BASE := 220.0
const BAC_SPD_MAX  := 620.0
const BAC_ACCEL    := 24.0
const BAC_DROP     := 64.0
const BAC_WOBBLE_A := 16.0
const BAC_WOBBLE_F := 2.0

# ── Textures ─────────────────────────────────────────────────────────
const PLAYER_TEX   := preload("res://assets/antibiotic-man.png")
const BACTERIA_TEX := preload("res://assets/Bacteria1.png")
const MENU_TEX     := preload("res://assets/CAZA.png")
const STOMACH_TEX  := preload("res://assets/ESTOMAGO.png")

# ═══════════════════════════════════════════════════════════════════
#  SISTEMA DE ANTIBIÓTICOS Y BACTERIAS — NIVEL 1
# ═══════════════════════════════════════════════════════════════════
#  Fila 0 → Streptococcus     → se cura con AMOXICILINA    (🔴)
#  Fila 1 → M. pneumoniae     → se cura con AZITROMICINA   (🟢)
#  Fila 2 → E. coli           → se cura con CIPROFLOXACINO (🔵)
# ═══════════════════════════════════════════════════════════════════

const MED_NAMES: Array = [
	"Amoxicilina",
	"Azitromicina",
	"Ciprofloxacino",
]
const MED_SHORT: Array = ["Amoxic.", "Azitro.", "Cipro."]
const MED_COLORS: Array = [
	Color(1.00, 0.12, 0.12),
	Color(0.08, 0.92, 0.08),
	Color(0.10, 0.45, 1.00),
]

const BAC_NAMES: Array = [
	"Streptococcus",
	"M. pneumoniae",
	"E. coli",
]
const BAC_SHORT: Array = ["Strepto.", "M. pneum.", "E. coli"]
const BAC_TINTS: Array = [
	Color(1.00, 0.35, 0.35),
	Color(0.35, 1.00, 0.35),
	Color(1.00, 0.92, 0.18),
]

# ── Estado ────────────────────────────────────────────────────────────
var player:     Area2D
var bg_sprite:  Sprite2D
var menu_layer: CanvasLayer
var hud_layer:  CanvasLayer

var bacteria   := []   # {node, type, flash, resist, base_y}
var shots      := []   # {node, med}
var particles  := []   # {pos, vel, life, max_life, color, size}

var bac_dir    := 1.0
var bac_speed  := BAC_SPD_BASE
var wobble_t   := 0.0
var shot_timer := 0.0

var score      := 0
var health     := 3
var cur_med    := 0
var started    := false
var over       := false
var paused     := false
var killed     := 0

# ── HUD ──────────────────────────────────────────────────────────────
var lbl_score:   Label
var lbl_health:  Label
var lbl_center:  Label
var lbl_med:     Label
var dot_med:     ColorRect
var pause_root:  Control

# ── Táctil ───────────────────────────────────────────────────────────
var l_held := false
var r_held := false

# ════════════════════════════════════════════════════════════════════
func _ready() -> void:
	if OS.get_name() in ["Windows", "macOS", "Linux", "FreeBSD"]:
		get_window().size = Vector2i(540, 960)
	_setup_bg()
	_setup_player()
	_setup_hud()
	_setup_pause_overlay()
	_setup_touch_controls()
	_show_menu()

# ════════════════════════════════════════════════════════════════════
func _process(delta: float) -> void:
	if not started or over or paused:
		return
	wobble_t  += delta
	shot_timer = maxf(shot_timer - delta, 0.0)
	_move_player(delta)
	_update_shots(delta)
	_update_bacteria(delta)
	_check_collisions()
	_update_particles(delta)
	_tick_flash(delta)
	_refresh_hud()
	queue_redraw()
	if bacteria.is_empty():
		_end_round(true)

# ════════════════════════════════════════════════════════════════════
#  INPUT
# ════════════════════════════════════════════════════════════════════
func _unhandled_input(event: InputEvent) -> void:
	if not started or over or paused: return
	if event is InputEventMouseMotion: return
	if event is InputEventMouseButton:
		if (event as InputEventMouseButton).pressed: _shoot()
		return
	if event is InputEventScreenTouch:
		if (event as InputEventScreenTouch).pressed: _shoot()
		return
	if event.is_action_pressed("ui_accept"):       _shoot()
	if event.is_action_just_pressed("ui_focus_next"): _change_med()
	if event.is_action_just_pressed("ui_cancel"):  _toggle_pause()

# ════════════════════════════════════════════════════════════════════
#  FONDO
# ════════════════════════════════════════════════════════════════════
func _setup_bg() -> void:
	bg_sprite = get_node_or_null("Background") as Sprite2D
	if bg_sprite == null:
		bg_sprite = Sprite2D.new(); bg_sprite.name = "Background"; add_child(bg_sprite)
	bg_sprite.texture  = STOMACH_TEX
	bg_sprite.position = Vector2(VW, VH) * 0.5
	bg_sprite.z_index  = -10
	bg_sprite.scale    = _fit_scale(STOMACH_TEX.get_size(), Vector2(VW, VH))

# ════════════════════════════════════════════════════════════════════
#  JUGADOR
# ════════════════════════════════════════════════════════════════════
func _setup_player() -> void:
	player = get_node_or_null("Antibiotico") as Area2D
	if player == null:
		player = Area2D.new(); player.name = "Antibiotico"; add_child(player)
		var spr    := Sprite2D.new(); spr.texture = PLAYER_TEX; spr.scale = Vector2(2.1, 2.1)
		player.add_child(spr)
		var sh := CollisionShape2D.new(); var rc := RectangleShape2D.new()
		rc.size = Vector2(112, 152); sh.shape = rc; player.add_child(sh)
	player.position = Vector2(VW * 0.5, PLAYER_Y)
	player.hide()

# ════════════════════════════════════════════════════════════════════
#  HUD — barra superior + guía antibióticos + zona inferior
# ════════════════════════════════════════════════════════════════════
func _setup_hud() -> void:
	hud_layer = get_node_or_null("HudLayer") as CanvasLayer
	if hud_layer == null:
		hud_layer = CanvasLayer.new(); hud_layer.name = "HudLayer"; add_child(hud_layer)

	# Fondo barra superior
	var top_bar := ColorRect.new()
	top_bar.color = Color(0, 0, 0, 0.60)
	top_bar.size  = Vector2(VW, HUD_H)
	hud_layer.add_child(top_bar)

	lbl_score  = _mk_lbl(hud_layer, "ScoreLabel",
		Vector2(20, 20), Vector2(360, 80), 44, Color.WHITE)
	lbl_health = _mk_lbl(hud_layer, "HealthLabel",
		Vector2(640, 20), Vector2(420, 80), 44, Color(1, 0.3, 0.3))
	lbl_health.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# ── Guía de referencia: qué antibiótico mata qué bacteria ──────────
	# Panel translúcido justo bajo la barra superior
	var guide_panel := ColorRect.new()
	guide_panel.name  = "GuidePanel"
	guide_panel.color = Color(0, 0, 0, 0.50)
	guide_panel.position = Vector2(0, HUD_H)
	guide_panel.size     = Vector2(VW, 126)
	hud_layer.add_child(guide_panel)

	# 3 columnas: una por bacteria/antibiótico
	var guide_data := [
		["Strepto.", "Amoxicilina",    MED_COLORS[0], BAC_TINTS[0]],
		["M.pneum.", "Azitromicina",   MED_COLORS[1], BAC_TINTS[1]],
		["E. coli",  "Ciprofloxacino", MED_COLORS[2], BAC_TINTS[2]],
	]
	var col_w := VW / 3.0
	for i in range(3):
		var gd: Array = guide_data[i]
		var bx: float = col_w * i

		# Punto de color de la bacteria
		var dot_b := ColorRect.new()
		dot_b.color    = gd[3] as Color
		dot_b.size     = Vector2(22, 22)
		dot_b.position = Vector2(bx + 14, HUD_H + 12)
		hud_layer.add_child(dot_b)

		# Nombre bacteria
		var lb := Label.new()
		lb.text     = gd[0]
		lb.position = Vector2(bx + 42, HUD_H + 8)
		lb.size     = Vector2(col_w - 46, 36)
		_mlbl(lb, 28, gd[3] as Color)
		hud_layer.add_child(lb)

		# Flecha → antibiótico
		var arrow := Label.new()
		arrow.text     = "→ " + gd[1]
		arrow.position = Vector2(bx + 14, HUD_H + 48)
		arrow.size     = Vector2(col_w - 18, 64)
		_mlbl(arrow, 26, gd[2] as Color)
		hud_layer.add_child(arrow)

	# ── Zona de controles inferior ─────────────────────────────────────
	var ctrl_bar := ColorRect.new()
	ctrl_bar.color    = Color(0, 0, 0, 0.52)
	ctrl_bar.position = Vector2(0, CTRL_Y)
	ctrl_bar.size     = Vector2(VW, CTRL_H)
	hud_layer.add_child(ctrl_bar)

	# Antibiótico actual (nombre completo + punto de color)
	lbl_med = _mk_lbl(hud_layer, "MedLabel",
		Vector2(20, CTRL_Y + 8), Vector2(800, 72), 40, MED_COLORS[0])

	dot_med          = ColorRect.new()
	dot_med.name     = "MedDot"
	dot_med.size     = Vector2(56, 56)
	dot_med.position = Vector2(VW - 76, CTRL_Y + 10)
	dot_med.color    = MED_COLORS[0]
	hud_layer.add_child(dot_med)

	# Mensaje central (victoria / derrota)
	lbl_center = _mk_lbl(hud_layer, "CenterLabel",
		Vector2(0, VH * 0.38), Vector2(VW, 150), 82, Color.WHITE)
	lbl_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_center.hide()

	hud_layer.hide()

# ════════════════════════════════════════════════════════════════════
#  PAUSA
# ════════════════════════════════════════════════════════════════════
func _setup_pause_overlay() -> void:
	var cl := CanvasLayer.new(); cl.layer = 15; add_child(cl)
	pause_root = Control.new()
	pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_root.visible = false
	cl.add_child(pause_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_root.add_child(dim)

	var panel := PanelContainer.new()
	panel.position = Vector2(100, 460); panel.size = Vector2(880, 920)
	pause_root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 22)
	panel.add_child(vbox)

	var t := Label.new()
	t.text = "⏸  PAUSA"
	t.add_theme_font_size_override("font_size", 80)
	t.add_theme_color_override("font_color", Color.WHITE)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(t)

	# Guía de antibióticos también en pausa
	var sep := HSeparator.new(); vbox.add_child(sep)
	var guide_lbl := Label.new()
	guide_lbl.text = "GUÍA DE ANTIBIÓTICOS:"
	guide_lbl.add_theme_font_size_override("font_size", 38)
	guide_lbl.add_theme_color_override("font_color", Color(1, 1, 0.6))
	guide_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(guide_lbl)

	var pairs := [
		["Streptococcus",  "Amoxicilina",    BAC_TINTS[0], MED_COLORS[0]],
		["M. pneumoniae",  "Azitromicina",   BAC_TINTS[1], MED_COLORS[1]],
		["E. coli",        "Ciprofloxacino", BAC_TINTS[2], MED_COLORS[2]],
	]
	for p in pairs:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		vbox.add_child(row)
		var lb := Label.new()
		lb.text = "● " + p[0] + "  →  " + p[1]
		lb.add_theme_font_size_override("font_size", 34)
		lb.add_theme_color_override("font_color", p[2] as Color)
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lb)

	var sep2 := HSeparator.new(); vbox.add_child(sep2)
	_pbtn(vbox, "▶  Continuar", _on_continue, Color(0.1, 0.65, 0.1))
	_pbtn(vbox, "↺  Reiniciar", _on_restart,  Color(0.6, 0.45, 0.0))
	_pbtn(vbox, "⌂  Menú",      _on_menu,     Color(0.5, 0.1, 0.1))

# ════════════════════════════════════════════════════════════════════
#  CONTROLES TÁCTILES
# ════════════════════════════════════════════════════════════════════
func _setup_touch_controls() -> void:
	var cl := CanvasLayer.new(); cl.layer = 10; add_child(cl)

	var bl := _tbtn(cl, "◀", Vector2(0, CTRL_Y + 86), Vector2(230, 160))
	bl.button_down.connect(func(): l_held = true)
	bl.button_up.connect(func():   l_held = false)

	var br := _tbtn(cl, "▶", Vector2(850, CTRL_Y + 86), Vector2(230, 160))
	br.button_down.connect(func(): r_held = true)
	br.button_up.connect(func():   r_held = false)

	var bs := _tbtn(cl, "💊  DISPARAR", Vector2(240, CTRL_Y + 86), Vector2(600, 160))
	bs.add_theme_font_size_override("font_size", 50); bs.pressed.connect(_shoot)

	var bm := _tbtn(cl, "🔄  CAMBIAR ANTIBIÓTICO", Vector2(0, CTRL_Y + 254), Vector2(820, 120))
	bm.add_theme_font_size_override("font_size", 38); bm.pressed.connect(_change_med)

	var bp := _tbtn(cl, "⏸", Vector2(830, CTRL_Y + 254), Vector2(250, 120))
	bp.add_theme_font_size_override("font_size", 52); bp.pressed.connect(_toggle_pause)

# ════════════════════════════════════════════════════════════════════
#  MENÚ
# ════════════════════════════════════════════════════════════════════
func _show_menu() -> void:
	menu_layer = get_node_or_null("MenuLayer") as CanvasLayer
	if menu_layer == null:
		menu_layer = CanvasLayer.new(); menu_layer.name = "MenuLayer"; add_child(menu_layer)
	var mbg := menu_layer.get_node_or_null("MenuBG") as Sprite2D
	if mbg == null:
		mbg = Sprite2D.new(); mbg.name = "MenuBG"; mbg.texture = MENU_TEX
		mbg.position = Vector2(VW, VH) * 0.5
		mbg.scale    = _fit_scale(MENU_TEX.get_size(), Vector2(VW, VH))
		menu_layer.add_child(mbg)
	var pb := menu_layer.get_node_or_null("PlayButton") as Button
	if pb == null:
		pb = Button.new(); pb.name = "PlayButton"; menu_layer.add_child(pb)
	_style_invis_btn(pb)
	if not pb.pressed.is_connected(_start_game):
		pb.pressed.connect(_start_game)
	menu_layer.show()

# ════════════════════════════════════════════════════════════════════
#  START
# ════════════════════════════════════════════════════════════════════
func _start_game() -> void:
	started = true; over = false; paused = false
	score = 0; health = 3; cur_med = 0; killed = 0
	bac_speed = BAC_SPD_BASE; bac_dir = 1.0; wobble_t = 0.0
	if is_instance_valid(menu_layer): menu_layer.queue_free()
	pause_root.visible = false
	player.show(); player.position = Vector2(VW * 0.5, PLAYER_Y)
	hud_layer.show(); lbl_center.hide()
	_clear_all(); _spawn_bacteria(); _refresh_hud(); queue_redraw()

# ════════════════════════════════════════════════════════════════════
#  JUGADOR
# ════════════════════════════════════════════════════════════════════
func _move_player(delta: float) -> void:
	var dir := Input.get_axis("ui_left", "ui_right")
	if l_held: dir = -1.0
	if r_held: dir =  1.0
	player.position.x = clampf(player.position.x + dir * PLAYER_SPD * delta, 90.0, VW - 90.0)
	var spr := player.get_child(0) as Sprite2D
	if spr:
		var mc: Color = MED_COLORS[cur_med]
		spr.modulate  = Color(lerp(1.0, mc.r, 0.4), lerp(1.0, mc.g, 0.4), lerp(1.0, mc.b, 0.4))

# ════════════════════════════════════════════════════════════════════
#  DISPARAR
# ════════════════════════════════════════════════════════════════════
func _shoot() -> void:
	if shot_timer > 0.0 or not started or over or paused: return
	shot_timer = SHOT_CD
	var sn := Area2D.new()
	sn.position = player.position + Vector2(0, -120)
	add_child(sn)
	var mc: Color = MED_COLORS[cur_med]
	var cb := ColorRect.new(); cb.color = mc
	cb.position = Vector2(-14, -12); cb.size = Vector2(28, 38); sn.add_child(cb)
	var ct := ColorRect.new(); ct.color = Color.WHITE
	ct.position = Vector2(-14, -50); ct.size = Vector2(28, 38); sn.add_child(ct)
	var gl := ColorRect.new(); gl.color = Color(mc.r, mc.g, mc.b, 0.40)
	gl.position = Vector2(-5, -38); gl.size = Vector2(10, 24); sn.add_child(gl)
	var sh := CollisionShape2D.new(); var rc := RectangleShape2D.new()
	rc.size = Vector2(30, 72); sh.shape = rc; sn.add_child(sh)
	shots.append({"node": sn, "med": cur_med})

func _change_med() -> void:
	if not started or over or paused: return
	cur_med = (cur_med + 1) % 3
	_refresh_hud()

# ════════════════════════════════════════════════════════════════════
#  DISPAROS
# ════════════════════════════════════════════════════════════════════
func _update_shots(delta: float) -> void:
	for e in shots.duplicate():
		e.node.position.y -= SHOT_SPD * delta
		if e.node.position.y < -80.0:
			shots.erase(e); e.node.queue_free()

# ════════════════════════════════════════════════════════════════════
#  BACTERIAS
# ════════════════════════════════════════════════════════════════════
func _spawn_bacteria() -> void:
	bacteria.clear()
	for row in BAC_ROWS:
		for col in BAC_COLS:
			var bn := Area2D.new()
			bn.position = BAC_START + Vector2(col * BAC_SEP.x, row * BAC_SEP.y)
			add_child(bn)
			var sp := Sprite2D.new(); sp.texture = BACTERIA_TEX
			sp.scale = Vector2(1.30, 1.30); sp.modulate = BAC_TINTS[row]
			bn.add_child(sp)
			var sh := CollisionShape2D.new(); var ci := CircleShape2D.new()
			ci.radius = BAC_RADIUS; sh.shape = ci; bn.add_child(sh)
			bacteria.append({
				"node": bn, "type": row,
				"flash": 0.0, "resist": false, "base_y": bn.position.y,
			})

func _update_bacteria(delta: float) -> void:
	if bacteria.is_empty(): return
	var must_drop := false
	for e in bacteria:
		e.node.position.x += bac_dir * bac_speed * delta
		var w := sin(wobble_t * BAC_WOBBLE_F + e.base_y * 0.004) * BAC_WOBBLE_A
		e.node.position.y = e.base_y + w
		if e.node.position.x < 85.0 or e.node.position.x > VW - 85.0:
			must_drop = true
	if must_drop:
		bac_dir *= -1.0
		for e in bacteria:
			e.base_y += BAC_DROP
			if e.base_y > PLAYER_Y - 120.0: _hit_player(e); return

# ════════════════════════════════════════════════════════════════════
#  COLISIONES
# ════════════════════════════════════════════════════════════════════
func _check_collisions() -> void:
	for shot in shots.duplicate():
		if not is_instance_valid(shot.node): continue
		for bac in bacteria.duplicate():
			if not is_instance_valid(bac.node): continue
			if shot.node.position.distance_to(bac.node.position) < BAC_RADIUS + 20.0:
				if shot.med == bac.type:
					_kill_bac(bac, shot.node.position)
				else:
					# Medicamento equivocado: bacteria se vuelve resistente
					bac.flash  = 0.70
					bac.resist = true
					_anim_resist(bac.node, bac.type)
				shots.erase(shot); shot.node.queue_free(); break

func _kill_bac(e: Dictionary, pos: Vector2) -> void:
	killed += 1; score += 10
	bac_speed = minf(BAC_SPD_BASE + killed * BAC_ACCEL, BAC_SPD_MAX)
	_explode(pos, BAC_TINTS[e.type])
	bacteria.erase(e); e.node.queue_free()

func _anim_resist(bn: Area2D, btype: int) -> void:
	var sp := bn.get_child(0) as Sprite2D
	if not sp: return
	var tw := create_tween()
	tw.tween_property(sp, "scale",    Vector2(1.80, 1.80), 0.07)
	tw.tween_property(sp, "modulate", Color.WHITE,          0.05)
	tw.tween_property(sp, "scale",    Vector2(1.30, 1.30), 0.10)
	tw.tween_property(sp, "modulate", BAC_TINTS[btype],    0.08)

func _tick_flash(delta: float) -> void:
	for e in bacteria:
		if e.flash > 0.0:
			e.flash -= delta
			if e.flash <= 0.0: e.flash = 0.0; e.resist = false

func _hit_player(e: Dictionary) -> void:
	if not is_instance_valid(e.node): return
	bacteria.erase(e); e.node.queue_free()
	health -= 1
	if health <= 0: _end_round(false)

# ════════════════════════════════════════════════════════════════════
#  PARTÍCULAS
# ════════════════════════════════════════════════════════════════════
func _explode(pos: Vector2, col: Color) -> void:
	for k in range(14):
		var a := k * TAU / 14.0 + randf() * 0.5
		particles.append({
			"pos": pos, "vel": Vector2(cos(a), sin(a)) * randf_range(100, 260),
			"life": randf_range(0.35, 0.70), "max_life": 0.60,
			"color": col, "size": randf_range(9.0, 22.0),
		})

func _update_particles(delta: float) -> void:
	var keep := []
	for p in particles:
		p.pos += p.vel * delta; p.vel *= 0.84; p.life -= delta
		if p.life > 0.0: keep.append(p)
	particles = keep

# ════════════════════════════════════════════════════════════════════
#  DRAW — etiquetas de bacterias, resistencia, partículas
# ════════════════════════════════════════════════════════════════════
func _draw() -> void:
	var font := ThemeDB.fallback_font

	# ── Partículas de explosión ────────────────────────────────────────
	for p in particles:
		var a := clampf(p.life / p.max_life, 0.0, 1.0)
		draw_circle(p.pos, p.size * a, Color(p.color.r, p.color.g, p.color.b, a))

	# ── Etiquetas sobre cada bacteria viva ────────────────────────────
	for e in bacteria:
		if not is_instance_valid(e.node): continue
		var pos : Vector2 = e.node.position
		var col : Color   = BAC_TINTS[e.type]

		# Nombre de la bacteria (debajo del sprite)
		draw_string(font,
			pos + Vector2(-72, BAC_RADIUS + 26),
			BAC_SHORT[e.type],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
			Color(col.r, col.g, col.b, 0.92))

		# Si está en modo resistencia: mostrar qué antibiótico usar
		if e.resist and e.flash > 0.0:
			var alpha := clampf(e.flash * 2.0, 0.0, 1.0)
			# "¡RESIST!" en rojo-amarillo
			draw_string(font,
				pos + Vector2(-72, -BAC_RADIUS - 52),
				"¡RESIST!",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 38,
				Color(1.0, 0.9, 0.0, alpha))
			# "Usa: [antibiótico correcto]" en el color del medicamento
			var mc: Color = MED_COLORS[e.type]
			draw_string(font,
				pos + Vector2(-80, -BAC_RADIUS - 12),
				"Usa: " + MED_SHORT[e.type],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 30,
				Color(mc.r, mc.g, mc.b, alpha))

# ════════════════════════════════════════════════════════════════════
#  FIN DE RONDA
# ════════════════════════════════════════════════════════════════════
func _end_round(won: bool) -> void:
	over = true
	lbl_center.text = "🏆 ¡GANASTE!" if won else "💀 FIN DEL JUEGO"
	lbl_center.add_theme_color_override("font_color",
		Color(0.2, 1, 0.2) if won else Color(1, 0.2, 0.2))
	lbl_center.show()
	await get_tree().create_timer(1.4).timeout
	_show_end_ui(won)

func _show_end_ui(won: bool) -> void:
	_clean_end_nodes()
	var panel := ColorRect.new()
	panel.name = "EndPanel"; panel.color = Color(0, 0, 0, 0.74)
	panel.position = Vector2(50, VH * 0.44); panel.size = Vector2(VW - 100, 740)
	hud_layer.add_child(panel)

	var msg := Label.new()
	msg.name = "EndMsg"
	msg.text = "¡Usaste el antibiótico correcto!\nRecuerda: siempre consulta a un médico\nantes de tomar antibióticos." \
		if won else \
		"Las bacterias crean resistencia\nante antibióticos incorrectos.\n¡Consulta siempre a un médico!"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.position = Vector2(60, VH * 0.45); msg.size = Vector2(VW - 120, 200)
	_mlbl(msg, 36, Color(1, 1, 0.75)); hud_layer.add_child(msg)

	var sc := Label.new()
	sc.name = "EndScore"
	sc.text = "Puntuación: %d" % score
	sc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc.position = Vector2(60, VH * 0.45 + 220); sc.size = Vector2(VW - 120, 90)
	_mlbl(sc, 60, Color(1, 0.9, 0.2)); hud_layer.add_child(sc)

	var br := _hbtn(hud_layer, "BtnRetry", "↺  REINTENTAR",
		Vector2(80, VH * 0.45 + 350), Vector2(VW - 160, 140), 58)
	br.pressed.connect(func(): _clean_end_nodes(); _start_game())

	var bm := _hbtn(hud_layer, "BtnMenu", "⌂  MENÚ PRINCIPAL",
		Vector2(80, VH * 0.45 + 510), Vector2(VW - 160, 140), 52)
	bm.pressed.connect(func(): _clean_end_nodes(); _to_menu())

func _clean_end_nodes() -> void:
	for n in ["EndPanel","EndMsg","EndScore","BtnRetry","BtnMenu"]:
		var ch := hud_layer.get_node_or_null(n)
		if ch: ch.queue_free()

func _to_menu() -> void:
	_clear_all(); started = false; over = false
	player.hide(); hud_layer.hide(); _show_menu()

# ════════════════════════════════════════════════════════════════════
#  PAUSA callbacks
# ════════════════════════════════════════════════════════════════════
func _toggle_pause() -> void:
	if not started or over: return
	paused = !paused; pause_root.visible = paused

func _on_continue() -> void: paused = false; pause_root.visible = false
func _on_restart()  -> void: paused = false; pause_root.visible = false; _start_game()
func _on_menu()     -> void: paused = false; pause_root.visible = false; _to_menu()

# ════════════════════════════════════════════════════════════════════
#  HUD REFRESH
# ════════════════════════════════════════════════════════════════════
func _refresh_hud() -> void:
	lbl_score.text = "Pts: %04d" % score
	var h := ""
	for i in range(health):     h += "❤ "
	for i in range(3 - health): h += "♡ "
	lbl_health.text = h.strip_edges()
	var mc: Color   = MED_COLORS[cur_med]
	lbl_med.text    = "💊 " + MED_NAMES[cur_med]
	_mlbl(lbl_med, 40, mc)
	dot_med.color   = mc

# ════════════════════════════════════════════════════════════════════
#  HELPERS
# ════════════════════════════════════════════════════════════════════
func _clear_all() -> void:
	for e in bacteria: if is_instance_valid(e.node): e.node.queue_free()
	for s in shots:    if is_instance_valid(s.node): s.node.queue_free()
	bacteria.clear(); shots.clear(); particles.clear(); queue_redraw()

func _mk_lbl(par: Node, nm: String, pos: Vector2, sz: Vector2, fs: int, col: Color) -> Label:
	var l := par.get_node_or_null(nm) as Label
	if l == null: l = Label.new(); l.name = nm; par.add_child(l)
	l.position = pos; l.size = sz; _mlbl(l, fs, col); return l

func _mlbl(l: Label, fs: int, col: Color) -> void:
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.82))
	l.add_theme_constant_override("shadow_offset_x", 4)
	l.add_theme_constant_override("shadow_offset_y", 4)

func _tbtn(par: Node, txt: String, pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new(); b.text = txt; b.position = pos; b.size = sz
	b.add_theme_font_size_override("font_size", 62); par.add_child(b); return b

func _pbtn(par: Node, txt: String, cb: Callable, bg: Color) -> void:
	var b := Button.new(); b.text = txt
	b.add_theme_font_size_override("font_size", 58)
	b.custom_minimum_size = Vector2(700, 128)
	var sb := StyleBoxFlat.new(); sb.bg_color = bg
	sb.corner_radius_top_left = 12; sb.corner_radius_top_right = 12
	sb.corner_radius_bottom_left = 12; sb.corner_radius_bottom_right = 12
	b.add_theme_stylebox_override("normal", sb)
	b.pressed.connect(cb); par.add_child(b)

func _hbtn(par: Node, nm: String, txt: String, pos: Vector2, sz: Vector2, fs: int) -> Button:
	var b := Button.new(); b.name = nm; b.text = txt
	b.position = pos; b.size = sz
	b.add_theme_font_size_override("font_size", fs)
	par.add_child(b); return b

func _style_invis_btn(btn: Button) -> void:
	btn.text = ""; btn.position = Vector2(339, 1261); btn.size = Vector2(400, 118)
	btn.flat = true; btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var e := StyleBoxEmpty.new()
	for s in ["normal","hover","pressed","focus","disabled"]:
		btn.add_theme_stylebox_override(s, e)
	for c in ["font_color","font_hover_color","font_pressed_color","font_focus_color","font_disabled_color"]:
		btn.add_theme_color_override(c, Color(1,1,1,0))

func _fit_scale(tex: Vector2, target: Vector2) -> Vector2:
	var f := maxf(target.x / tex.x, target.y / tex.y)
	return Vector2(f, f)
