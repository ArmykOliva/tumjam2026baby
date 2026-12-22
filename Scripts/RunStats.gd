extends Node
## Autoload "RunStats" (no class_name: the autoload name itself is the reference).
## Statistics build: records one JSON line per run to user://run_stats.jsonl (append-only, so it
## can be graphed / pie-charted later). Per run it records:
##   run                    run number (1-based, continuous across the session's file)
##   deaths                 times the player died (GameManager.game_over_started)
##   respawns               checkpoint respawns (restart after a death)
##   ending                 raw ending id: "bad" / "good" / "secret" / "none" (quit to menu mid-run)
##   ending_label           player-facing name: bad / neutral / good / none
##   time_to_first_shot_s   seconds from the "LMB to shoot" prompt appearing until the first
##                          successful shot; null (INF) if he never fired after the prompt
##   newspaper_read         whether the lobby newspaper was opened this run

const STATS_FILE := "user://run_stats.jsonl"

## code id -> player-facing label (ui/ending/confrontation.gd: good -> ending_neutral, secret -> ending_good)
const ENDING_LABELS := {"bad": "bad", "good": "neutral", "secret": "good", "none": "none"}

var runs: Array = []
var _current: Dictionary = {}
var _run_active := false
var _pending_death := false
var _shoot_prompt_at := -1.0  # Time.get_ticks_msec()/1000 when the shoot prompt appeared
var _shot_at := -1.0           # same, when the first shot landed


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	GameManager.game_over_started.connect(_on_game_over)
	GameManager.escaped.connect(_on_escaped)
	_load()


# --- run lifecycle ---------------------------------------------------------------------------

## A new run starts (Run._ready, first level that is not a checkpoint respawn).
func begin_run() -> void:
	if _run_active:
		_finalize("none")  # previous run was abandoned without an ending
	_run_active = true
	_pending_death = false
	_shoot_prompt_at = -1.0
	_shot_at = -1.0
	_current = {
		"run": runs.size() + 1,
		"deaths": 0,
		"respawns": 0,
		"ending": "none",
		"ending_label": "none",
		"time_to_first_shot_s": null,
		"newspaper_read": false,
	}

## GameManager.reset_run: after a death this is a respawn (the run goes on); otherwise the run
## was abandoned (quit to menu / ending cleanup) and is finalized as "none".
func note_reset() -> void:
	if not _run_active:
		return
	if _pending_death:
		_current["respawns"] += 1
		_pending_death = false
	else:
		_finalize("none")


func _on_game_over() -> void:
	if _run_active:
		_current["deaths"] += 1
		_pending_death = true


func _on_escaped(ending: String) -> void:
	if _run_active:
		_finalize(ending)


# --- in-run events ---------------------------------------------------------------------------

func note_shoot_prompt_shown() -> void:
	if _run_active and _shoot_prompt_at < 0.0:
		_shoot_prompt_at = Time.get_ticks_msec() / 1000.0


func note_shot() -> void:
	if _run_active and _shot_at < 0.0:
		_shot_at = Time.get_ticks_msec() / 1000.0
		if _shoot_prompt_at >= 0.0:
			_current["time_to_first_shot_s"] = _shot_at - _shoot_prompt_at


func note_newspaper_read() -> void:
	if _run_active:
		_current["newspaper_read"] = true


# --- storage ---------------------------------------------------------------------------------

func _finalize(ending: String) -> void:
	_current["ending"] = ending
	_current["ending_label"] = ENDING_LABELS.get(ending, ending)
	runs.append(_current)
	_run_active = false
	_append(_current)
	print("RunStats: %s" % JSON.stringify(_current))


func _append(run: Dictionary) -> void:
	var f := FileAccess.open(STATS_FILE, FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open(STATS_FILE, FileAccess.WRITE)
	if f == null:
		push_error("RunStats: cannot open %s (%s)" % [STATS_FILE, error_string(FileAccess.get_open_error())])
		return
	f.seek_end()
	f.store_line(JSON.stringify(run))
	f.close()


func _load() -> void:
	if not FileAccess.file_exists(STATS_FILE):
		return
	var f := FileAccess.open(STATS_FILE, FileAccess.READ)
	if f == null:
		return
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var v: Variant = JSON.parse_string(line)
		if v is Dictionary:
			runs.append(v)
	f.close()
