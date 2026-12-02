extends Node3D
class_name AlarmSystem

# Building alarm: once activated the main lights flicker and cut out, battery-backed
# green EXIT signs stay lit, white strobes pulse and a two-tone siren sounds.

const FLICKER_TIME: float = 1.5
const BLACKOUT_FACTOR: float = 0.05       # remaining fraction of normal light after the cut-out

var active: bool = false
var power_out: bool = false                # main breaker thrown: same blackout + strobes, without the alarm bell
var lights: Array = []                     # [{light: Light3D, energy: float}]
var strobes: Array = []                    # [{light: OmniLight3D, mat: StandardMaterial3D}]
var exit_mats: Array = []
var siren: AudioStreamPlayer

var _flicker_clock: float = 0.0
var _flicker_step: float = 0.0
var _strobe_clock: float = 0.0
var _blackout_applied: bool = false

## light_roots: building subtrees whose lights should flicker and cut out.
## strobe_positions: Vector3 list. exit_signs: [[position, yaw_radians], ...].
func setup(light_roots: Array, strobe_positions: Array, exit_signs: Array) -> void:
	for r in light_roots:
		if r:
			_collect_lights(r)
	for p in strobe_positions:
		_add_strobe(p)
	for e in exit_signs:
		_add_exit_sign(e[0], e[1])
	siren = AudioStreamPlayer.new()
	siren.stream = _make_siren_stream()
	siren.volume_db = -6.0
	add_child(siren)

func _collect_lights(node: Node) -> void:
	if node is OmniLight3D or node is SpotLight3D:
		lights.append({"light": node, "energy": node.light_energy})
	for c in node.get_children():
		_collect_lights(c)

func _add_strobe(pos: Vector3) -> void:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.emission_enabled = true
	mat.emission = Color(1, 1, 1)
	mat.emission_energy_multiplier = 0.0
	var housing = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = Vector3(0.22, 0.1, 0.22)
	housing.mesh = b
	housing.material_override = mat
	housing.position = pos + Vector3(0, 0.25, 0)
	add_child(housing)
	var l = OmniLight3D.new()
	l.light_color = Color(1, 1, 1)
	l.light_energy = 0.0
	l.omni_range = 12.0
	l.position = pos
	add_child(l)
	strobes.append({"light": l, "mat": mat})

func _add_exit_sign(pos: Vector3, yaw: float) -> void:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.6, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(0.1, 1.0, 0.3)
	mat.emission_energy_multiplier = 0.9
	var holder = Node3D.new()
	holder.position = pos
	holder.rotation.y = yaw          # front faces local +Z
	add_child(holder)
	var mi = MeshInstance3D.new()
	var b = BoxMesh.new()
	b.size = Vector3(0.5, 0.18, 0.04)
	mi.mesh = b
	mi.material_override = mat
	holder.add_child(mi)
	var text = Label3D.new()
	text.text = "EXIT"
	text.font_size = 56
	text.pixel_size = 0.004
	text.outline_size = 0
	text.modulate = Color(1, 1, 1)
	text.position = Vector3(0, 0, 0.025)
	holder.add_child(text)
	exit_mats.append(mat)

func _make_siren_stream() -> AudioStreamWAV:
	const MIX_RATE := 22050
	const TONE_LEN := 0.35
	var samples := PackedByteArray()
	samples.resize(int(MIX_RATE * TONE_LEN * 2.0) * 2)
	var n := int(MIX_RATE * TONE_LEN * 2.0)
	for i in range(n):
		var t := float(i) / MIX_RATE
		var hi := t < TONE_LEN
		var f := 880.0 if hi else 660.0
		var local := fmod(t, TONE_LEN)
		var env: float = min(1.0, min(local, TONE_LEN - local) / 0.01)
		var v := sin(TAU * f * t) * 0.3 * env
		samples.encode_s16(i * 2, int(clamp(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = samples
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	return wav

## The smoke-detector alarm: sound only, starts by itself when a fire begins.
func start_detector() -> void:
	if siren and not siren.playing:
		siren.play()

## Turns the sound off (the lights and strobes of a pulled alarm stay as they are).
func silence() -> void:
	if siren:
		siren.stop()

func is_sounding() -> bool:
	return siren != null and siren.playing

func activate() -> void:
	if active:
		return
	active = true
	_flicker_clock = 0.0
	_strobe_clock = 0.0
	_blackout_applied = false
	if siren:
		siren.play()

## The breaker box was thrown: lights flicker out, strobes and exit signs take over.
func power_cut() -> void:
	if power_out:
		return
	power_out = true
	_flicker_clock = 0.0
	_strobe_clock = 0.0
	_blackout_applied = false

func power_restore() -> void:
	if not power_out:
		return
	power_out = false
	if not active:
		_restore_lights()

func _restore_lights() -> void:
	for l in lights:
		if is_instance_valid(l.light):
			l.light.light_energy = l.energy
	for s in strobes:
		s.light.light_energy = 0.0
		s.mat.emission_energy_multiplier = 0.0
	for m in exit_mats:
		m.emission_energy_multiplier = 0.9

## Back to normal (scenario restart).
func reset() -> void:
	active = false
	power_out = false
	_blackout_applied = false
	if siren:
		siren.stop()
	for l in lights:
		if is_instance_valid(l.light):
			l.light.light_energy = l.energy
	for s in strobes:
		s.light.light_energy = 0.0
		s.mat.emission_energy_multiplier = 0.0
	for m in exit_mats:
		m.emission_energy_multiplier = 0.9

func _process(delta: float) -> void:
	if not active and not power_out:
		return
	_flicker_clock += delta
	if _flicker_clock < FLICKER_TIME:
		_flicker_step -= delta
		if _flicker_step <= 0.0:
			_flicker_step = 0.08
			for l in lights:
				if is_instance_valid(l.light):
					l.light.light_energy = l.energy * (0.15 if randf() < 0.5 else 1.0)
	elif not _blackout_applied:
		_blackout_applied = true
		for l in lights:
			if is_instance_valid(l.light):
				l.light.light_energy = l.energy * BLACKOUT_FACTOR
		for m in exit_mats:
			m.emission_energy_multiplier = 2.5      # emergency signs glow brighter in the dark

	_strobe_clock += delta
	var flash = fmod(_strobe_clock, 0.5) < 0.08
	for s in strobes:
		s.light.light_energy = 6.0 if flash else 0.0
		s.mat.emission_energy_multiplier = 6.0 if flash else 0.0
