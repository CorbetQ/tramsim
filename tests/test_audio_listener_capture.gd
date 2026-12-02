extends SceneTree
## Opt-in 12 s real-mixer capture. Not a Dummy/headless functional test.
## Use the same clocked ALSA null helper as Audio Studio, and an explicit ALSA driver.
const Budget := preload("res://src/audio/audio_voice_budget.gd")
var audio: Node
var view: AudioView
var bell: AudioStreamPlayer
var recorder: AudioEffectRecord
var elapsed := 0.0
var rows: Array = []
var mode := "driver"
var family := "citadis_302"
var name_ := "angers_listener"
var gong_done := false
var baseline_path := ""
var variant := ""
class AudioView:
	extends Node3D
	var modules: Array = []
	var livery: Dictionary = {}
func _initialize() -> void: _run.call_deferred()
func _run() -> void:
	if AudioServer.get_driver_name() == "Dummy":
		printerr("REAL_MIXER_REQUIRED"); quit(2); return
	var args := OS.get_cmdline_user_args()
	if args.size() > 0: family = args[0]
	if args.size() > 1: mode = args[1]
	if args.size() > 2: name_ = args[2]
	if args.size() > 3: baseline_path = args[3]
	if family not in ["citadis_302", "citadis_x05"] or mode not in ["driver", "passenger", "exterior"] or not name_.is_valid_filename():
		printerr("INVALID_CAPTURE_ARGUMENTS"); quit(2); return
	if not baseline_path.is_empty() and (not baseline_path.begins_with("res://.cache/audio-listener/") or mode == "passenger"):
		printerr("INVALID_BASELINE_CAPTURE"); quit(2); return
	view = AudioView.new(); root.add_child(view)
	var module := Node3D.new(); view.add_child(module); view.modules.append(module)
	var camera := Camera3D.new(); view.add_child(camera); camera.current = true
	# Interior listener is 1.65 m above the floor; same source rig in all three modes.
	camera.position = Vector3(3, 2, 7) if mode == "exterior" else Vector3(0, 1.97, 2)
	bell = AudioStreamPlayer.new(); root.add_child(bell)
	variant = "angers__citadis_302" if family == "citadis_302" else "angers__citadis_x05"
	view.livery = {"variant_id": variant}
	if baseline_path.is_empty():
		audio = TramAudio.new(view, bell, family, variant)
		audio.source_modules.assign([module]); audio.set_listener_mode(mode)
	else:
		# Locally extracted, unmodified repository baseline (only class_name removed).
		var original: Script = load(baseline_path)
		audio = original.new(view, bell, family)
	root.add_child(audio)
	recorder = AudioEffectRecord.new(); recorder.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, recorder); recorder.set_recording_active(true)
	process_frame.connect(_frame)
func _frame() -> void:
	var dt := minf(root.get_process_delta_time(), .1); elapsed += dt
	var speed := clampf((elapsed - 2) * 2, 0, 10)
	var notch := .7 if elapsed < 7 else (-.6 if elapsed < 10 else 0.0)
	if elapsed >= 7: speed = maxf(0, 10 - (elapsed - 7) * 3.34)
	if elapsed >= 1.5 and not gong_done: audio.gong(); gong_done = true
	audio.update_state({"speed": speed, "notch": notch, "doors_open": elapsed < 1 or elapsed >= 10,
		"power_ok": true, "pantograph_up": false, "supply": "aps", "paused": elapsed >= 11 and elapsed < 11.5,
		"external": mode == "exterior", "hour": 12}, dt)
	if rows.is_empty() or elapsed - float(rows[-1].seconds) >= .5:
		rows.append({"seconds": elapsed, "speed_ms": speed, "notch": notch, "mode": audio.state.get("listener_mode", mode),
			"voices": audio.active_voice_count(), "global_voices": Budget.active_count() if baseline_path.is_empty() else audio.active_voice_count()})
	if elapsed < 12: return
	process_frame.disconnect(_frame); recorder.set_recording_active(false)
	var recording := recorder.get_recording()
	var directory := "res://.cache/audio-listener/captures"
	DirAccess.make_dir_recursive_absolute(directory)
	var path := directory + "/" + name_
	if recording == null or recording.data.is_empty(): printerr("EMPTY_CAPTURE"); quit(1); return
	recording.save_to_wav(path + ".wav")
	var streams := {}
	for key in audio.streams: streams[key] = audio.streams[key].resource_path
	if bell.stream != null: streams["gong"] = bell.stream.resource_path
	var receipt := {"driver": AudioServer.get_driver_name(), "duration_s": recording.get_length(), "sample_rate": recording.mix_rate,
		"channels": 2 if recording.stereo else 1, "family": family, "variant_id": variant, "listener_mode": mode,
		"bank": audio.sound_profile.get("bank", ""), "source_policy": "approved banks unchanged; no exact Angers recording added",
		"method": "Godot Master AudioEffectRecord; imposed kinematic state, not physics/physical-speaker capture",
		"timeline": rows, "stream_paths": streams, "engine": Engine.get_version_info().string,
		"audio_code_sha256": str(audio.get_script().source_code).sha256_text(),
		"baseline_path": baseline_path}
	var file := FileAccess.open(path + ".json", FileAccess.WRITE); file.store_string(JSON.stringify(receipt, "  ")); file.close()
	print("REAL_MIXER_CAPTURE|", path, "|", receipt.driver, "|", receipt.duration_s)
	audio.stop_all(); audio.queue_free(); view.queue_free(); bell.queue_free()
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	await process_frame; quit(0)
