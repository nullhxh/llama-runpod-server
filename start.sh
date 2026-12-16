#!/bin/bash
set -euo pipefail

export HF_HUB_DISABLE_PROGRESS_BARS=1
export HF_HUB_DISABLE_UPDATE_CHECK=1
export HF_XET_HIGH_PERFORMANCE="${HF_XET_HIGH_PERFORMANCE:-1}"
export NO_COLOR=1
unset LLAMA_ARG_HOST LLAMA_ARG_PORT

LOG_AWK=/log.awk
MODEL_ENV=/model.env

_00001_log() {
  printf '%-6s %-6s %s\n' "$1" pod "$2"
}

_00002_hf_download() {
  hf download "$@" 2>&1 >/dev/null | mawk -W interactive -v src=hf -f "$LOG_AWK"
}

_00003_download_model() {
  _00001_log INFO "model: $MODEL_REPO/$MODEL_DIR"
  local started
  started=$(date +%s)
  _00002_hf_download "$MODEL_REPO" --include "$MODEL_DIR/*" --local-dir /models || {
    _00001_log ERROR "model: download failed"
    exit 1
  }
  _00001_log INFO "model: $(du -sh "/models/$MODEL_DIR" | cut -f1) downloaded in $(( $(date +%s) - started ))s"
}

_00004_download_mmproj() {
  [ -n "${MMPROJ_REPO:-}" ] || return 0
  local file="${MMPROJ_FILE:-mmproj-BF16.gguf}"
  _00001_log INFO "vision: $MMPROJ_REPO/$file"
  _00002_hf_download "$MMPROJ_REPO" "$file" --local-dir /models/mmproj || {
    _00001_log ERROR "vision: download failed"
    exit 1
  }
  mmproj_args=(--mmproj "/models/mmproj/$file")
}

_00005_pick_model_file() {
  if [ -n "${MODEL_FILE:-}" ]; then
    model="/models/$MODEL_DIR/$MODEL_FILE"
  else
    model="$(ls /models/"$MODEL_DIR"/*.gguf | head -n 1)"
  fi
  _00001_log INFO "model: loading $(basename "$model")"
}

_00006_require_api_key() {
  [ -n "${LLAMA_API_KEY:-}" ] && return 0
  _00001_log ERROR "server: LLAMA_API_KEY is not set, refusing to start without authentication"
  exit 1
}

_00007_default_listen() {
  case " $* " in
    *" --host "*) ;;
    *) listen_args+=(--host 0.0.0.0) ;;
  esac
  case " $* " in
    *" --port "*) ;;
    *) listen_args+=(--port 8080) ;;
  esac
}

_00008_run_server() {
  local log_pid server_pid signalled code
  exec 3> >(exec mawk -W interactive -v src=llama -f "$LOG_AWK")
  log_pid=$!
  /app/llama-server -m "$model" "${mmproj_args[@]}" "${listen_args[@]}" "$@" >&3 2>&1 3>&- &
  server_pid=$!
  trap 'signalled=1; kill -TERM "$server_pid" 2>/dev/null || true' TERM INT
  exec 3>&-
  while :; do
    signalled=0
    code=0
    wait "$server_pid" || code=$?
    [ "$signalled" = 1 ] || break
  done
  wait "$log_pid" || true
  exit "$code"
}

_00009_load_model_defaults() {
  local line key
  while IFS= read -r line || [ -n "$line" ]; do
    key="${line%%=*}"
    [ -n "$key" ] || continue
    [ -n "${!key+set}" ] || export "$key=${line#*=}"
  done < "$MODEL_ENV"
}

mmproj_args=()
listen_args=()
_00006_require_api_key
_00009_load_model_defaults
if [ "$#" -eq 0 ]; then
  read -ra start_args <<< "${START_ARGS:-}"
  set -- "${start_args[@]}"
fi
_00007_default_listen "$@"
_00003_download_model
_00004_download_mmproj
_00005_pick_model_file
_00001_log INFO "server: starting llama-server"
_00008_run_server "$@"
