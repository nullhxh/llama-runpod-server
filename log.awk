BEGIN {
  if (src == "") src = "llama"
  unused = 0
}

function _00001_emit(level, source, msg) {
  gsub(/\/models\/[^ '"]*\//, "", msg)
  printf "%-6s %-6s %s\n", level, source, msg
  fflush()
}

function _00002_flush_unused() {
  if (unused > 0) {
    _00001_emit("WARN", "llama", "model has " unused " unused tensors (MTP head, only used with --spec-type draft-mtp)")
    unused = 0
  }
}

function _00003_level_from_letter(letter) {
  if (letter == "E") return "ERROR"
  if (letter == "W") return "WARN"
  if (letter == "D") return "DEBUG"
  return "INFO"
}

function _00004_level_from_text(text,    lower) {
  lower = tolower(text)
  if (lower ~ /^(error|fatal|traceback)/ || lower ~ /exception|failed|out of memory/) return "ERROR"
  if (lower ~ /^warn/ || lower ~ /warning/) return "WARN"
  return "INFO"
}

{
  line = $0
  gsub(/\033\[[0-9;]*[A-Za-z]/, "", line)
  sub(/\r$/, "", line)
  if (line ~ /^[ \t]*$/) next
  if (src == "hf" && line ~ /^Hint:/) next

  if (src == "llama" && line ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+ [IWED] /) {
    split(line, head, " ")
    level = _00003_level_from_letter(head[2])
    rest = substr(line, length(head[1]) + 4)
    sub(/^ +/, "", rest)
    source = "llama"
    split(rest, words, " ")
    if (length(words[1]) <= 4 && words[1] !~ /:/ && words[2] != "") {
      source = words[1]
      rest = substr(rest, length(words[1]) + 1)
      sub(/^ +/, "", rest)
    }
    if (rest ~ /^model has unused tensor/) {
      unused++
      next
    }
    _00002_flush_unused()
    _00001_emit(level, source, rest)
    if (rest ~ /listening on http/) {
      match(rest, /http:\/\/[^ ]+/)
      _00001_emit("READY", "pod", "server is up on " substr(rest, RSTART, RLENGTH))
    }
    next
  }

  _00002_flush_unused()
  level = _00004_level_from_text(line)
  sub(/^(Warning|WARNING|warn|Error|ERROR|error): */, "", line)
  _00001_emit(level, src, line)
}

END {
  _00002_flush_unused()
}
