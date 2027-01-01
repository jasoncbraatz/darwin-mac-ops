#!/bin/bash
# =============================================================================
# gate-selfcheck.sh
# -----------------------------------------------------------------------------
# The MECHANICAL half of HANDOFF-GATE.md. The gate has two kinds of checks:
#   - human-judgment ones (G-C "is the next step clear?", G-G "what did we learn?")
#     -> only a thinking session can answer those; this script does NOT touch them.
#   - mechanical ones (G-H #22 every touched repo committed+pushed; G-I dead-value
#     sweep) -> a script does these faster and more reliably than a tired human.
#
# So: run this FIRST when wrapping a session. It clears the boring checks so the
# session can spend its attention on the judgment calls. SILENT-ish on pass,
# LOUD on real drift, in the house style.
#
#   exit 0 = no real drift (PASS)         FAIL = uncommitted or unpushed work
#   exit 1 = real drift found (FAIL)      WARN = no remote / tracking unset (noted)
#
# Usage:
#   gate-selfcheck.sh                      # repo hygiene sweep across all roots
#   gate-selfcheck.sh --fetch              # git fetch first (slower, more accurate)
#   gate-selfcheck.sh --dead-value VAL     # also hunt VAL (repeatable) — G-I
#   gate-selfcheck.sh --root ~/foo         # add an extra root to scan (repeatable)
#   gate-selfcheck.sh --quiet              # only print WARN/FAIL lines + summary
#
# Source of truth: git repo ~/code/darwin-mac-ops (this file). Live copy
# ~/Scripts/gate-selfcheck.sh is a SYMLINK into that repo. Referenced by
# ~/Desktop/downloads/HANDOFF-GATE.md (G-H / G-I).
# =============================================================================
set -uo pipefail

# ONE IDENTITY (luxuryDesk-01, 2026-09-01): a session that joined the roster has ALREADY said who it
# is. Ask the roster before declaring "no current session tag" — the unset export was the single
# most-filed CEO complaint (G-AL NEVER RAN at wrap, day-9 friction #10). Explicit env still wins.
if [ -z "${GATE_ROSTER_WHO:-}" ]; then
  GATE_ROSTER_WHO="$("$HOME/Scripts/roster" whoami 2>/dev/null || true)"
  [ -n "$GATE_ROSTER_WHO" ] && export GATE_ROSTER_WHO
fi

# CAPTURED AT LAUNCH, ON PURPOSE. The DoD block near the triad (search: "What this repo says
# DONE looks like") originally asked git for the repo at the moment it printed -- and by then
# this script has walked the whole estate and cwd is somewhere else entirely, so it silently
# printed nothing. A force function that does not fire is decoration; this one failed its own
# lesson on its first live run. The answer to "which repo did the human mean" is fixed the
# instant they typed the command, so capture it then.
GATE_START_REPO="$(git rev-parse --show-toplevel 2>/dev/null || true)"

ROOTS=("$HOME/repos" "$HOME/code" "$HOME/Desktop/downloads" "$HOME/Scripts" \
       "$HOME/Desktop/downloads/model-name-recon/repos")   # nest at depth 3 — past the maxdepth-2 walk (S44)
DEAD_VALUES=()
DO_FETCH=0
QUIET=0
DO_ROLLCALL_ONLY=0

while [ $# -gt 0 ]; do
  case "$1" in
    --fetch) DO_FETCH=1; shift ;;
    --dead-value) DEAD_VALUES+=("$2"); shift 2 ;;
    --root) ROOTS+=("$2"); shift 2 ;;
    --quiet) QUIET=1; shift ;;
    --roll-call) DO_ROLLCALL_ONLY=1; shift ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) echo "unknown arg: $1" >&2; exit 2 ;;
  esac
done

_gate_abs_early() {   # <path> -> absolute, without resolving symlinks (twin of _gate_abs,
  case "$1" in       # which is defined further down next to the self-drills that use it)
    /*) printf '%s\n' "$1" ;;
     *) printf '%s/%s\n' "$(cd "$(dirname "$1")" 2>/dev/null && pwd)" "$(basename "$1")" ;;
  esac
}
bold() { printf '\033[1m%s\033[0m\n' "$*"; }

# -- THE ROLL CALL (P14, 2026-09-08, feynmanSync-10) -----------------------------------
# feynmanSync-09 tried to read box coverage off this file's OUTPUT and measured an
# artifact: G-AK appeared 2x in feynman's log and 0x in darwin's, which reads as "never
# runs on darwin" and actually meant the census PASSED — the header is printed only in the
# rc=1/rc=2 branches. A check that passes quietly and a check that never ran are
# INDISTINGUISHABLE in this file's prose output, in the one direction that matters.
#
# So the roll call is recorded, not narrated: gate_ran fires at the TOP of each check, and
# gate_rollcall_emit writes a machine-readable sidecar every run. `--roll-call` only PRINTS
# what a run wrote anyway — a flag cannot be the mechanism, because then the roll call
# would describe a different run than the one you are reading.
#
# It is an OBSERVER and must never change a verdict: if the library is missing, gate_ran
# becomes a no-op and the gate behaves exactly as it did before, minus the sidecar.
# ~/Scripts/gate-selfcheck.sh is a SYMLINK into ~/code/darwin-mac-ops, and session-out
# execs it by that name. -09 absolute-ised "${BASH_SOURCE[0]}" for the self-drills but
# deliberately did NOT resolve symlinks (no `readlink -f`; GNU-only, and this has to work on
# both boxes). Correct there, and WRONG HERE: the sibling library lives next to the REAL
# file, so on the wrap path -- the single most important run there is -- dirname resolved to
# ~/Scripts, the library was not found, and the roll call silently became a no-op. Caught by
# this file's own wrap on the roll call's first day. Resolve the link portably, by hand.
_gate_resolve_link() {   # <abs path> -> the file it ultimately names, symlinks followed
  _grl_p="$1"; _grl_n=0
  while [ -L "$_grl_p" ] && [ "$_grl_n" -lt 20 ]; do
    _grl_t="$(readlink "$_grl_p" 2>/dev/null)" || break
    case "$_grl_t" in
      /*) _grl_p="$_grl_t" ;;
       *) _grl_p="$(dirname "$_grl_p")/$_grl_t" ;;
    esac
    _grl_n=$((_grl_n+1))
  done
  printf '%s\n' "$_grl_p"
}
_GATE_ROLLCALL_LIB="${GATE_ROLLCALL_LIB:-$(dirname "$(_gate_resolve_link "$(_gate_abs_early "${BASH_SOURCE[0]:-$0}")")")/gate-rollcall.sh}"
# Belt and suspenders: if the resolve still misses (a copy somewhere odd), fall back to the
# library's home rather than degrading to a no-op. An instrument that quietly stops
# recording is the exact defect it was built to remove.
[ -r "$_GATE_ROLLCALL_LIB" ] || _GATE_ROLLCALL_LIB="$HOME/code/darwin-mac-ops/gate-rollcall.sh"
# SIBLING OF THE SAME BUG, fixed in the same breath rather than the next session: the
# MANIFEST is looked up the same way, off the same unresolved path, and had the same defect.
# Run through the ~/Scripts symlink it resolved to a file that does not exist, so the sidecar
# came back MANIFEST-UNREADABLE -- honest, and useless. One bug in two lookups is two bugs.
GATE_CHECKS_MANIFEST="${GATE_CHECKS_MANIFEST:-$(dirname "$_GATE_ROLLCALL_LIB")/gate-checks.manifest}"
export GATE_CHECKS_MANIFEST
if [ -r "$_GATE_ROLLCALL_LIB" ]; then
  . "$_GATE_ROLLCALL_LIB"
  GATE_ROLLCALL_LOADED=1
else
  GATE_ROLLCALL_LOADED=0
  gate_ran() { :; }
  gate_ran_na() { :; }
  gate_witness() { :; }
  gate_rollcall_emit() { echo "gate-rollcall: library not found at $_GATE_ROLLCALL_LIB" >&2; }
  gate_rollcall_print() { echo "gate-rollcall: library not found at $_GATE_ROLLCALL_LIB" >&2; return 2; }
fi

# --roll-call is a VIEW: it prints the sidecar the LAST real run wrote and exits. It
# deliberately does NOT run the gate. A flag that produced its own roll call would be
# describing a rehearsal — a different run than the one whose verdict you are holding —
# which is the same substitution (derived result for measured one) that made the box
# coverage question unanswerable in the first place.
if [ "$DO_ROLLCALL_ONLY" -eq 1 ]; then
  gate_rollcall_print
  exit $?
fi

# -- ONE GATE RUN PER BOX AT A TIME (SM 1218681008953143, ncFeynman1009ws i2 2026-10-09) --------
# 2026-09-20 21:11Z two gate PIDs (44938, 64685) ran at once on darwin: a bridge call timed out,
# the desk re-launched, and both runs shared $SESSION_STATE/current, the roll-call sidecar and the
# drills' scratch -- so neither verdict was about one run. mkdir is the lock because macOS ships
# no flock(1); the holder's PID is inside it, a DEAD holder is reclaimed (a SIGKILLed gate must not
# wedge every wrap on the box), and a LIVE one is a refusal that names it. Below the --roll-call
# exit on purpose: reading the last sidecar is a view and never needs the lock. A nested gate
# (a drill re-entering this file under a running gate) inherits GATE_LOCK_HELD and walks through.
# Escape hatch for a scratch drill that wants its own run: GATE_NO_LOCK=1.
if [ -z "${GATE_LOCK_HELD:-}" ] && [ "${GATE_NO_LOCK:-0}" != 1 ]; then
  _GATE_LOCK="${GATE_LOCK_DIR:-$HOME/.cache/gate-selfcheck.lock}"
  mkdir -p "$(dirname "$_GATE_LOCK")" 2>/dev/null
  if ! mkdir "$_GATE_LOCK" 2>/dev/null; then
    _gl_pid="$(cat "$_GATE_LOCK/pid" 2>/dev/null)"
    if [ -n "$_gl_pid" ] && kill -0 "$_gl_pid" 2>/dev/null; then
      echo "gate-selfcheck: REFUSED -- another gate run is live on this box (pid $_gl_pid, since $(cat "$_GATE_LOCK/since" 2>/dev/null || echo '?')). Two runs share \$SESSION_STATE and scratch, so neither verdict would be about one run. Wait for it (ps -p $_gl_pid), or if you are SURE it is not a gate: rm -rf $_GATE_LOCK" >&2
      exit 2
    fi
    # dead or unreadable holder: reclaim, loudly. A lock dir with no pid yet is a holder mid-mkdir
    # only for microseconds; one that old is debris.
    echo "gate-selfcheck: reclaiming a stale lock (holder pid ${_gl_pid:-none} is not running): $_GATE_LOCK" >&2
    rm -rf "$_GATE_LOCK"
    mkdir "$_GATE_LOCK" 2>/dev/null || { echo "gate-selfcheck: REFUSED -- lost the lock race on $_GATE_LOCK to a run that started this instant" >&2; exit 2; }
  fi
  echo $$ > "$_GATE_LOCK/pid"; date -u +%Y-%m-%dT%H:%M:%SZ > "$_GATE_LOCK/since"
  export GATE_LOCK_HELD=$$
  trap 'rm -rf "$_GATE_LOCK"' EXIT
fi
FAILS=(); WARNS=()

# -- A CHECK THAT NEVER RAN IS NOT A CHECK THAT PASSED ----------------------------------
# wealthTensor-109, AAR green-suite-hid-two-ship-blockers action A2.
#
# G-AI already refuses a step that vanishes with its INSTRUMENT. This is the sibling class
# it cannot see: a step that vanishes because an UPSTREAM BRANCH took another path, with
# every guard properly else-ed. The measured case: at -108 this gate ran without
# GATE_ROSTER_WHO, so G-AL printed `WARN CANNOT VERIFY: no current session tag` and
# returned -- and G-AL#board, which lives INSIDE G-AL's success branch and is a hard
# blocker, never ran at all. Nothing said so. The gate reported PASS while
# docs/CHECKLIST.md was stale over two ship-blocking defects, both of which the board
# surfaced four minutes later when the gate was re-run with the variable set.
#
# So an upstream CANNOT VERIFY now has to NAME the downstream checks it just silenced, and
# the verdict cannot read PASS while any of them is unrun. This is deliberately NOT a FAIL
# of the downstream check: nobody knows what that check would have said, and asserting it
# failed would be the same lie pointing the other way. It is a refusal to certify a run
# that did not happen -- which is what a gate is for.
SKIPPED=()
gate_skipped() {   # gate_skipped <downstream step> <why it could not run, and the remedy>
  SKIPPED+=("$1 NEVER RAN: $2")
  printf '  !      %s did not run -- %s\n' "$1" "$2"
}

# -- N/A · a check whose SUBJECT does not exist in this session (smDrainHandoff-1, 2026-09-03,
# SM 1218054982400791). Distinct from SKIPPED in the one way that decides the verdict: SKIPPED
# means nobody knows what the check would have said, so PASS would be a lie; N/A means there was
# nothing to know. A scheduled/routine run is not a chartered project and never will be, and the
# gate reported FAIL for it every time -- which is the G-AI failure one level up (the check does
# not vanish, it just can never pass) and trains readers to wave reds through.
# N/A is never granted on the session's say-so alone; see gate_charter_is_na below.
NA=()
gate_na() {   # gate_na <step> <why it does not apply here>
  NA+=("$1 N/A: $2")
  printf '  n/a    %s does not apply here -- %s\n' "$1" "$2"
}

gate_small_dod() {   # <tag> -> the ledger file holding THIS session's own `CHARTER small:` stamp, else rc 1
  local _d="${SESSION_STATE:-$HOME/.local/state/claude-session}" _n _f _b _k
  # drop the tier, then a trailing session number: big_worker-gateSpray-01 answers to gatespray
  _n="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  for _k in "$_n" "${_n#*-}" "$(printf '%s' "${_n#*-}" | sed -E 's/-[0-9]+$//')"; do
    _b="$(printf '%s' "$_k" | tr -cd '[:alnum:]')"; [ -n "$_b" ] || continue
    for _f in "$_d"/*.log; do
      [ -f "$_f" ] && [ "$(basename "$_f" .log | tr '[:upper:]' '[:lower:]' | tr -cd '[:alnum:]')" = "$_b" ] || continue
      grep -q '^CHARTER small:' "$_f" && [ -n "$(find "$_f" -mmin -720 2>/dev/null)" ] && { printf '%s' "$_f"; return 0; }
    done
  done
  return 1
}

# THE OPT-OUT PREDICATE IS A NAMED FUNCTION, for the same reason gate_verdict_is_pass is: so
# gate-charter-drill.sh can extract and execute THIS text instead of a copy of it.
# TRUE only when the session declared itself unchartered AND charter-read could NOT resolve it
# to a registered project. A chartered project therefore cannot buy its way out of its own
# finish line by exporting a variable -- the branch this predicate guards is unreachable once
# the key resolves, which is a stronger guarantee than a check that could be reordered away.
#
# TWO WORDS FOR ONE INTENT (SM 1218323812563047, sweepGates-1 2026-09-10). `GATE_UNCHARTERED`
# is this gate's own errand signal. `ROSTER_FOUNDING_CHECK=0` is the one the roster's join
# banner has told errand sessions to set since before this gate had any: "if <slug> is not a
# project (an errand, a one-off, a session name that is not a project key) that is a fine
# answer -- say so in the handoff and set ROSTER_FOUNDING_CHECK=0" (~/Scripts/roster:402).
# It reached roster's own founding check (roster:361) and stopped there. So an errand session
# that did EXACTLY what it was told still landed at the no-charter-row branch below, got
# G-AL#board SKIPPED, and ended on `FAIL (0 issue(s), 1 check(s) NEVER RAN)` -- a red no work
# could ever clear, which is the G-AI failure one level up and trains readers to scroll past
# reds. The documented escape hatch must REACH the check it appears to promise, or the
# document is the defect.
# Both spellings are the SAME assertion and neither is sufficient alone: the measured half is
# unchanged and is the whole guarantee -- the key must resolve to NO charter row. A chartered
# project that exports either one is still graded and can still FAIL.
gate_charter_is_na() {   # gate_charter_is_na <resolved-charter-row (empty if none)>
  { [ -n "${GATE_UNCHARTERED:-}" ] || [ "${ROSTER_FOUNDING_CHECK:-1}" = "0" ]; } && [ -z "${1:-}" ]
}

# The human-readable reason, for the n/a line gate_charter_is_na guards. Deliberately NOT part
# of the predicate: gate-charter-drill.sh extracts that function by name and executes it alone,
# so anything the predicate calls would be an unbound name inside the drill.
gate_charter_na_why() {
  if [ -n "${GATE_UNCHARTERED:-}" ]; then printf '%s' "$GATE_UNCHARTERED"
  else printf 'ROSTER_FOUNDING_CHECK=0 -- declared an errand at roster join'; fi
}

# -- N/A BY PLATFORM · a subject that cannot exist on this KERNEL (feynmanSync-06, 2026-09-07)
# Two checks here have a macOS-only subject: G-X reads TCC/Full-Disk-Access grants, G-AE
# enumerates launchd. On feynman they were CANNOT VERIFY every run -- correct by the letter of
# "a check that never ran is not a check that passed", and wrong in effect, because the reason
# was not that the instrument broke. There was nothing to check. The Linux gate carried a
# standing block of reds that no work could ever clear, and a wall of permanent reds trains
# readers to scroll, which is how the FIVE genuinely-broken checks sitting in the same block
# went unread for weeks. (They were one BSD-only mktemp and one BSD-only find -perm; fixed
# fadfb4b / 60f7968 the same day this was written.)
#
# THE OPT-OUT IS A MEASURED FACT AND TAKES NO ENV VAR, deliberately. There is no
# GATE_FORCE_LINUX and there must not be: N/A that a session can assert is an off-switch, and
# this file already learned that lesson at gate_charter_is_na. The OS is passed IN as an
# argument for one reason only -- so gate-platform-na-drill.sh can execute THIS function with
# both values and prove BOTH directions, rather than testing a copy of it. On a real run the
# call sites pass $(uname -s) and nothing else can.
#
# Returns 0 (and records the N/A) when the platform lacks the subject; returns 1 on the
# platform that HAS it, so the caller runs the check exactly as before and it can still go red.
gate_platform_na() {   # gate_platform_na <uname -s> <step> <the subject that is absent here>
  [ "${1:-}" = "Darwin" ] && return 1
  gate_na "$2" "$3"
  return 0
}

# -- G-H#roster reporting, derived once (smDrainHandoff-1, 2026-09-03, SM 1218126486445244) --
# The gate once filed a roster drill failure under the OTHER drill's name and printed the
# innocent drill's path as the remedy; a reader who ran the command the gate gave them got a
# PASS and reasonably concluded the gate was broken -- while the file it had not named was the
# one genuinely failing. The flake underneath (a fixed /tmp scratch path) is fixed on both
# drills now; the CLASS is not, because a gate that reports failures under the wrong name
# passes every test that only asks "did the gate go red". So the name-and-remedy line is
# produced here, once, and gate-charter-drill.sh executes this very text against a fixture.
gate_roster_line() {   # gate_roster_line <drill-path> <rc> -> "FAIL|<msg>" / "WARN|<msg>" / ""
  local _d="$1" _rc="$2" _n
  _n="$(basename "$_d")"
  case "$_rc" in
    0) : ;;
    9) printf "WARN|G-H#roster: %s could not find its subject (exit 9) -- unproven this run" "$_n" ;;
    *) printf "FAIL|G-H#roster: %s FAILED (rc=%s) -- the roster's ghost/identity behaviour is not what the board's readers assume. Run: bash %s" "$_n" "$_rc" "$_d" ;;
  esac
}

# -- G-AL's stamp verdict, derived once (smDrainHandoff-6, 2026-09-03, SM 1217721634749933) --
# G-AL looks for this session's charter stamp under every name the session has (the slug it
# opened with, the roster identity, the tier-stripped and case-normalised forms). If none of
# those targeted lookups hit, it falls back to a BLIND scan of every warm (<12h) ledger and
# accepts a stamp for the same project from any of them.
#
# That fallback is deliberate and stays: looking only under the roster identity once made
# G-AL FAIL a session that had read its charter ten seconds after boot, and a confident
# accusation about a thing that did happen is worse than silence. But it printed `ok`, and
# on darwin -- where 2-3 sessions run on one project at once -- the borrow therefore ALWAYS
# succeeds, so G-AL could not fail anyone. Verified live at wealthTensor-101:
# GATE_ROSTER_WHO=big-wealthTensor-999, a session id that does not exist, passed by borrowing
# wealthTensor-100.log. The step was vacuous for exactly the machine it runs on.
#
# So a borrow is a WARN naming the ledger it came from -- visible in the issue list, still
# not a blocker, because the reason the fallback exists is untouched. That is option (b) of
# the card, chosen over (c) fail-closed for that reason; gate-charter-drill.sh asserts the
# non-blocking half by name, so promoting this to FAILS has to argue with the card first.
gate_charter_stamp_line() {   # <borrowed 0|1> <hit-ledger> <session-tag> <project-row> -> "" / "WARN|<msg>"
  local _b="${1:-0}" _hit="${2:-}" _tag="${3:-}" _row="${4:-}"
  [ "$_b" = "1" ] || return 0   # the session's own stamp, under any of its names: silent success
  printf "WARN|G-AL: session %s has no charter stamp of its OWN for project '%s' -- the read credited to it was BORROWED from %s, a different session ledger warm within 12h. That is evidence SOMEBODY read this project's definition of done, not that you did, and G-AL cannot tell a genuine sibling from a session that never opened it. Read it yourself (ten seconds): ~/Scripts/charter-read.sh %s" "$_tag" "$_row" "$_hit" "$_tag"
}

# THE VERDICT PREDICATE IS A NAMED FUNCTION so that gate-skipped-drill.sh can extract and
# execute THIS text rather than a copy of it. A drill that reimplements the rule it checks
# goes on passing forever on the day the rule changes -- the copied-not-derived family,
# which this file has already caught in itself twice.
gate_verdict_is_pass() { [ "${#FAILS[@]}" -eq 0 ] && [ "${#SKIPPED[@]}" -eq 0 ]; }

# --- discover unique git working-tree toplevels under the roots ---
declare -a REPOS=()
seen=" "
for r in "${ROOTS[@]}"; do
  [ -d "$r" ] || continue
  while IFS= read -r gitdir; do
    top="$(cd "$(dirname "$gitdir")" && git rev-parse --show-toplevel 2>/dev/null)" || continue
    case "$seen" in *" $top "*) continue ;; esac
    seen="$seen$top "
    REPOS+=("$top")
  done < <(find "$r" -maxdepth 2 -name .git -type d 2>/dev/null)
done

# -- G-H concurrency: a sibling session's work-in-flight is not YOUR dirty repo ---------
# Multi-session on darwin has been supported since S35, and G-H was written before it: it FAILs
# on ANY dirty repo under the roots, including one a CONCURRENT session claimed ten minutes ago
# and is still editing. That is a blocker a wrapping session cannot legitimately clear -- and the
# only ways to clear it are to commit somebody else's half-finished work or to lie. A control
# whose only exits are vandalism or dishonesty gets ignored, which costs more than it saves.
#
# So: a DIRTY repo covered by a LIVE roster claim belonging to SOMEONE ELSE becomes a WARN that
# names the claimant. UNPUSHED stays a FAIL -- pushing a sibling's finished commit is safe (git
# refuses non-ff), and unpushed work sitting for weeks is the failure Jason actually got bitten by.
#
# Fail-closed by design -- but READ THE FUNCTION, NOT THIS PARAGRAPH, because this paragraph
# described the opposite behaviour for three days. It used to say "without GATE_ROSTER_WHO
# nothing is ever downgraded, so the default is byte-identical to before". That stopped being
# true on 2026-08-12 (1979d80, floristAlix-1): an unknown identity now makes the check MORE
# cautious, reporting EVERY live claim, because with no identity we cannot prove a claim is
# someone else's. The comment was not updated, and neither was gate-roster-drill.sh, whose
# assertion #1 asserted this stale sentence and had been failing ever since -- unnoticed,
# because nothing ran the drill. Corrected 2026-08-15 by opus-acmeLedger-21, along with the
# drill, which the gate now RUNS (see the G-H#drill step below) so the next such divergence
# announces itself instead of waiting for someone to run it by hand.
# A claim by your OWN name never downgrades anything -- otherwise a session could exempt
# itself by claiming its own repo -- but that self-exemption needs an identity to apply.
# ROSTER_DB is honoured (same env var roster itself uses) so this is drillable, not production-only.
# -- THE GATE'S OWN ABSOLUTE PATH (feynmanSync-09, 2026-09-07) ------------------------
# Two self-drills extract a function OUT of this file rather than grading a copy, and the
# gate hands them its own path to read. It used to hand them "${BASH_SOURCE[0]:-$0}"
# VERBATIM -- which is whatever the caller typed. Run the obvious way, `cd
# ~/code/darwin-mac-ops && bash gate-selfcheck.sh`, that is the RELATIVE string
# "gate-selfcheck.sh"; both drills cd to a temp dir before reading it, so it resolved to
# nothing and both reported CANNOT VERIFY. The gate then printed a confident, specific and
# WRONG cause -- "the function was renamed or reshaped" -- for a function sitting untouched
# at line 425. Absolute-ise once, here, so a caller's cwd cannot decide whether the gate's
# own controls run. Portable on purpose: no `readlink -f` (GNU-only; BSD readlink has no -f).
_gate_abs() {   # <path> -> absolute path, without resolving symlinks
  case "$1" in
    /*) printf '%s\n' "$1" ;;
     *) printf '%s/%s\n' "$(cd "$(dirname "$1")" 2>/dev/null && pwd)" "$(basename "$1")" ;;
  esac
}
_GATE_SELF="$(_gate_abs "${BASH_SOURCE[0]:-$0}")"

_ROSTER_DB="${ROSTER_DB:-$HOME/.local/state/darlish/roster.sqlite3}"
# F33 (2026-09-08): every roster read goes through ~/Scripts/sq (sqlite3 CLI, or python3 where the box has
# none). The old `command -v sqlite3 || return 0` guards SKIPPED these checks on feynman and printed
# nothing -- a false green in the one tool whose job is refusing false greens. A missing sq is now the
# only skip, and it is loud once at G-H#drill (exit 2 = CANNOT VERIFY) rather than silent three times.
_SQ="${SQ:-$HOME/Scripts/sq}"
_roster_other_claimant() {   # <repo-path> -> claimant name, or empty
  # FAIL SAFE, NOT OPEN (fixed 2026-08-12, floristAlix-1).
  #
  # This used to begin `[ -n "${GATE_ROSTER_WHO:-}" ] || return 0` -- i.e. the entire
  # sibling-protection silently DISABLED itself whenever the caller had not exported
  # GATE_ROSTER_WHO. Which is exactly the session that needs it: one that has not been
  # careful about roster hygiene. Hit live on 2026-08-12 -- wealth-tensor came back a
  # hard FAIL while big-wealthTensor-12 held a live claim and had written the file 60
  # SECONDS earlier. The remedy a FAIL prescribes is "commit it before writing the
  # handoff", so the gate was one obedient step away from committing another session's
  # half-written paragraph.
  #
  # Now: an UNKNOWN identity makes this MORE cautious, never less. With no identity we
  # cannot prove a claim is someone else's -- so we report every live claim and let the
  # human decide, rather than pretending there are none.
  #
  # ONE THRESHOLD (luxuryDesk-14, 2026-09-02). This used to be its own SQL -- `expires > now` and
  # nothing else -- while `roster who` and red-owner.py both required the claim to be FRESH too
  # (started < STALE_CLAIM_H=4h ago). Three readers of one row, two rules: a 20h-old 24h-TTL
  # auto-claim on the everything folder printed as STALE on the board and as a LIVE-sibling WARN
  # here, i.e. a dead claim kept the FAIL->WARN downgrade open for a day. The rule now lives in
  # ONE place -- `roster live-claimant` -- and this function asks it. The sqlite fallback below
  # (roster script missing) carries the same freshness clause; if you edit the threshold, edit
  # roster, not this.
  [ -f "$_ROSTER_DB" ] || return 0
  _rc_roster="${ROSTER_BIN:-$HOME/Scripts/roster}"
  if [ -f "$_rc_roster" ] && command -v python3 >/dev/null 2>&1; then
    ROSTER_DB="$_ROSTER_DB" python3 "$_rc_roster" live-claimant --resource "$1" \
      ${GATE_ROSTER_WHO:+--not-me "$GATE_ROSTER_WHO"} 2>/dev/null
    return 0
  fi
  [ -x "$_SQ" ] || return 0
  _rc_base="$(basename "$1")"
  _rc_selfclause=""
  if [ -n "${GATE_ROSTER_WHO:-}" ]; then
    _rc_selfclause="AND who <> '$(printf '%s' "$GATE_ROSTER_WHO" | sed "s/'/''/g")'"
  fi
  "$_SQ" "$_ROSTER_DB" \
    "SELECT who FROM roster WHERE kind='claim' AND expires > strftime('%s','now')
       AND started > strftime('%s','now') - 4*3600
       $_rc_selfclause
       AND (resource='$(printf '%s' "$_rc_base" | sed "s/'/''/g")'
            OR resource='$(printf '%s' "$1" | sed "s/'/''/g")')
     ORDER BY started DESC LIMIT 1;" 2>/dev/null
}

# ── G-H#drill · the sibling-downgrade control must still be a control (2026-08-15) ──
# _roster_other_claimant() turns a FAIL into a WARN -- the most dangerous direction a check
# can move -- and it cannot be exercised in production, so gate-roster-drill.sh exists to
# exercise it offline. Nothing ran it. Its assertion #1 was invalidated by the 2026-08-12
# fail-open fix and it sat red for three days in total silence, which is the same defect as
# a green light that never goes red: an instrument nobody reads. Now the gate reads it.
# The drill EXTRACTS the function from this file at run time, so it also catches the function
# being renamed or moved out from under it.
gate_ran "G-H#drill"
_RD="$HOME/code/darwin-mac-ops/gate-roster-drill.sh"
if [ -x "$_RD" ]; then
  bold "=== G-H#drill · roster downgrade control (offline drill) ==="
  _RD_OUT="$("$_RD" 2>&1)"; _RD_RC=$?
  printf '%s\n' "$_RD_OUT" | tail -3
  case "$_RD_RC" in
    0) : ;;
    2) FAILS+=("G-H#drill CANNOT VERIFY: gate-roster-drill.sh could not run (~/Scripts/sq missing?). Exit 2 is NOT a pass") ;;
    *) FAILS+=("G-H#drill: the sibling-downgrade control FAILED its own drill -- G-H's DIRTY->WARN downgrade is not behaving as specified. Run: bash $_RD") ;;
  esac
else
  WARNS+=("G-H#drill: $_RD missing or not executable -- the sibling-downgrade control is unproven this run")
fi

# ── G-H#roster · the OTHER two roster drills, which were also notes (2026-08-15, acmeLedger-22) ──
# acmeLedger-21's finding was "a drill that is not in a gate is a note, not a control", and it
# wired the one drill it had just repaired. Reading the same sentence against the rest of the
# estate: roster-ghost-drill.sh and roster-identity-drill.sh were never wired either, so the
# board's ghost and identity behaviour was proven only by whoever remembered to type it -- and
# the handoff's verify block IS that remembering, which means the proof lived in a document
# rather than in a run. Both are hermetic (scratch ROSTER_DB, live board never opened) and take
# well under a second, so there was never a cost argument for leaving them out.
gate_ran "G-H#roster"
# sweeper-07 2026-09-27: + roster-fleet-liveness-drill.py (SM 1218512514779186, 30654bd) -- hermetic
# (ROSTER_FLEET_DIR seam, no network, ~2 s) and born an ORPHAN, so G-AW went red at every wrap.
for _rdrill in "$HOME/Scripts/roster-ghost-drill.sh" "$HOME/Scripts/roster-identity-drill.sh" "$HOME/Scripts/roster-fleet-liveness-drill.py"; do
  _rdname="$(basename "$_rdrill")"
  if [ -x "$_rdrill" ]; then
    bold "=== G-H#roster · $_rdname (offline, scratch db) ==="
    _rrun=bash; case "$_rdrill" in *.py) _rrun=python3 ;; esac
    _RG_OUT="$($_rrun "$_rdrill" 2>&1)"; _RG_RC=$?
    printf '%s\n' "$_RG_OUT" | tail -1 | sed 's/^/  /'
    # ONE producer of the name and the remedy -- see gate_roster_line. The bug this replaces
    # was not that the loop lost track of $_rdname (it did not); it was that nothing anywhere
    # asserted the reported name matches the drill that actually failed.
    _RG_LINE="$(gate_roster_line "$_rdrill" "$_RG_RC")"
    case "$_RG_LINE" in
      WARN\|*) WARNS+=("${_RG_LINE#WARN|}") ;;
      FAIL\|*) FAILS+=("${_RG_LINE#FAIL|}") ;;
    esac
  else
    WARNS+=("G-H#roster: $_rdrill missing or not executable -- that roster control is unproven this run")
  fi
done

# ── G-AW#wired · three drills born orphans on 2026-10-08/09 (ncFeynman1009qm, SM 1219367612917959) ──
# G-AW went red on each: no-stash-in-live-lane (774898c), ledger-offbox PAN gate (235e130) and
# session-out --cleared --function (3253dd5). All hermetic (scratch repos/state, stub lessons.py),
# all green and under ~5 s on feynman 2026-10-09, so there was no cost argument for a baseline row.
gate_ran "G-AW#wired"
for _wdrill in "$HOME/Scripts/claude-hooks/no-stash-in-live-lane-drill.sh" "$HOME/Scripts/ledger-offbox-pan-drill.sh" "$HOME/Scripts/session-out-function-drill.sh" \
  "$HOME/Scripts/breath-jot-drill.sh" "$HOME/Scripts/qa-watch-ghost-drill.sh" "$HOME/Scripts/roster-mint-drill.sh" "$HOME/Scripts/virtiofsd-watch-drill.sh" \
  "$HOME/Scripts/session-out-deleted-attrib-drill.sh" "$HOME/Scripts/session-out-twoseats-drill.sh"; do   # 2nd row: orphans until 2026-12-21, one red on the Mac unseen; 3rd: until 2027-01-01
  _wdname="$(basename "$_wdrill")"
  if [ -f "$_wdrill" ]; then
    bold "=== G-AW#wired · $_wdname (offline) ==="
    _WD_OUT="$(bash "$_wdrill" </dev/null 2>&1)"; _WD_RC=$?
    printf '%s\n' "$_WD_OUT" | tail -1 | sed 's/^/  /'
    [ "$_WD_RC" -eq 0 ] || FAILS+=("G-AW#wired: $_wdname failed (rc $_WD_RC) -- that control can no longer be shown to refuse. Run: bash $_wdrill")
  else
    WARNS+=("G-AW#wired: $_wdrill missing -- that control is unproven this run")
  fi
done

# G-H #22c (acmeLedger-25, 2026-08-15) — ATTRIBUTION BY NAME, when no repo claim covers it.
# #22b attributes dirt by roster CLAIM on the repo. That misses the commonest multi-session
# case there is: a sibling drops HANDOFF-<theirSlug>-N.md into the everything folder, which
# nobody claims because nobody edits "the downloads repo" as a unit. Measured 2026-08-15:
# opus-pitchingMachine-2's untracked HANDOFF-pitchingMachine-2.md was the ONLY thing standing
# between a clean estate and a PASS, and the two exits G-H's own header warns about were back:
# commit a sibling's unfinished handoff, or lie. So: if EVERY dirty path in a repo carries a
# LIVE sibling's session slug in its basename, downgrade to WARN naming them.
# Deliberately narrow, and fail-closed in both directions -- ONE unattributable path and the
# whole repo stays a FAIL, so this can never launder your own mess in with theirs.
_paths_owned_by_sibling() {   # <repo-path> <porcelain> -> claimant name, or empty
  [ -f "$_ROSTER_DB" ] || return 0
  [ -x "$_SQ" ] || return 0
  local _slugs _who _p _st _hit _found="" _line
  # session rows only: a slug is 'opus-pitchingMachine-2' and the file says 'pitchingMachine-2',
  # so strip the tier prefix. Skip our own identity and slugs too short to be evidence.
  _slugs="$("$_SQ" "$_ROSTER_DB" \
     "SELECT who FROM roster WHERE kind='session' AND expires > strftime('%s','now');" 2>/dev/null)"
  [ -n "$_slugs" ] || return 0
  while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    _p="${_line:3}"; _p="${_p##* -> }"; _p="${_p%\"}"; _p="${_p#\"}"
    _p="$(basename "$_p")"
    _hit=""
    while IFS= read -r _who; do
      [ -n "$_who" ] || continue
      [ "$_who" = "${GATE_ROSTER_WHO:-}" ] && continue
      _slug="${_who#*-}"                      # opus-pitchingMachine-2 -> pitchingMachine-2
      [ "${#_slug}" -ge 8 ] || continue        # too short to be evidence of anything
      case "$_p" in *"$_slug"*) _hit="$_who"; break ;; esac
    done <<EOF_SLUGS
$_slugs
EOF_SLUGS
    [ -n "$_hit" ] || return 0                 # one unattributable path => attribute nothing
    _found="$_hit"
  done <<EOF_DIRT
$2
EOF_DIRT
  printf '%s' "$_found"
}

# G-H #22c-content (smDrainGateAttrib inning 6, 2026-09-03 — SM 1217804787201829, 1217662331160616).
# ATTRIBUTION BY THE FILE'S OWN SIGNATURE, when the filename says nothing.
# #22c above matches a live sibling's slug against the dirty path's BASENAME. That is the wrong
# unit for ~/repos/claude-blackbook — the one repo EVERY session writes and NOBODY claims, because
# nobody edits "the wisdom tree" as a unit. A lessons leaf is named for its SUBJECT, never for its
# author, so #22c can never attribute one, and the anonymous FAIL below then tells whoever wraps
# first that a sibling's staged `record-outcome` bumps are theirs to commit. Measured twice:
# 2026-08-24 (wealthTensor-105, six staged leaves, every one carrying `contributor: opus-acmeLedger-37`)
# and 2026-08-20 (acmeLedger-30, `passes:` bumps on wealthTensor-99's leaves). Both times the
# evidence was INSIDE the artifact and no rung looked at it.
# DO NOT fix this by loosening the slug match — the card says so and it is right: normalising
# `wealthTensor-99` to match any path under `wealth-tensor/` is attribution by PROJECT, and it
# would let a wrapping session launder its own edits into any directory a sibling works in.
# So ask ~/Scripts/attribute.py, the estate's ONE attribute(artifact)->owner function, whose
# `path:` rung 1 is exactly this question: does the file DECLARE its author, roster-shaped, in its
# own frontmatter or comment header? A declaration, never a citation.
# NARROW ON PURPOSE: only the CONTENT rung counts here. attribute.py's ladder also falls through
# to the claim journal, the last commit body and a repo-level answer — #22e and #22f already own
# those questions, further down, with their own wording. Accepting the repo-level fallback here
# would let a weaker answer pre-empt a stronger one, so the `how` field is checked and anything
# that is not `frontmatter <field>:` / `header <field>:` is declined.
# Fail-closed EXACTLY like #22c: every dirty path must come back SIBLING-by-signature, or this
# rung attributes NOTHING and the ladder continues unchanged.
_ATTRIBUTE_PY="${ATTRIBUTE_PY:-$HOME/Scripts/attribute.py}"
_paths_owned_by_content() {   # <repo-path> <porcelain> -> "who[,who]" or empty
  [ -f "$_ATTRIBUTE_PY" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  local _line _p _v _verdict _rest _owner _how _all="" _T
  _T=$'\t'
  while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    _p="${_line:3}"; _p="${_p##* -> }"; _p="${_p%\"}"; _p="${_p#\"}"
    [ -f "$1/$_p" ] || return 0                       # deleted / unreadable -> attribute nothing
    _v="$(ROSTER_DB="$_ROSTER_DB" GATE_ROSTER_WHO="${GATE_ROSTER_WHO:-}" \
            python3 "$_ATTRIBUTE_PY" who "path:$1/$_p" \
            ${GATE_ROSTER_WHO:+--who "$GATE_ROSTER_WHO"} 2>/dev/null | head -1)"
    [ -n "$_v" ] || return 0
    _verdict="${_v%%${_T}*}"; _rest="${_v#*${_T}}"
    [ "$_rest" = "$_v" ] && return 0                  # no tabs = no answer
    _owner="${_rest%%${_T}*}"; _how="${_rest#*${_T}}"
    [ "$_verdict" = "SIBLING" ] || return 0           # MINE / ORPHAN / TRANSFERRED -> not this rung
    [ -n "$_owner" ] && [ "$_owner" != "-" ] || return 0
    case "$_how" in frontmatter\ *|header\ *) ;; *) return 0 ;; esac   # signature rung ONLY
    case ",$_all," in *",$_owner,"*) ;; *) _all="${_all:+$_all,}$_owner" ;; esac
  done <<EOF_DIRT
$2
EOF_DIRT
  printf '%s' "$_all"
}

# G-H #22e (luxuryDesk-03, 2026-09-01 — SM 1218069101293488, fix 4 of the priority card 1217971802676167).
# ATTRIBUTION BY AUTHOR, when the lease is gone. #22b attributes dirt by a LIVE roster claim and
# the roster prunes claims on TTL, so a sibling that went quiet for four hours had its in-flight
# uncommitted work re-graded from "WARN, theirs" to "FAIL, unowned" for every other desk -- and
# the remedy a FAIL prescribes is "commit it", i.e. commit a stranger's half-finished paragraph.
# `roster claim` now also appends to a CLAIM JOURNAL the roster never prunes, and red-owner.py
# (ceo-desk) feeds the dirty repo through the SAME table the AAR family uses (ADR-002):
#   MINE         the journal says I claimed it           -> FAIL (yours; commit or stash it)
#   SIBLING      author is a LIVE session, claim lapsed  -> WARN naming them (their wrap owes it)
#   TRANSFERRED  a State Machine card owns it            -> WARN naming the card
#   ORPHAN+name  author is DEAD                          -> FAIL that NAMES the author; `ceo transfer --key repo:<name>`
#   ORPHAN       nobody ever claimed it                  -> the old anonymous FAIL (now the exception)
# Fail-closed: red-owner missing/broken -> empty answer -> the anonymous FAIL below, unchanged.
# RED_OWNER is honoured so gate-roster-drill.sh can point at a scratch journal (same ROSTER_DB dirname).
_RED_OWNER="${RED_OWNER:-$HOME/repos/ceo-desk/red-owner.py}"
_gv_owner_verdict() {   # -> "<TOKEN>[<TAB>detail]": SIBLING, OWNED, NOTOOL, NORUN, NOJSON — or empty
  # feynmanSync-07 (2026-09-07). This returned EMPTY for FIVE different reasons and the
  # caller printed ONE message for all of them: "no identity (`roster whoami` empty: did
  # you `roster leave` before the gate?)". On feynman that sentence is simply FALSE --
  # whoami answers correctly, and what actually failed is that red-owner cannot reach
  # Asana from a box with no token (P8). A remedy aimed at the wrong cause is worse than
  # no remedy: it sends the next session to re-check a thing that was never broken.
  #
  # And the fifth cause is not a failure at all. Rows exist and at least one red is
  # genuinely MINE or an ORPHAN -- a real, actionable finding -- and it was being reported
  # as a broken instrument. Both directions of the same mistake, in one empty string.
  #
  # (Third instance in this session of one disease: an empty result read as a specific
  # diagnosis. The other two were the ratification census calling an un-cloned repo's
  # ratification STALE, and its uncaught launchctl FileNotFoundError arriving as
  # "an exception record excuses a subject that no longer exists".)
  [ -f "$_RED_OWNER" ] || { printf 'NOTOOL\t%s' "$_RED_OWNER"; return 0; }
  command -v python3 >/dev/null 2>&1 || { printf 'NOTOOL\tpython3 is not on PATH'; return 0; }
  _gv_err="$(mktemp "${TMPDIR:-/tmp}/gv-owner.XXXXXX")" || { printf 'NORUN\tmktemp failed'; return 0; }
  _gv_out="$(ROSTER_DB="$_ROSTER_DB" python3 "$_RED_OWNER" attribute ${GATE_ROSTER_WHO:+--who "$GATE_ROSTER_WHO"} --days 7 --json 2>"$_gv_err")"
  _gv_rc=$?
  # red-owner's exit contract (cmd_attribute): 0 = ran, nothing yours; 1 = RAN and found reds that ARE
  # yours or ORPHANS (the JSON is on stdout -- render it); 2 = could not verify (no identity, the gate
  # did not run). rc 1 used to be lumped in with NORUN here, so six real orphans on feynman (four -06
  # lessons + two braatzio-plan commits) read as "the instrument is broken" instead of "here are the
  # reds" -- the fourth instance of the one disease this block already documents (smDrainDesk-09, 2026-09-07).
  if [ "$_gv_rc" -ge 2 ]; then
    printf 'NORUN\trc=%s %s' "$_gv_rc" "$(head -1 "$_gv_err" 2>/dev/null | cut -c1-110)"
    rm -f "$_gv_err"; return 0
  fi
  rm -f "$_gv_err"
  printf '%s\n' "$_gv_out" \
    | python3 -c '
import json, sys
data = None
for line in sys.stdin:                      # red-owner prints its human table on stdout too
    s = line.strip()
    if s.startswith("["):
        try:
            data = json.loads(s); break
        except Exception:
            pass
if data is None:
    print("NOJSON"); sys.exit(0)            # ran, but said nothing a parser can read
if not data:
    # ZERO reds, while the gate that feeds this block just reported one. The attributor
    # and the gate disagree, and that is its own answer -- not "all the reds were repos".
    # Measured on feynman: red-owner prints "reds=0  gate_rc=1" and returns [], because
    # it cannot reach Asana here. Falling through to the empty string sent G-V to blame
    # the session identity, which was never the problem.
    print("NOREDS"); sys.exit(0)
rows = [r for r in data if not str(r.get("key", "")).startswith("repo:")]
if not rows:
    sys.exit(0)                             # repos are G-H#22e s business, not G-V s
if all(r.get("verdict") in ("SIBLING", "TRANSFERRED") for r in rows):
    owners = sorted({(r.get("owner") or r.get("reason") or "?") for r in rows})
    print("SIBLING\t" + ",".join(owners))
else:
    bad = sorted({str(r.get("verdict")) for r in rows
                  if r.get("verdict") not in ("SIBLING", "TRANSFERRED")})
    print("OWNED\t" + ",".join(bad))       # a REAL finding, not an instrument failure
' 2>/dev/null | head -1
}

# G-H #22j (feynmanSync-12, 2026-09-08 -- found on this session's own wrap). THE RUNG THAT
# ASKS WHAT, NOT WHO. Every other rung in this ladder asks one question in a different voice:
# #22c by filename, #22c-content by signature, #22e by claim journal, #22f by mtime window,
# #22g-unrostered by the last commit's clock. Six ways to answer "WHOSE half-finished work is
# this" -- and not one of them ever asks whether the dirt is AUTHORED WORK AT ALL.
#
# MEASURED, on the gate run that found it: ~/repos/claude-blackbook read ORPHAN, author
# `fable-braatz911-01`, carrying the standing instruction "Do NOT commit a dead session's
# half-finished work as your own". The two dirty paths were `state/sm-intake/intake.jsonl`
# (one appended line) and `state/sm-intake/motd.json` (a regenerated timestamp and a counter).
# Neither has an author in the sense this ladder means. A TOOL wrote them; the session that
# happened to run the tool then died, which converted a daemon tick into an orphan.
#
# AND THE ESTATE HAS BEEN OVERRULING THIS BY HAND FOR TWO WEEKS. 51 commits in 14 days carry
# `state/` in claude-blackbook, and their own subject lines are the evidence:
#     "state(sm-intake): carry estate-sync-watch's tick (daemon, append-only)"
#     "sm-intake: carry one journal line -- written by fable-smDrainDesk-10, not by me"
# Sessions have been writing, in prose, in a commit message, the exact attribution the gate
# refused to make. Meanwhile the gate's prescribed remedy -- a State Machine card, the red left
# red for its taker -- would file a card whose subject is a JSON timestamp. Nobody takes that
# card, so the red recurs on every wrap and people learn to scroll past it. That is the disease
# the roll call exists to treat, arriving through the front door.
#
# DECLARED, NEVER INFERRED. Same fence as the manifest's `parent` column, same idiom as
# portability-guard.allow: a repo declares its OWN generated paths in `.gate-generated` at its
# root, one `<glob><TAB><why>` row each, and A ROW WITH NO `why` IS NOT A DECLARATION. The
# allowlist is a record of intent, not a snooze button. A central list would have to be edited
# on one box for a repo that lives on both; a file in the repo travels with it.
#
# THE FENCE THAT MATTERS: this fires ONLY when EVERY dirty path is declared. One undeclared
# path and the whole repo falls through to the ladder below, unchanged -- so a real edit can
# never be smuggled in beside a tick. Fail-closed in every other direction: no `.gate-generated`,
# an unreadable one, a declaration with no usable rows, or no dirt at all each answer empty,
# which is exactly the behaviour that shipped before this rung existed.
#
# It sits BELOW the live-claimant rung deliberately. A repo somebody is holding stays "do NOT
# commit" whatever the dirt looks like; this rung only ever speaks where the alternative was an
# unowned red.
#
# FOR ANYONE EXTENDING IT: the globs are compared with `case`, the shell's own pattern matcher,
# and are never word-split. `for tok in $globs` would PATHNAME-EXPAND them into filenames before
# the comparison -- which is precisely how G-AQ#selfcount's first cut went blind on the one
# input it existed for (feynmanSync-11 LUT). `read` does no pathname expansion; keep it that way.
_dirt_all_generated() {   # <repo-path> <porcelain> -> "<matched-globs>\t<note>" or empty
  local _decl="$1/.gate-generated" _line _p _glob _why _hit _matched="" _rows=""
  [ -f "$_decl" ] || return 0
  [ -r "$_decl" ] || return 0
  [ -n "$2" ] || return 0
  # The declaration, read first. A row needs BOTH a glob and a non-blank reason to count.
  # `|| [ -n "$_line" ]` so a final row with no trailing newline is not silently dropped.
  while IFS= read -r _line || [ -n "$_line" ]; do
    case "$_line" in ''|'#'*) continue ;; esac
    _glob="${_line%%	*}"
    _why="${_line#*	}"
    [ "$_why" != "$_line" ] || continue                       # no TAB at all -> not a declaration
    [ -n "$_glob" ] || continue
    case "$_why" in *[![:space:]]*) ;; *) continue ;; esac     # blank reason -> not a declaration
    _rows="$_rows$_glob
"
  done < "$_decl"
  [ -n "$_rows" ] || return 0
  # EVERY dirty path must match at least one declared glob, or nothing is attributed.
  while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    _p="${_line:3}"; _p="${_p##* -> }"; _p="${_p%\"}"; _p="${_p#\"}"
    # A PATH ENDING IN `/` IS A DIRECTORY SUMMARY, NOT A PATH, and it can never satisfy a
    # declaration. `git status --porcelain` collapses a wholly-untracked directory to a single
    # `?? dir/` row, listing NOTHING of what is inside it -- and a declared glob ending in `*`
    # MATCHES that row, because `*` also matches the empty string. So `state/sm-intake/*` would
    # have excused `?? state/sm-intake/` and, with it, every unlisted file underneath. Found by a
    # control that had been passing for the WRONG reason; the honest answer is to refuse, because
    # nothing here can know what git did not list.
    case "$_p" in */) return 0 ;; esac
    _hit=""
    while IFS= read -r _glob; do
      [ -n "$_glob" ] || continue
      case "$_p" in $_glob) _hit="$_glob"; break ;; esac
    done <<EOF_GLOBS
$_rows
EOF_GLOBS
    [ -n "$_hit" ] || return 0                                # one undeclared path => the ladder
    case " $_matched " in *" $_hit "*) ;; *) _matched="$_matched $_hit" ;; esac
  done <<EOF_DIRT
$2
EOF_DIRT
  [ -n "$_matched" ] || return 0
  printf '%s\t%s' "${_matched# }" "a tool wrote it and no session authored it"
}

_dirt_author_verdict() {   # <repo-path> -> "VERDICT<TAB>author<TAB>note" or empty
  [ -f "$_RED_OWNER" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0
  ROSTER_DB="$_ROSTER_DB" GATE_ROSTER_WHO="${GATE_ROSTER_WHO:-}" \
    python3 "$_RED_OWNER" repo-owner "$1" ${GATE_ROSTER_WHO:+--who "$GATE_ROSTER_WHO"} 2>/dev/null | head -1
}

# G-H #22f (deskTenancy-01, 2026-09-02 — caught live by luxuryDesk-18: cloud-cekuC4JA's n8n-stack
# files were written 10:53–10:57 while cekuC4JA was on the roster, no claim, no journal row, and
# the gate told -18 the dirt was YOURS). ATTRIBUTION BY MTIME, when nobody claimed anything at all.
# A live sibling's roster window is [started .. now]. If EVERY dirty path's mtime falls inside the
# window of a live sibling, the dirt is that sibling's until proven otherwise: WARN "claim owed by
# X" (they owe a `roster claim`), never the anonymous FAIL that tells this desk to commit it.
#   · one unattributable path (deleted, unstat-able, older than every sibling) => attribute
#     NOTHING (fail-closed; the FAIL below is unchanged)
#   · several siblings cover it => name them all; still a WARN, still "claim owed by"
#   · this desk's OWN window also covers it => said out loud in the note, because your dirt has
#     the same mtimes; the journal (MINE) still outranks this (present tense wins, #22e first)
# Answer shape: "<who[,who]><TAB><note>" or empty. Bash + sqlite3 + stat only (drillable by extract).
_dirt_mtime_sibling() {   # <repo-path> <porcelain> -> "who[,who]<TAB>note" or empty
  [ -f "$_ROSTER_DB" ] || return 0
  [ -x "$_SQ" ] || return 0
  local _now _rows _mine_start="" _who _st _line _p _mt _cands="" _all="" _first=1 _c _keep _note _in
  _now="$(date +%s)"
  # deskTenancy-02 (#22i): a window is a LIVE sibling's by THE ONE LIVENESS RULE -- seen within
  # QUIET_H -- not merely an unexpired one. `expires` is a 24h TTL: a sibling quiet for 7h still
  # "covered" every mtime here while `roster who` called it quiet in the same breath. Ask roster
  # for the number (never copy it); an older DB without last_seen falls back to started.
  local _qh _seen_col
  _qh="$(python3 "$HOME/Scripts/roster" constants 2>/dev/null | python3 -c 'import json,sys; print(int(json.load(sys.stdin)["QUIET_H"]))' 2>/dev/null)"
  [ -n "$_qh" ] || _qh=6
  if "$_SQ" "$_ROSTER_DB" "PRAGMA table_info(roster);" 2>/dev/null | grep -q '|last_seen|'; then
    _seen_col="COALESCE(last_seen,started)"; else _seen_col="started"; fi
  _rows="$("$_SQ" -separator '|' "$_ROSTER_DB" \
     "SELECT who, started FROM roster WHERE kind='session' AND expires > $_now AND $_seen_col > $_now - $_qh*3600;" 2>/dev/null)"
  [ -n "$_rows" ] || return 0
  while IFS='|' read -r _who _st; do
    [ -n "$_who" ] || continue
    if [ "$_who" = "${GATE_ROSTER_WHO:-}" ]; then _mine_start="$_st"; continue; fi
    _all="$_all$_who=$_st "
  done <<EOF_ROWS
$_rows
EOF_ROWS
  [ -n "$_all" ] || return 0                     # no live sibling => nothing to attribute to
  while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    case "$_line" in " D "*|"D  "*) return 0 ;; esac   # a deleted path has no mtime: fail-closed
    _p="${_line:3}"; _p="${_p##* -> }"; _p="${_p%\"}"; _p="${_p#\"}"
    _mt="$(stat -c %Y "$1/$_p" 2>/dev/null || stat -f %m "$1/$_p" 2>/dev/null)"
    [ -n "$_mt" ] || return 0                    # unstat-able => fail-closed
    _keep=""
    for _c in $_all; do
      _st="${_c#*=}"; _who="${_c%%=*}"
      [ "$_mt" -ge "$_st" ] || continue          # written BEFORE this sibling sat down
      _in=0
      if [ "$_first" = 1 ]; then _in=1; else case " $_cands " in *" $_who "*) _in=1 ;; esac; fi
      [ "$_in" = 1 ] && _keep="$_keep $_who"     # a candidate must cover EVERY path (intersection)
    done
    _cands="${_keep# }"; _first=0
    [ -n "$_cands" ] || return 0                 # one path nobody's window covers => nothing
  done <<EOF_DIRT
$2
EOF_DIRT
  [ -n "$_cands" ] || return 0
  _note="every dirty path's mtime falls inside their live roster window"
  if [ -n "$_mine_start" ] && [ -n "$_mt" ] && [ "$_mt" -ge "$_mine_start" ]; then
    _note="$_note — and inside YOURS too: if this is your work, \`roster claim\` it and commit"
  fi
  printf '%s\t%s' "$(printf '%s' "$_cands" | tr ' ' ',')" "$_note"
}

# G-H #22h (nightCrew i234, SM 1218799021417865 -- dead-letter bounced 2026-09-10,
# opus-freshCanary-03: "wrap gate blames the wrapping session for a dirty file older than its own
# join"). #22c/#22c-content/#22e/#22f/#22g above all answer "whose is it" by asking the roster
# about SOMEONE ELSE; none of them asks the one question that costs nothing -- was THIS DESK even
# here yet? A file written before my own `roster join` cannot be my half-finished work, no live
# sibling or claim journal row needed to say so. Measured 2026-09-10: HEAD mtime 16:40 local, this
# session's own join 18:44:45Z -- two hours later -- and the gate still said "yours" because every
# rung only reasons about OTHER sessions, never about the wrapper's own start time.
_dirt_predates_my_join() {   # <repo-path> <porcelain> -> "latest-mtime<TAB>note" or empty
  [ -n "${GATE_ROSTER_WHO:-}" ] || return 0
  [ -f "$_ROSTER_DB" ] || return 0
  [ -x "$_SQ" ] || return 0
  local _mystart _line _p _mt _latest=0
  _mystart="$("$_SQ" "$_ROSTER_DB" "SELECT started FROM roster WHERE kind='session' AND who='$GATE_ROSTER_WHO' ORDER BY started DESC LIMIT 1;" 2>/dev/null)"
  [ -n "$_mystart" ] || return 0
  while IFS= read -r _line; do
    [ -n "$_line" ] || continue
    case "$_line" in " D "*|"D  "*) return 0 ;; esac   # a deleted path has no mtime: fail-closed
    _p="${_line:3}"; _p="${_p##* -> }"; _p="${_p%\"}"; _p="${_p#\"}"
    _mt="$(stat -c %Y "$1/$_p" 2>/dev/null || stat -f %m "$1/$_p" 2>/dev/null)"
    [ -n "$_mt" ] || return 0                    # unstat-able => fail-closed
    [ "$_mt" -lt "$_mystart" ] || return 0        # one path written AFTER I joined => not this rung
    [ "$_mt" -gt "$_latest" ] && _latest="$_mt"
  done <<EOF_DIRT
$2
EOF_DIRT
  [ "$_latest" -gt 0 ] || return 0
  printf '%s\t%s' "$_latest" "every dirty path predates this session's own roster join ($GATE_ROSTER_WHO)"
}

# G-H #22g-unrostered (smDrainHandoff inning 2, 2026-09-03 — SM 1218125780430801, found by
# big_worker-smBacklog-5 at its own wrap). ATTRIBUTION WHEN THE ACTOR IS NOT ON THE ROSTER AT ALL.
# #22c (filename), #22c-content (signature), #22e (claim journal) and #22f (live sibling's mtime
# window) all ask the ROSTER, in four different voices, who a dirty path belongs to. Every one of
# them is blind to the same actor: a session doing consequential work on darwin WITHOUT running
# `roster join`. The roster cannot see it by construction, so all four decline — and the fallback
# beneath them asserts "so it is being reported as YOURS", which is not a weaker answer, it is a
# WRONG one. Measured 2026-09-02T22:20Z: ~/repos/book-typeset failed smBacklog-5's wrap with 6
# uncommitted changes and 1 unpushed commit, HEAD 846a4d3 authored NINE MINUTES earlier by a
# session with no roster row at all (`roster who` listed exactly one session: smBacklog-5, which
# had never opened that repo).
# WHY IT IS WORSE THAN NOISE, and why this rung exists: a FAIL is doctrine-blocking, so the only
# move the gate leaves the wrapping session is to COMMIT AND PUSH A SIBLING'S IN-FLIGHT WORK —
# a half-finished state under the wrong author, racing the sibling's own commit. The gate's
# remedy is more dangerous than the condition it reports. smBacklog-5 refused and carded it.
# THE EVIDENCE THIS RUNG ADDS, and it is the one thing none of the four look at: a repo cannot
# commit itself. If HEAD landed inside the live window (QUIET_H, the ONE liveness rule, asked of
# `roster constants` — never copied) then SOMEBODY was working here minutes ago, and every roster
# rung above just said it knows of nobody who holds this repo — including you. So the honest
# verdict is UNATTRIBUTED, and it is a WARN that names the commit and hands the reader BOTH
# branches, rather than a FAIL that picks the wrong one for them.
# NARROW ON PURPOSE — this is a FAIL->WARN downgrade, the most dangerous direction a control can
# move, so it buys exactly the case it was carded for and nothing else:
#   · HEAD older than QUIET_H => NOTHING is attributed and the anonymous FAIL stands unchanged.
#     That is deliberate: weeks of uncommitted work in a repo nobody has touched is the bite the
#     check was BUILT for (Jason's), and it has no recent actor to point at.
#   · it never absolves. The WARN says out loud that if the dirt IS yours you owe a `roster claim`
#     and a commit before you wrap — the rung declines to guess, it does not grant an amnesty.
#   · fail-closed on every missing tool, non-repo, empty log or unparseable timestamp.
# NOT FIXED HERE, on purpose (see the handoff): the UNPUSHED branch keeps its unconditional FAIL.
# Its message never asserts ownership — it says "$ahead unpushed commit(s)" and stops — so it is
# not telling the lie this card is about, and freshly-unpushed work is exactly what that check is
# for. Card fix 3 (the roster should NOTICE an unrostered author) is upstream of this file.
# Answer shape: "<note>" or empty. git + date only, so the drill can extract and execute it.
_dirt_recent_unrostered() {   # <repo-path> -> "<note>" or empty
  command -v git >/dev/null 2>&1 || return 0
  local _l _h _ct _an _now _qh _age _mins
  _l="$(git -C "$1" log -1 --format='%h	%ct	%an' 2>/dev/null)" || return 0
  [ -n "$_l" ] || return 0                       # no commits at all => no actor to point at
  _h="${_l%%	*}"; _l="${_l#*	}"
  _ct="${_l%%	*}"; _an="${_l#*	}"
  case "$_ct" in ''|*[!0-9]*) return 0 ;; esac    # unparseable timestamp => fail-closed
  _qh="$(python3 "$HOME/Scripts/roster" constants 2>/dev/null \
         | python3 -c 'import json,sys; print(int(json.load(sys.stdin)["QUIET_H"]))' 2>/dev/null)"
  case "$_qh" in ''|*[!0-9]*) _qh=6 ;; esac       # roster unavailable => the same default #22f uses
  _now="$(date +%s)"
  _age=$(( _now - _ct ))
  [ "$_age" -ge 0 ] || return 0                   # a clock-skewed future commit proves nothing
  [ "$_age" -le $(( _qh * 3600 )) ] || return 0   # stale HEAD => no recent actor => FAIL stands
  _mins=$(( _age / 60 ))
  printf 'HEAD %s was authored by "%s" %s min ago — inside the live window (QUIET_H=%sh) — in a repo NO live roster session claims, including you' \
    "$_h" "$_an" "$_mins" "$_qh"
}

gate_ran "G-H"
bold "=== G-H #22 · repo hygiene sweep (${#REPOS[@]} repos across ${#ROOTS[@]} roots) ==="
for repo in "${REPOS[@]}"; do
  cd "$repo" || continue
  name="${repo/#$HOME/~}"
  [ "$DO_FETCH" -eq 1 ] && git fetch --quiet 2>/dev/null
  # G-H#stat (carded by acmeLedger-28, landed by acmeLedger-30). `git status` decides a file
  # is modified from STAT DATA -- mtime, size, inode -- before it ever compares content, so a
  # file that was merely TOUCHED reports ` M` while `git diff` finds nothing at all. This gate
  # runs scripts out of these very repos, so it touches its own. Refreshing the index first
  # reconciles the two. The `|| true` is load-bearing: update-index --refresh exits NON-ZERO
  # when it finds genuinely modified files, which is the normal case for a repo with real work
  # in it, and letting that escape would turn this fix into a worse bug than the one it repairs.
  # Why bother over a phantom: a control that cries wolf gets waved through, and a gate that
  # fails on a file nobody edited trains the next session to wave through a real failure.
  git update-index --refresh >/dev/null 2>&1 || true
  dirty="$(git status --porcelain 2>/dev/null)"
  branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)"
  has_remote=0; [ -n "$(git remote 2>/dev/null)" ] && has_remote=1
  if git rev-parse --abbrev-ref --symbolic-full-name @{u} >/dev/null 2>&1; then
    ahead="$(git rev-list --count @{u}..HEAD 2>/dev/null || echo 0)"; tracking="ok"
  else
    ahead=0; tracking="none"
  fi

  flags=""; level="ok"
  # Hoisted out of the DIRTY branch by acmeLedger-30: the UNPUSHED branch below needs the
  # same answer, and a repo can be perfectly clean while a sibling holds unpushed commits.
  _claimant="$(_roster_other_claimant "$repo")"
  if [ -n "$dirty" ]; then
    nd="$(printf '%s\n' "$dirty" | grep -c .)"
    if [ -n "$_claimant" ]; then
      flags="$flags DIRTY($nd,claimed:$_claimant)"
      if [ -n "${GATE_ROSTER_WHO:-}" ]; then
        WARNS+=("$name: $nd uncommitted change(s) — LIVE roster claim by '$_claimant', i.e. ANOTHER session's work in flight. Do NOT commit it. Verify: ~/Scripts/roster who")
      else
        WARNS+=("$name: $nd uncommitted change(s) — LIVE roster claim by '$_claimant', and THIS session did not export GATE_ROSTER_WHO so I cannot tell whether that is you. If it is you, commit it; if it is not, DO NOT — it is another session's work in flight. Verify: ~/Scripts/roster who")
      fi
      [ "$level" = ok ] && level="WARN"
    elif _gen="$(_dirt_all_generated "$repo" "$dirty")"; [ -n "$_gen" ]; then
      _TG=$'\t'; _genglobs="${_gen%%${_TG}*}"; _gennote="${_gen#*${_TG}}"
      flags="$flags DIRTY($nd,generated)"
      WARNS+=("$name: $nd uncommitted change(s) — GENERATED STATE, not authored work: every dirty path matches a declared glob in $(basename "$repo")/.gate-generated ($_genglobs — $_gennote). A daemon tick has no author, so there is nobody to attribute it to and nothing to card. Carry it: git -C $repo commit -m 'state: carry the tick (daemon, append-only)' -- $_genglobs && git -C $repo push  (a PATHSPEC commit, not \`add -A\`: roster-brake blocks the add -A shape, and a pathspec cannot sweep in a path that appeared between this gate run and the commit — a race the fence above cannot see)  (G-H#22j — ONE undeclared path and this repo falls straight back to the attribution ladder)")
      [ "$level" = ok ] && level="WARN"
    else
      _owner="$(_paths_owned_by_sibling "$repo" "$dirty")"
      if [ -n "$_owner" ]; then
        flags="$flags DIRTY($nd,named:$_owner)"
        WARNS+=("$name: $nd uncommitted change(s) — every path names LIVE session '$_owner' (G-H#22c attribution by filename, no repo claim covers it). Do NOT commit it. Verify: ~/Scripts/roster who")
        [ "$level" = ok ] && level="WARN"
      elif _cowner="$(_paths_owned_by_content "$repo" "$dirty")"; [ -n "$_cowner" ]; then
        flags="$flags DIRTY($nd,signed:$_cowner)"
        WARNS+=("$name: $nd uncommitted change(s) — every path is SIGNED by LIVE session '$_cowner' in its own front matter (G-H#22c-content attribution by the artifact's declaration, no repo claim covers it and the filenames name nobody). Do NOT commit it. Verify: for f in $(cd \"$repo\" && git diff --name-only HEAD); do grep -m1 contributor: \"$f\"; done")
        [ "$level" = ok ] && level="WARN"
      else
        _paths="$(printf '%s\n' "$dirty" | head -6 | sed 's/^/    /')"
        [ "$nd" -gt 6 ] && _paths="$_paths
    ... and $((nd - 6)) more"
        # G-H#22e — the lease is gone; ask the journal who the AUTHOR was before calling it anonymous.
        _av="$(_dirt_author_verdict "$repo")"
        _T=$'\t'; _averdict="${_av%%${_T}*}"; _arest="${_av#*${_T}}"; _aauthor="${_arest%%${_T}*}"; _anote="${_arest#*${_T}}"
        [ "$_av" = "$_averdict" ] && { _aauthor=""; _anote=""; }   # no tabs = no answer
        case "$_averdict" in
          SIBLING)
            flags="$flags DIRTY($nd,author:$_aauthor)"
            WARNS+=("$name: $nd uncommitted change(s) — author '$_aauthor' is a LIVE session whose repo claim has LAPSED ($_anote; G-H#22e attribution by claim journal). Their wrap owes it, not yours. Do NOT commit it. Verify: ~/Scripts/roster who")
            [ "$level" = ok ] && level="WARN" ;;
          TRANSFERRED)
            flags="$flags DIRTY($nd,transferred)"
            WARNS+=("$name: $nd uncommitted change(s) — TRANSFERRED: a State Machine card owns this dirt ($_anote). Do NOT commit it; the card's taker will. ~/Scripts/ceo reds for the ledger")
            [ "$level" = ok ] && level="WARN" ;;
          ORPHAN)
            if [ -n "$_aauthor" ]; then
              flags="$flags DIRTY($nd,orphan:$_aauthor)"
              FAILS+=("$name: $nd uncommitted change(s) — author '$_aauthor' is NOT live ($_anote). NOT anonymous, NOT yours: it is an ORPHAN. Name an owner: ~/Scripts/ceo transfer --key repo:$(basename "$repo") --reason \"<why $_aauthor cannot be asked>\"  -- or, NOT a CEO session (ceo says no identity): python3 ~/repos/ceo-desk/red-owner.py transfer --who ${GATE_ROSTER_WHO:-<you>} --key repo:$(basename "$repo") --reason \"...\"  (a State Machine card; the red stays red for its taker). If that command answers \"is not a live red right now\", read WHICH state it names before you card anything by hand: SCOPE gap = red-owner does not scan this root and the remediation can never succeed (fix GATE_ROOTS in red-owner.py); CLEAN = the dirt cleared between this gate run and now, so re-run the gate and nothing is owed. Do NOT commit a dead session's half-finished work as your own:
$_paths")
            elif _mts="$(_dirt_mtime_sibling "$repo" "$dirty")" && [ -n "$_mts" ]; then
              _mtwho="${_mts%%${_T}*}"; _mtnote="${_mts#*${_T}}"
              flags="$flags DIRTY($nd,mtime:$_mtwho)"
              WARNS+=("$name: $nd uncommitted change(s) — claim owed by '$_mtwho' (G-H#22f attribution by mtime: $_mtnote). No claim, no journal row, but they were live when it was written. Do NOT commit it. Verify: ~/Scripts/roster who")
              [ "$level" = ok ] && level="WARN"
            elif _ur="$(_dirt_recent_unrostered "$repo")"; [ -n "$_ur" ]; then
              flags="$flags DIRTY($nd,unattributed)"
              WARNS+=("$name: $nd uncommitted change(s) — UNATTRIBUTED, which is the answer, not a softer way of saying YOURS: $_ur. (G-H#22g-unrostered; #22c, #22c-content, #22e and #22f all declined, and every one of them can only see the roster.) A repo does not commit itself, so somebody was working here — most likely a sibling that never ran `roster join`, the one actor the roster is blind to by construction. Do NOT commit it blind: committing a sibling's in-flight work under your name is worse than the dirty tree it clears. If it IS yours, you owe a claim: ~/Scripts/roster claim $(basename "$repo") — then commit it before you wrap. Verify: git -C $repo log -1 --format='%h %an %ad' --date=iso
$_paths")
              [ "$level" = ok ] && level="WARN"
            elif _pj="$(_dirt_predates_my_join "$repo" "$dirty")" && [ -n "$_pj" ]; then
              _pjmt="${_pj%%${_T}*}"; _pjnote="${_pj#*${_T}}"
              flags="$flags DIRTY($nd,pre-existing)"
              WARNS+=("$name: $nd uncommitted change(s) — PRE-EXISTING (G-H#22h: $_pjnote). Not newly dirtied by you; do NOT commit it blind. If it is yours from an earlier session, \`roster claim\` it and commit. Verify: git -C $repo log -1 --format='%h %an %ad' --date=iso
$_paths")
              [ "$level" = ok ] && level="WARN"
            else
              flags="$flags DIRTY($nd)"
              FAILS+=("$name: $nd uncommitted change(s) — no live roster claim covers this repo, G-H#22c could not attribute every path by filename, the claim journal has NO author for it (G-H#22e), and no live sibling's window covers its mtimes (G-H#22f), so it is being reported as YOURS (G-H#22h also checked: at least one path postdates your own roster join). If it is not, the sibling owes a \`roster claim\`:
$_paths")
              level="FAIL"
            fi ;;
          MINE)
            flags="$flags DIRTY($nd,mine)"
            FAILS+=("$name: $nd uncommitted change(s) — YOURS: the claim journal says you claimed this repo ($_anote). Commit it or stash it before the handoff:
$_paths")
            level="FAIL" ;;
          *)
            if _mts="$(_dirt_mtime_sibling "$repo" "$dirty")" && [ -n "$_mts" ]; then
              _mtwho="${_mts%%${_T}*}"; _mtnote="${_mts#*${_T}}"
              flags="$flags DIRTY($nd,mtime:$_mtwho)"
              WARNS+=("$name: $nd uncommitted change(s) — claim owed by '$_mtwho' (G-H#22f attribution by mtime: $_mtnote). Do NOT commit it. Verify: ~/Scripts/roster who")
              [ "$level" = ok ] && level="WARN"
            elif _ur="$(_dirt_recent_unrostered "$repo")"; [ -n "$_ur" ]; then
              flags="$flags DIRTY($nd,unattributed)"
              WARNS+=("$name: $nd uncommitted change(s) — UNATTRIBUTED, which is the answer, not a softer way of saying YOURS: $_ur. (G-H#22g-unrostered; #22c, #22c-content, #22e and #22f all declined, and every one of them can only see the roster.) A repo does not commit itself, so somebody was working here — most likely a sibling that never ran `roster join`, the one actor the roster is blind to by construction. Do NOT commit it blind: committing a sibling's in-flight work under your name is worse than the dirty tree it clears. If it IS yours, you owe a claim: ~/Scripts/roster claim $(basename "$repo") — then commit it before you wrap. Verify: git -C $repo log -1 --format='%h %an %ad' --date=iso
$_paths")
              [ "$level" = ok ] && level="WARN"
            elif _pj="$(_dirt_predates_my_join "$repo" "$dirty")" && [ -n "$_pj" ]; then
              _pjmt="${_pj%%${_T}*}"; _pjnote="${_pj#*${_T}}"
              flags="$flags DIRTY($nd,pre-existing)"
              WARNS+=("$name: $nd uncommitted change(s) — PRE-EXISTING (G-H#22h: $_pjnote). Not newly dirtied by you; do NOT commit it blind. If it is yours from an earlier session, \`roster claim\` it and commit. Verify: git -C $repo log -1 --format='%h %an %ad' --date=iso
$_paths")
              [ "$level" = ok ] && level="WARN"
            else
              flags="$flags DIRTY($nd)"
              FAILS+=("$name: $nd uncommitted change(s) — no live roster claim covers this repo, G-H#22c could not attribute every path by filename, and no live sibling's window covers its mtimes (G-H#22f), so it is being reported as YOURS (G-H#22h also checked: at least one path postdates your own roster join). If it is not, the sibling owes a \`roster claim\`:
$_paths")
              level="FAIL"
            fi ;;
        esac
      fi
    fi
  fi
  if [ "$ahead" -gt 0 ]; then
    # G-H#22d (acmeLedger-30) — the SAME reasoning the DIRTY branch has carried since S40,
    # applied to UNPUSHED commits, where it never was. Since S35 several sessions routinely
    # share darwin, and a sibling mid-flight normally HAS local commits it has not pushed:
    # it pushes at ITS wrap, not at mine. So every parallel session's gate failed on a
    # sibling's work in progress, and a gate that fails on something you must not touch is a
    # gate that gets waved through. The downgrade is safe for exactly one reason: a roster
    # claim is LEASED and expires, so a LIVE claim means minutes -- not the weeks of unpushed
    # work Jason actually got bitten by, which is what this check exists for. Same predicate
    # as the dirty branch, so gate-roster-drill.sh's control already covers the lookup; that
    # drill now also asserts that BOTH branches consult it, which is the part a unit test of
    # the function alone can never see.
    if [ -n "$_claimant" ]; then
      flags="$flags UNPUSHED($ahead,claimed:$_claimant)"
      if [ -n "${GATE_ROSTER_WHO:-}" ]; then
        WARNS+=("$name: $ahead unpushed commit(s) on $branch — LIVE roster claim by '$_claimant', i.e. ANOTHER session's work in flight. It pushes at ITS wrap, not at yours. Do NOT push it. Verify: ~/Scripts/roster who")
      else
        WARNS+=("$name: $ahead unpushed commit(s) on $branch — LIVE roster claim by '$_claimant', and THIS session did not export GATE_ROSTER_WHO so I cannot tell whether that is you. If it is you, push it; if it is not, DO NOT. Verify: ~/Scripts/roster who")
      fi
      [ "$level" = ok ] && level="WARN"
    else
      flags="$flags UNPUSHED($ahead)"; FAILS+=("$name: $ahead unpushed commit(s) on $branch"); level="FAIL"
    fi
  fi
  if [ "$has_remote" -eq 0 ]; then
    flags="$flags NO-REMOTE"; WARNS+=("$name: no git remote (work is unbacked)"); [ "$level" = ok ] && level="WARN"
  elif [ "$tracking" = "none" ]; then
    flags="$flags no-tracking"; WARNS+=("$name: remote exists but branch '$branch' has no upstream tracking"); [ "$level" = ok ] && level="WARN"
  fi

  case "$level" in
    ok)   [ "$QUIET" -eq 1 ] || printf '  ok    %s\n' "$name" ;;
    WARN) printf '  warn  %-45s%s\n' "$name" "$flags" ;;
    FAIL) printf '  FAIL  %-45s%s\n' "$name" "$flags" ;;
  esac

  # G-H #22b (S40) - ATTRIBUTION, not absolution. A dirty repo is still a BLOCKER; this
  # only says WHOSE. Since S35 several sessions routinely share darwin, and "1 uncommitted
  # change" reads identically whether you left it or a sibling is mid-edit -- and the right
  # response is opposite (commit it / hands off, never commit someone's untested WIP).
  if [ -n "$dirty" ]; then
    _now="$(date +%s)"
    while IFS= read -r _line; do
      [ -n "$_line" ] || continue
      _st="${_line:0:2}"; _p="${_line:3}"
      _p="${_p##* -> }"                       # renames: report the destination
      _p="${_p%\"}"; _p="${_p#\"}"             # git quotes paths with odd characters
      # BSD stat (macOS) and GNU stat (feynman) share no flags. Without the -c fallback
      # _mt was 0 on Linux, the -gt 0 test below was always false, and the SIBLING-SESSION
      # WARNING never fired on feynman -- silently, on the box with the newest sessions.
      # (feynmanSync-01 2026-09-07. Line ~473 already had this fallback; this one did not.)
      _mt="$(stat -c %Y "$_p" 2>/dev/null || stat -f %m "$_p" 2>/dev/null || echo 0)"
      _when="$(stat -f '%Sm' -t '%H:%M' "$_p" 2>/dev/null)"
      [ -n "$_when" ] || _when="$(stat -c %y "$_p" 2>/dev/null | cut -c12-16)"
      [ -n "$_when" ] || _when='--:--'
      _tag=""
      [ "$_mt" -gt 0 ] && [ $((_now - _mt)) -lt 1200 ] \
        && _tag="   <-- touched <20min ago: a SIBLING session may own this (~/Scripts/roster who)"
      printf '          %s %s  (mtime %s)%s\n' "$_st" "$_p" "$_when" "$_tag"
    done < <(printf '%s\n' "$dirty")
  fi
done

# --- G-S · orphan code-island sweep (born 2026-06-22: cogs-mover was gitignored in
#     ~/Scripts AND never made its own repo -> live-bearing code lived in NO git repo,
#     invisible to the sweep above. The .gitignore even CLAIMED it was "its own repo".
#     Force function: any dir a repo's .gitignore excludes that CONTAINS code MUST
#     actually be its own git repo with a remote, or it is an unbacked island = FAIL.) ---
gate_ran "G-S"
bold "=== G-S · orphan code-island sweep (gitignored code dirs must be their own backed repo) ==="
ORPHANS=0
for repo in "${REPOS[@]}"; do
  gi="$repo/.gitignore"
  [ -f "$gi" ] || continue
  while IFS= read -r raw; do
    line="${raw%%#*}"; line="$(echo "$line" | xargs 2>/dev/null)"     # strip comments + surrounding space
    case "$line" in ""|"!"*|*"*"*) continue ;; esac                    # skip blank / negation / glob lines
    case "$line" in */) sub="${line%/}" ;; *) continue ;; esac         # only directory excludes (trailing /)
    base="$(basename "$sub")"                                          # skip build/cache/vendor artifacts (not source we'd back)
    case "$base" in node_modules|.venv|venv|env|dist|build|out|target|__pycache__|.pytest_cache|.cache|.next|.nuxt|coverage|vendor|.git|.idea|.vscode|tmp|temp|.mypy_cache|.ruff_cache) continue ;; esac
    d="$repo/$sub"
    [ -d "$d" ] || continue
    hascode="$(find "$d" -maxdepth 2 \( -name '*.js' -o -name '*.py' -o -name '*.sh' -o -name '*.ts' -o -name 'package.json' \) -not -path '*/node_modules/*' 2>/dev/null | head -1)"
    [ -z "$hascode" ] && continue                                      # only care about dirs that actually hold code
    top="$(cd "$d" && git rev-parse --show-toplevel 2>/dev/null)"
    rem=""; [ "$top" = "$d" ] && rem="$(cd "$d" && git remote get-url origin 2>/dev/null)"
    if [ "$top" != "$d" ] || [ -z "$rem" ]; then
      printf '  ORPHAN %-45s%s\n' "${d/#$HOME/~}" "gitignored code, NOT a backed repo"
      FAILS+=("${d/#$HOME/~}: gitignored code island with no git remote (per .gitignore it should be its own repo) -> git init + gh repo create + push")
      ORPHANS=$((ORPHANS+1))
    else
      [ "$QUIET" -eq 1 ] || printf '  ok     %-45s%s\n' "${d/#$HOME/~}" "-> own repo ($rem)"
    fi
  done < "$gi"
done
[ "$ORPHANS" -eq 0 ] && { [ "$QUIET" -eq 1 ] || echo "  (no orphan code-islands — every gitignored code dir is its own backed repo)"; }
echo

# --- G-W · untracked-keeper sweep (born 2026-07-28: an audit found 105 of 117
#     HANDOFF-*/SESSION-*/BUGREPORT-*/EVIDENCE-* docs in the everything folder were
#     UNTRACKED -- a 90% miss rate on exactly the documents the suspension-bridge method
#     depends on, spanning six weeks. FIVE lessons had already been banked about the trap
#     and none stopped the sixth occurrence, because it fires at WRAP TIME when nobody is
#     searching the corpus for git advice.
#
#     WHY NO EXISTING CHECK CATCHES IT: the dirty/unpushed sweep above reasons about
#     TRACKED files. An IGNORED file is not "uncommitted work", so the gate says PASS --
#     correctly, and uselessly. G-S covers the same blind spot for gitignored CODE dirs;
#     this is its sibling for gitignored DOCS. A file that is gitignored is not a file
#     that is safe. ---
gate_ran "G-W"
bold "=== G-W · untracked-keeper sweep (a keeper doc that git ignores is NOT backed) ==="
KEEPER_MISS=0
for repo in "${REPOS[@]}"; do
  [ -d "$repo/.git" ] || continue
  cd "$repo" 2>/dev/null || continue
  while IFS= read -r f; do
    [ -e "$f" ] || continue
    git ls-files --error-unmatch "$f" >/dev/null 2>&1 && continue     # tracked -> fine
    git check-ignore -q "$f" || continue                              # untracked+unignored -> the dirty sweep owns it
    # Deliberately ignored keepers are legal, but they must SAY SO: an allowlist-style
    # .gitignore should carry a comment naming the exclusion (e.g. a superseded chain).
    base="$(basename "$f")"
    if grep -qiE "superseded|deliberately|not vaulted|noise in a vault" .gitignore 2>/dev/null \
       && git check-ignore -v "$f" 2>/dev/null | grep -q '\*'; then
      [ "$QUIET" -eq 1 ] || printf '  ok     %-52s%s\n' "$base" "ignored by an explained glob"
      continue
    fi
    printf '  MISS   %-52s%s\n' "$base" "keeper doc is GITIGNORED -> never reaches the vault"
    FAILS+=("${repo/#$HOME/~}/$base: keeper doc is gitignored and unbacked -> allowlist it, then VERIFY with 'git ls-files --error-unmatch'")
    KEEPER_MISS=$((KEEPER_MISS+1))
  done < <(ls -1 HANDOFF-*.md SESSION-*.md BUGREPORT-*.md EVIDENCE-*.md 2>/dev/null)
done
[ "$KEEPER_MISS" -eq 0 ] && { [ "$QUIET" -eq 1 ] || echo "  (no unbacked keeper docs — every handoff/session note is in the vault)"; }
echo

# --- G-Z · TODO-rider sweep (born 2026-08-03, backstop ADR-004, RATIFIED by Jason: the
#     darlish deployment-shape item rode THREE handoffs; TODO-drift-check.md rode two.
#     Every ride re-derives context and defers again — pure carrying cost. THE RULE:
#     a TODO may ride at most ONE handoff.
#
#     THE COMPUTATION: this gate runs at wrap time, i.e. just before handoff N. The most
#     recent commit touching a HANDOFF* doc in the repo IS handoff N-1. A tracked
#     TODO-*.md whose last commit predates that has already ridden once and is about to
#     ride AGAIN -> BLOCKER. Untracked TODOs are the dirty sweep's problem; repos with no
#     handoff tradition are out of scope.
#
#     THE ESCAPE HATCH is mechanical and self-documenting: to legitimately ride again,
#     write WHY into the TODO file and commit it — the touch resets its ride clock, and
#     the justification lives in the file where the next session reads it. (Ratified as
#     "G-W" in ADR-004; ships as G-Z because G-W already names FOUR other things — see
#     the G-W#2 rename scar above. Fifth collision declined.) ---
gate_ran "G-Z"
bold "=== G-Z · TODO-rider sweep (a TODO may ride at most ONE handoff — ADR-004) ==="
RIDERS=0
for repo in "${REPOS[@]}"; do
  cd "$repo" 2>/dev/null || continue
  HOFF_TS="$(git log -1 --format=%ct -- 'HANDOFF*.md' '*/HANDOFF*.md' 2>/dev/null)"
  [ -n "$HOFF_TS" ] || continue
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    TODO_TS="$(git log -1 --format=%ct -- "$f" 2>/dev/null)"
    [ -n "$TODO_TS" ] || continue                                   # tracked-but-never-committed: dirty sweep owns it
    if [ "$TODO_TS" -lt "$HOFF_TS" ]; then
      printf '  RIDER  %-52s%s\n' "${repo/#$HOME/~}/$f" "untouched since before the last handoff"
      FAILS+=("G-Z: ${repo/#$HOME/~}/$f is RIDING — resolve as (a) DONE (delete it), (b) scheduled work (n8n / Batter's Box card, then delete it), or (c) a RULING that kills it; to ride ONE more time, write WHY into the file and commit (the touch resets its clock)")
      RIDERS=$((RIDERS+1))
    fi
  done < <(git ls-files 'TODO-*.md' '*/TODO-*.md' 2>/dev/null)
done
[ "$RIDERS" -eq 0 ] && { [ "$QUIET" -eq 1 ] || echo "  (no riding TODOs — every TODO-*.md is younger than its repo's last handoff)"; }
echo

# --- G-I optional dead-value sweep (report-only; human judges intent) ---
gate_ran "G-I"
if [ "${#DEAD_VALUES[@]}" -gt 0 ]; then
  echo
  bold "=== G-I · dead-value sweep (report-only — confirm survivors are intentional) ==="
  for val in "${DEAD_VALUES[@]}"; do
    echo "  hunting: $val"
    hits=0
    for repo in "${REPOS[@]}"; do
      cd "$repo" || continue
      while IFS= read -r line; do
        [ -z "$line" ] && continue
        printf '    %s: %s\n' "${repo/#$HOME/~}" "$line"; hits=$((hits+1))
      done < <(git grep -n -F -- "$val" 2>/dev/null)
    done
    [ "$hits" -eq 0 ] && echo "    none found (fully eradicated)" || echo "    -> $hits hit(s) — verify each is a changelog/backup/intentional ref, not a live use"
  done
fi

# --- G-E mechanical secret sweep (born 2026-06-17: a worker committed a live Shopify token) ---
# Tight patterns (require the real high-entropy tail) so doc mentions of "shpat_"/regex literals don't trip it.
# Loud WARN (not FAIL) to keep momentum; if a hit is a REAL secret, treat it as a blocker + rotate.
# NOTE: only sweeps maxdepth-2 repos (same as the hygiene sweep); deeply-nested vendored clones are not covered.
# The needle itself now lives in ONE place, shared with the pre-commit hook that
# REFUSES these strings at commit time (S45 2026-08-08). Before the split, G-E was
# the estate's only secret control and it ran at WRAP -- by which point the object
# is already in the repo, and in every clone of it. Two readers, one regex, so
# detect-at-wrap and refuse-at-commit can never disagree about what a secret is.
gate_ran "G-E"
SECRET_LIB="${ESTATE_SECRET_LIB:-$HOME/code/darwin-mac-ops/hooks/secret-re.sh}"
if [ ! -f "$SECRET_LIB" ]; then
  echo "gate-selfcheck: FATAL — secret regex SSOT missing: $SECRET_LIB" >&2
  echo "  Failing CLOSED: a gate that cannot load its own needle must not report PASS." >&2
  echo "  Fix: git -C ~/code/darwin-mac-ops checkout -- hooks/secret-re.sh" >&2
  exit 2
fi
. "$SECRET_LIB"          # -> SECRET_RE, GE_ALLOW, ge_load_allow, ge_allowed, ge_mask
ge_load_allow
SECCOUNT=0
i=0
while [ "$i" -lt "$GE_NOREASON" ]; do
  WARNS+=("G-E: ALLOW-NOREASON '${GE_NOREASON_PATS[$i]}' in $GE_ALLOW — an exemption nobody justified is indistinguishable from an oversight; add '# why' or delete the line")
  i=$((i+1))
done
for repo in "${REPOS[@]}"; do
  cd "$repo" || continue
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    if ge_allowed "$(basename "$repo")/$(printf '%s' "$line" | cut -d: -f1)"; then
      GE_SUPPRESSED=$((GE_SUPPRESSED+1)); continue
    fi
    [ "$SECCOUNT" -eq 0 ] && bold "=== G-E · secret sweep (tracked files) ==="
    # Show file:line + the ACTUAL matched token (prefix kept, high-entropy tail MASKED) — NOT
    # cut -c1-90 of the raw line: that truncation can DISPLAY a leading jsCode // comment while
    # HIDING the real secret deeper on the same line. On 2026-07-07 it disguised real hardcoded
    # shpat_ tokens in COGS jsCode as benign "// 7:30" comments, and a teed-up "just skip jsCode
    # comment lines" would have MASKED live secrets. Masking the tail keeps the sweep from leaking
    # the credential into logs while still proving it IS a token, not a comment.
    floc=$(printf '%s' "$line" | cut -d: -f1-2)
    tok="$(ge_mask "$line")"
    printf '    %s: %s  [match: %s]\n' "${repo/#$HOME/~}" "$floc" "$tok"; SECCOUNT=$((SECCOUNT+1))
  done < <(git grep -nIE "$SECRET_RE" 2>/dev/null)
done
[ "$SECCOUNT" -gt 0 ] && WARNS+=("G-E: $SECCOUNT possible SECRET(s) in tracked files (see list above) — if real, scrub from HEAD, ROTATE the credential, and never commit it")
# Suppression is never silent — a reader has to be able to see what the allowlist ate.
[ "$GE_SUPPRESSED" -gt 0 ] && printf '    G-E: %s hit(s) suppressed by %s allowlist rule(s) in %s (review it when a repo changes hands)\n' "$GE_SUPPRESSED" "${#GE_PATS[@]}" "${GE_ALLOW/#$HOME/~}"
# G-E argv canary (SM 1219118945226177): a secret in LIVE PROCESS ARGV is readable by every local
# user via ps -- the Twilio MCP launch carried its key secret there on curie until mcp-key-sanitizer
# 52c1f0d. Tracked files are not the only place a credential leaks. Same needle family (SSOT
# ARGV_SECRET_RE), tail masked, WARN like the rest of G-E: the fix is the launch config + a ROTATE,
# not a blocked wrap. GE_PS_CMD is overridable so the canary is drillable without a real leak.
GE_ARGV=0
while IFS= read -r line; do
  [ -z "$line" ] && continue
  [ "$GE_ARGV" -eq 0 ] && bold "=== G-E · secret in live process argv (ps -eo args) ==="
  # print the process with EVERY 20+ alnum run masked, plus the matched token's first 10 chars
  printf '    %s  [match: %s]\n' "$(printf '%s' "$line" | sed -E 's/[A-Za-z0-9]{20,}/…MASKED/g' | cut -c1-110)" \
    "$(printf '%s' "$line" | grep -oE "${ARGV_SECRET_RE:-$SECRET_RE}" | head -1 | sed -E 's/(.{10}).*/\1…MASKED/')"
  GE_ARGV=$((GE_ARGV+1))
done < <(${GE_PS_CMD:-ps -eo args} 2>/dev/null | grep -E "${ARGV_SECRET_RE:-$SECRET_RE}" | grep -v -e 'grep -E')
[ "$GE_ARGV" -gt 0 ] && WARNS+=("G-E: $GE_ARGV process(es) carry a SECRET in argv (ps -eo args, world-readable) -- move it to env / a 0600 file (mcp-key-sanitizer/twilio-env-launcher.js is the worked example), restart the process, then ROTATE the key: it has been visible")

# --- _probe_field · TRI-STATE parsing of a remote ssh probe's answer (State Machine 1217341652482828) ---
#     THE DEFECT THIS CLOSES. Every G-T#4x probe below is ONE ssh round-trip under `timeout 14`
#     whose multi-line answer is parsed positionally with `sed -n 'Np'`. The code recognised TWO
#     states — "unreachable" (nothing came back) and "answered" — and a timeout that cuts the
#     stream MID-ANSWER is neither: bytes arrive, a line is short or truncated or carries an ssh
#     stderr fragment, and the shell's default substitutions then collapse that third state into
#     whichever of the first two is silently WRONG:
#       * an empty BOX_SCHED_N became `${BOX_SCHED_N:-0}` = 0 = "SCHEDULER MISSING" — a finding
#         conjured out of a network hiccup, which is the PASS/FAIL/PASS flap the card was filed on;
#       * an empty PROV_DIRTY became `${PROV_DIRTY:-0}` = 0 = "clean" — the same bug pointing the
#         other way, and the more dangerous one: a probe that could not be read reported all-clear.
#     A truncated 40-char sha is the same shape a third time: 20 hex chars compare unequal to gh's
#     HEAD and produce a parity WARN naming a commit that never existed.
#     So: parse to THREE states and say which one out loud.
#       rc 0 -> ANSWERED and well-formed; the value is on stdout (the sentinel MISSING passes as-is)
#       rc 1 -> ABSENT; the line is not there at all (unreachable box / short answer)
#       rc 2 -> ANSWERED BUT UNPARSEABLE; bytes that do not fit the shape, RAW value on stdout
#     Per the card: an unparseable probe WARNs with the raw value echoed. It never FAILs (a network
#     hiccup is not a finding about Jason's repos) and it is never SILENT (a probe nobody could read
#     has not cleared anything). Drilled hermetically by gate-probe-tristate-drill.sh, which
#     EXTRACTS this function at run time rather than copying it.
_probe_field() {   # _probe_field <probe-text> <line-no> <sha|num>  -> value on stdout, rc 0|1|2
  local _raw="" _shape=""
  _raw="$(printf '%s\n' "$1" | sed -n "$2p" | tr -d '\r\n ')"
  _shape="$3"
  if [ -z "$_raw" ]; then return 1; fi
  if [ "$_raw" = "MISSING" ]; then printf '%s' "$_raw"; return 0; fi
  if [ "$_shape" = "sha" ]; then
    # 40 hex, anchored. A TRUNCATED sha is hex too — the length is the load-bearing half.
    if printf '%s' "$_raw" | grep -Eq '^[0-9a-f]{40}$'; then printf '%s' "$_raw"; return 0; fi
    printf '%s' "$_raw"; return 2
  fi
  if [ "$_shape" = "num" ]; then
    if printf '%s' "$_raw" | grep -Eq '^[0-9]+$'; then printf '%s' "$_raw"; return 0; fi
    printf '%s' "$_raw"; return 2
  fi
  printf '%s' "$_raw"; return 2
}

# --- G-T#43 remote-runtime parity + scheduler presence (parity v2.13; scheduler-presence v2.16 2026-06-23) ---
# The box self-reconciles via a read-only gh deploy key AND a */15 cron (sz-box-pull.sh). We check BOTH: that
# the box IS current (HEAD==gh), AND that the MECHANISM keeping it current is still installed. A reflatten that
# restored the checkout but dropped the cron would leave HEAD momentarily == gh yet silently stop all future
# deploys — parity alone can't catch that; the scheduler-presence probe does. WARN-level + graceful skip so an
# offline box or a phone/web session (no ssh) NEVER blocks a wrap. Override host/paths via env if topology moves.
gate_ran "G-T#43"
SZ_BOX_HOST="${SZ_BOX_HOST:-n8n}"
SZ_BOX_REPO="${SZ_BOX_REPO:-~/virtual-darwin/spine/repos/strike-zone}"
SZ_GH_LOCAL="${SZ_GH_LOCAL:-$HOME/repos/strike-zone}"
# v2.26 (G-T#43c): sz-box-pull v2 made the box a TWO-repo runtime (strike-zone + the
# sz-exhaust-ledger sibling) — parity must name them both or a wedged ledger checkout
# passes the gate silently while box jobs consume stale calibration/craft data.
SZ_BOX_LEDGER_REPO="${SZ_BOX_LEDGER_REPO:-~/virtual-darwin/spine/repos/sz-exhaust-ledger}"
SZ_GH_LEDGER_LOCAL="${SZ_GH_LEDGER_LOCAL:-$HOME/repos/sz-exhaust-ledger}"
SZ_BOX_SCHED="${SZ_BOX_SCHED:-sz-box-pull.sh}"   # the cron line that keeps the box converged to gh
if [ -d "$SZ_GH_LOCAL/.git" ] && command -v ssh >/dev/null 2>&1; then
  GH_HEAD="$(git -C "$SZ_GH_LOCAL" rev-parse HEAD 2>/dev/null)"
  GH_LEDGER_HEAD="$(git -C "$SZ_GH_LEDGER_LOCAL" rev-parse HEAD 2>/dev/null)"
  # ONE round-trip: line1 = box strike-zone HEAD, line2 = box ledger HEAD, line3 = scheduler count.
  # `|| echo MISSING` keeps line positions DETERMINISTIC (a failed rev-parse used to shift the
  # scheduler count up a line and silently mis-parse).
  BOX_PROBE="$(timeout 14 ssh -o BatchMode=yes -o ConnectTimeout=8 "$SZ_BOX_HOST" "git -C $SZ_BOX_REPO rev-parse HEAD 2>/dev/null || echo MISSING; git -C $SZ_BOX_LEDGER_REPO rev-parse HEAD 2>/dev/null || echo MISSING; crontab -l 2>/dev/null | grep -cF -- $SZ_BOX_SCHED" 2>/dev/null)"
  # TRI-STATE parse (card 1217341652482828). Each field carries its own rc so a truncated
  # line degrades ONLY the check that reads it, instead of the whole probe guessing.
  BOX_HEAD="$(_probe_field "$BOX_PROBE" 1 sha)"; BOX_HEAD_RC=$?
  BOX_LEDGER_HEAD="$(_probe_field "$BOX_PROBE" 2 sha)"; BOX_LEDGER_RC=$?
  BOX_SCHED_N="$(_probe_field "$BOX_PROBE" 3 num)"; BOX_SCHED_RC=$?
  if [ "$BOX_HEAD_RC" -eq 1 ] && [ "$BOX_LEDGER_RC" -eq 1 ] && [ "$BOX_SCHED_RC" -eq 1 ]; then
    : # box unreachable (offline / no-ssh session) — NOTHING arrived on any line — skip silently, never a wrap blocker
  else
    if [ "$BOX_HEAD_RC" -eq 2 ]; then
      WARNS+=("G-T#43u: sz-tick runtime box ($SZ_BOX_HOST) ANSWERED BUT UNPARSEABLE — the HEAD line read [$BOX_HEAD], which is not a 40-char sha (probe cut off mid-answer by the 14s timeout, or the box printed something new). Parity was NOT checked this run — that is not the same as parity being fine. Read it raw: ssh $SZ_BOX_HOST 'git -C $SZ_BOX_REPO rev-parse HEAD'")
    elif [ "$BOX_HEAD_RC" -eq 0 ] && [ "$BOX_HEAD" = "MISSING" ]; then
      WARNS+=("G-T#43m: sz-tick runtime box ($SZ_BOX_HOST) has NO checkout at $SZ_BOX_REPO (rev-parse answered MISSING) — an ABSENT deploy, not a parity drift, so 'pull --ff-only' is the wrong remedy: ssh $SZ_BOX_HOST 'git clone <gh> $SZ_BOX_REPO'")
    elif [ "$BOX_HEAD_RC" -eq 0 ] && [ -n "$GH_HEAD" ] && [ "$BOX_HEAD" != "$GH_HEAD" ]; then
      WARNS+=("G-T#43: sz-tick runtime box ($SZ_BOX_HOST) HEAD ${BOX_HEAD:0:7} != gh ${GH_HEAD:0:7} — deploy: ssh $SZ_BOX_HOST 'git -C $SZ_BOX_REPO pull --ff-only'")
    fi
    if [ "$BOX_LEDGER_RC" -eq 2 ]; then
      WARNS+=("G-T#43cu: ledger runtime box ($SZ_BOX_HOST) ANSWERED BUT UNPARSEABLE — the ledger HEAD line read [$BOX_LEDGER_HEAD], which is not a 40-char sha. Ledger divergence/wedge was NOT checked this run. Read it raw: ssh $SZ_BOX_HOST 'git -C $SZ_BOX_LEDGER_REPO rev-parse HEAD'")
    elif [ "$BOX_LEDGER_RC" -eq 0 ] && [ -n "$GH_LEDGER_HEAD" ] && [ -n "$BOX_LEDGER_HEAD" ] && [ "$BOX_LEDGER_HEAD" != "$GH_LEDGER_HEAD" ] && [ "$BOX_LEDGER_HEAD" != "MISSING" ]; then
      # v2.27 lag-aware (2026-07-24 root-cause of card 1216752373472909): the box ledger mirror is
      # an eventually-consistent CONSUMER — darwin pushes the vault hourly (:0x), the box pulls
      # */15 — so bare inequality has an inherent <=15-min false-positive window every single hour
      # ("reconverged by timing" IS the mechanism working). Only two failure modes are real:
      #   (a) DIVERGENCE — box HEAD is not an ancestor of gh HEAD (someone committed on the mirror);
      #   (b) WEDGED PULL — box is >2 vault commits (~>2h) behind (pull cron dead or ff-only stuck).
      if ! git -C "$SZ_GH_LEDGER_LOCAL" merge-base --is-ancestor "$BOX_LEDGER_HEAD" "$GH_LEDGER_HEAD" 2>/dev/null; then
        WARNS+=("G-T#43c: ledger runtime box ($SZ_BOX_HOST) HEAD ${BOX_LEDGER_HEAD:0:7} DIVERGED from gh ${GH_LEDGER_HEAD:0:7} (not an ancestor — a commit landed on the read-only mirror) — inspect: ssh $SZ_BOX_HOST 'git -C $SZ_BOX_LEDGER_REPO log --oneline -3; git -C $SZ_BOX_LEDGER_REPO status' then converge via sz-box-pull.sh (exit 8 = drift-orphan; see the DAY-1H leaf)")
      else
        LEDGER_BEHIND_N="$(git -C "$SZ_GH_LEDGER_LOCAL" rev-list --count "$BOX_LEDGER_HEAD".."$GH_LEDGER_HEAD" 2>/dev/null | tr -d '[:space:]')"
        if [ "${LEDGER_BEHIND_N:-999}" -gt 2 ] 2>/dev/null; then
          WARNS+=("G-T#43c: ledger runtime box ($SZ_BOX_HOST) WEDGED ${LEDGER_BEHIND_N} vault commits behind gh (>2 = pull not landing) — converge: ssh $SZ_BOX_HOST '$SZ_BOX_REPO/scripts/sz-box-pull.sh --quiet' (exit 8 = drift-orphan; see the DAY-1H leaf) and check the */15 cron log")
        fi
      fi
    fi
    if [ "$BOX_SCHED_RC" -eq 2 ] || [ "$BOX_SCHED_RC" -eq 1 ]; then
      WARNS+=("G-T#43bu: box auto-pull scheduler probe ANSWERED BUT UNPARSEABLE — the crontab count line read [$BOX_SCHED_N], which is not a number. Scheduler presence was NOT checked this run: an UNREADABLE count is not a count of ZERO, and conflating the two is exactly what made this check fire spuriously (card 1217341652482828). Read it raw: ssh $SZ_BOX_HOST 'crontab -l | grep -cF -- $SZ_BOX_SCHED'")
    elif [ "$BOX_SCHED_RC" -eq 0 ] && [ "$BOX_SCHED_N" = "0" ]; then
      WARNS+=("G-T#43b: box auto-pull SCHEDULER MISSING ($SZ_BOX_SCHED not in $SZ_BOX_HOST crontab) — box will NOT self-converge to gh; restore the */15 line from $SZ_BOX_REPO/provision/n8n/spine-crontab.txt")
    fi
  fi
fi

# --- G-T#44 · crontab-vault drift (born 2026-06-26: the n8n-spine crontab is box-LOCAL state a
#     rebuild loses; provision/n8n/spine-crontab.txt is the gh ark, but it drifted 3x when refreshed
#     by hand. sz-crontab-snapshot.sh --check is a READ-ONLY probe (exit 2 = drift, 0 = in sync, and
#     it NEVER writes — so the gate can't dirty the vault) wired here so a wrap notices divergence
#     automatically. WARN-level + graceful skip so an offline box or a phone/web session (no ssh)
#     NEVER blocks a wrap. Closes the loop the vault opened (drift caught by tool, not by memory).) ---
gate_ran "G-T#44"
SZ_CRON_SNAP="${SZ_CRON_SNAP:-$SZ_GH_LOCAL/scripts/sz-crontab-snapshot.sh}"
if [ -x "$SZ_CRON_SNAP" ] && command -v ssh >/dev/null 2>&1; then
  if SZ_BOX_SSH="$SZ_BOX_HOST" timeout 20 bash "$SZ_CRON_SNAP" --check >/dev/null 2>&1; then
    : # exit 0 = vault in sync — silent
  else
    rc=$?
    if [ "$rc" -eq 2 ]; then
      WARNS+=("G-T#44: n8n-spine crontab DRIFT — live box crontab != vaulted provision/n8n/spine-crontab.txt; refresh: (cd $SZ_GH_LOCAL && SZ_BOX_SSH=$SZ_BOX_HOST scripts/sz-crontab-snapshot.sh --commit)")
    fi
    # rc 3 (empty crontab) / 124 (timeout) / ssh-unreachable / any other -> skip silently (phone-safe, never a wrap blocker)
  fi
fi

# --- G-T#45 · n8n-provision box-repo parity (born 2026-07-04: /opt/n8n became a gh-backed repo
#     (jasoncbraatz/n8n-provision) that the BOX authors + pushes via a deploy key. It lives on the
#     n8n box, OUTSIDE darwin's ROOTS, so the G-H sweep can't see it — a live compose/Caddyfile edit
#     left uncommitted/unpushed would drift invisibly (the exact "prod config on one uninsured SSD"
#     risk this repo was created to kill). READ-ONLY probe: working tree clean AND HEAD pushed to
#     origin. sudo because /opt/n8n is root-owned (claudeApp has NOPASSWD). WARN-level + graceful skip
#     so an offline box / phone-web session never blocks a wrap. Override host/path via env.) ---
gate_ran "G-T#45"
N8N_PROV_HOST="${N8N_PROV_HOST:-n8n}"
N8N_PROV_REPO="${N8N_PROV_REPO:-/opt/n8n}"
if command -v ssh >/dev/null 2>&1; then
  PROV_PROBE="$(timeout 14 ssh -o BatchMode=yes -o ConnectTimeout=8 "$N8N_PROV_HOST" "sudo git -C $N8N_PROV_REPO status --porcelain 2>/dev/null | wc -l | tr -d ' '; sudo git -C $N8N_PROV_REPO rev-list --count @{u}..HEAD 2>/dev/null || echo MISSING" 2>/dev/null)"
  # TRI-STATE parse (card 1217341652482828) — an unreadable count is NOT a count of zero.
  # `${PROV_DIRTY:-0}` used to turn a truncated first line into "clean", i.e. a silent PASS.
  PROV_DIRTY="$(_probe_field "$PROV_PROBE" 1 num)"; PROV_DIRTY_RC=$?
  PROV_AHEAD="$(_probe_field "$PROV_PROBE" 2 num)"; PROV_AHEAD_RC=$?
  if [ -z "$PROV_PROBE" ] || { [ "$PROV_AHEAD_RC" -eq 0 ] && [ "$PROV_AHEAD" = "MISSING" ]; }; then
    : # box unreachable OR no upstream set — skip silently (phone-safe, never a wrap blocker)
  else
    if [ "$PROV_DIRTY_RC" -ne 0 ]; then
      WARNS+=("G-T#45u: n8n-provision box repo ($N8N_PROV_HOST:$N8N_PROV_REPO) ANSWERED BUT UNPARSEABLE — the dirty-count line read [$PROV_DIRTY], which is not a number (probe cut off by the 14s timeout, or sudo/ssh wrote to the same stream). Worktree cleanliness was NOT checked this run — and it used to default to CLEAN, which is the silent pass card 1217341652482828 is about. Read it raw: ssh $N8N_PROV_HOST 'sudo git -C $N8N_PROV_REPO status --porcelain'")
    elif [ "$PROV_DIRTY" != "0" ]; then
      WARNS+=("G-T#45: n8n-provision box repo ($N8N_PROV_HOST:$N8N_PROV_REPO) has UNCOMMITTED change(s) [$PROV_DIRTY] — commit+push on the box (sudo git add -A && sudo git commit && sudo git push)")
    fi
    if [ "$PROV_AHEAD_RC" -eq 2 ]; then
      WARNS+=("G-T#45bu: n8n-provision box repo ($N8N_PROV_HOST:$N8N_PROV_REPO) ANSWERED BUT UNPARSEABLE — the unpushed-count line read [$PROV_AHEAD], which is neither a number nor MISSING. Push state was NOT checked this run. Read it raw: ssh $N8N_PROV_HOST 'sudo git -C $N8N_PROV_REPO rev-list --count @{u}..HEAD'")
    elif [ "$PROV_AHEAD_RC" -eq 0 ] && [ -n "$PROV_AHEAD" ] && [ "$PROV_AHEAD" != "0" ]; then
      WARNS+=("G-T#45b: n8n-provision box repo ($N8N_PROV_HOST:$N8N_PROV_REPO) has $PROV_AHEAD UNPUSHED commit(s) — ssh $N8N_PROV_HOST 'sudo git -C $N8N_PROV_REPO push'")
    fi
  fi
fi

# --- G-T#46 · flowers box-repo parity (born 2026-07-14, order-flow sentinel session: /var/www/flowers
#     is a gh-backed repo (jasoncbraatz/flowers) that the BOX authors + pushes (root-owned; sudo git).
#     It lives on the flowers Linode, OUTSIDE darwin's ROOTS, so the G-H sweep can't see it — live
#     server.ts / health-module / OPUS-README edits left uncommitted or unpushed would drift invisibly
#     (this exact repo silently drifted for weeks once, pre-gate). Same recipe as G-T#45: READ-ONLY
#     probe, worktree clean AND HEAD pushed; WARN-level + graceful skip (offline box / phone-web never
#     blocks a wrap). darwin's ~/.ssh/config has a direct `flowers` alias (public IP, key auth,
#     claudeApp NOPASSWD sudo). Override host/path via env. ---
gate_ran "G-T#46"
FLOWERS_BOX_HOST="${FLOWERS_BOX_HOST:-flowers}"
FLOWERS_BOX_REPO="${FLOWERS_BOX_REPO:-/var/www/flowers}"
if command -v ssh >/dev/null 2>&1; then
  FLW_PROBE="$(timeout 14 ssh -o BatchMode=yes -o ConnectTimeout=8 "$FLOWERS_BOX_HOST" "sudo git -C $FLOWERS_BOX_REPO status --porcelain 2>/dev/null | wc -l | tr -d ' '; sudo git -C $FLOWERS_BOX_REPO rev-list --count @{u}..HEAD 2>/dev/null || echo MISSING" 2>/dev/null)"
  # TRI-STATE parse (card 1217341652482828) — an unreadable count is NOT a count of zero.
  # `${FLW_DIRTY:-0}` used to turn a truncated first line into "clean", i.e. a silent PASS.
  FLW_DIRTY="$(_probe_field "$FLW_PROBE" 1 num)"; FLW_DIRTY_RC=$?
  FLW_AHEAD="$(_probe_field "$FLW_PROBE" 2 num)"; FLW_AHEAD_RC=$?
  if [ -z "$FLW_PROBE" ] || { [ "$FLW_AHEAD_RC" -eq 0 ] && [ "$FLW_AHEAD" = "MISSING" ]; }; then
    : # box unreachable OR no upstream set — skip silently (phone-safe, never a wrap blocker)
  else
    if [ "$FLW_DIRTY_RC" -ne 0 ]; then
      WARNS+=("G-T#46u: flowers box repo ($FLOWERS_BOX_HOST:$FLOWERS_BOX_REPO) ANSWERED BUT UNPARSEABLE — the dirty-count line read [$FLW_DIRTY], which is not a number (probe cut off by the 14s timeout, or sudo/ssh wrote to the same stream). Worktree cleanliness was NOT checked this run — and it used to default to CLEAN, which is the silent pass card 1217341652482828 is about. Read it raw: ssh $FLOWERS_BOX_HOST 'sudo git -C $FLOWERS_BOX_REPO status --porcelain'")
    elif [ "$FLW_DIRTY" != "0" ]; then
      WARNS+=("G-T#46: flowers box repo ($FLOWERS_BOX_HOST:$FLOWERS_BOX_REPO) has UNCOMMITTED change(s) [$FLW_DIRTY] — commit+push on the box (sudo git add -A && sudo git commit && sudo git push)")
    fi
    if [ "$FLW_AHEAD_RC" -eq 2 ]; then
      WARNS+=("G-T#46bu: flowers box repo ($FLOWERS_BOX_HOST:$FLOWERS_BOX_REPO) ANSWERED BUT UNPARSEABLE — the unpushed-count line read [$FLW_AHEAD], which is neither a number nor MISSING. Push state was NOT checked this run. Read it raw: ssh $FLOWERS_BOX_HOST 'sudo git -C $FLOWERS_BOX_REPO rev-list --count @{u}..HEAD'")
    elif [ "$FLW_AHEAD_RC" -eq 0 ] && [ -n "$FLW_AHEAD" ] && [ "$FLW_AHEAD" != "0" ]; then
      WARNS+=("G-T#46b: flowers box repo ($FLOWERS_BOX_HOST:$FLOWERS_BOX_REPO) has $FLW_AHEAD UNPUSHED commit(s) — ssh $FLOWERS_BOX_HOST 'sudo git -C $FLOWERS_BOX_REPO push'")
    fi
  fi
fi

# --- HANDOFF-GATE secondary-mirror freshness (G-L#35: one canonical home, synced not forked) ---
gate_ran "G-L"
CANON_GATE="$HOME/Desktop/downloads/HANDOFF-GATE.md"
# --- G-L#36 · the brief's boot doors hold the canon (briefPointer, 2026-11-06) ------------------
#     The settings box now holds a KERNEL that READS the canon brief at STEP 0 through a door
#     (~/Scripts/BRIEF.md on every box, /tmp/BRIEF.md, n8n BriefRead00001's hub copy). A door that
#     lags the canon teaches every new session yesterday's rules with today's confidence -- the
#     paste drift of 2026-07 (brief-check.sh's header) in a new costume. `brief-publish --check`
#     reads every door back: STALE (exit 1) is a BLOCKER, because the fix is one command and this
#     wrap is the cheapest holder; unreachable (exit 2) is a WARN, phone-safe like G-W's box checks.
if [ -x "$HOME/Scripts/brief-publish" ]; then
  _bp_out="$("$HOME/Scripts/brief-publish" --check 2>&1)"; _bp_rc=$?
  case "$_bp_rc" in
    0) : ;;
    1) FAILS+=("G-L#36: a brief door is STALE vs the canon -- $(printf '%s' "$_bp_out" | grep -m1 STALE | sed 's/^ *//') ; fix: ~/Scripts/brief-publish") ;;
    *) WARNS+=("G-L#36 CANNOT VERIFY every brief door: $(printf '%s' "$_bp_out" | grep -m1 -E '\?\?|CANNOT|REFUSED' | sed 's/^ *//')") ;;
  esac
else
  WARNS+=("G-L#36 CANNOT VERIFY: ~/Scripts/brief-publish missing -- git -C ~/Scripts pull")
fi
MIRROR_GATE="$HOME/repos/claude-blackbook/HANDOFF-GATE.md"
if [ -f "$CANON_GATE" ]; then
  if [ ! -f "$MIRROR_GATE" ]; then
    WARNS+=("HANDOFF-GATE claude-blackbook mirror missing — clone it, then run ~/Scripts/mirror-handoff-gate.sh")
  elif ! cmp -s "$CANON_GATE" "$MIRROR_GATE"; then
    WARNS+=("HANDOFF-GATE claude-blackbook mirror is STALE — run ~/Scripts/mirror-handoff-gate.sh")
  fi
  # --- G-L#35d · handoff_gate.py copies are byte-identical to the canonical kit (luxuryDesk-01,
  #     2026-09-01; card 1217526083727093). Same family as the mirror check above: one canonical
  #     home, synced not forked. Found: the canonical BEHIND its pitching-machine copy by three
  #     fixes, four repos on a fossil. WARN, not FAIL — the drift is rarely this session's doing —
  #     but the remedy is one command and it is named.
  #     UPDATE (smDrainRail3, 2026-09-05; card 1218186197465198): pitching-machine's copy is no
  #     longer a real file — it is now a SYMLINK straight to $HOME/Scripts/handoff-kit/handoff_gate.py
  #     and is excluded from propagate-gate.sh's TARGETS for exactly that reason (cp onto a symlink
  #     pointing at its own source errors as "same file"). It can no longer drift and no longer
  #     needs this check, by construction rather than by discipline. Do not re-add it to TARGETS.
  if [ -x "$HOME/Scripts/handoff-kit/propagate-gate.sh" ]; then
    if ! bash "$HOME/Scripts/handoff-kit/propagate-gate.sh" --check >/dev/null 2>&1; then
      WARNS+=("G-L#35d: a scripts/handoff_gate.py copy DRIFTED from ~/Scripts/handoff-kit/handoff_gate.py — see: bash ~/Scripts/handoff-kit/propagate-gate.sh --check ; fix: propagate-gate.sh (no flag) then commit the copies. If a copy is AHEAD, port its fix into the canonical FIRST.")
    fi
  else
    printf '  WARN   CANNOT VERIFY: ~/Scripts/handoff-kit/propagate-gate.sh is missing -- no handoff_gate.py copy-drift check ran (G-L#35d)\n'
    WARNS+=("G-L#35d CANNOT VERIFY: propagate-gate.sh missing — restore: git -C ~/Scripts checkout -- handoff-kit/propagate-gate.sh")
  fi
  # --- G-L#35c · the header version must have a changelog entry (born 2026-08-15,
  #     stateMachineRename-1). The gate's own standing rule is "header version and this entry
  #     bumped in the SAME edit", and the file that states it keeps breaking it: v2.29's entry
  #     fixed it once, v2.31 backfilled two more, v2.34 counted FOUR, v2.43 was backfilled by
  #     S39 (found only while writing v2.44), and v2.55 shipped 06ba490 with a header bump and
  #     a whole new G-AI.2 section and no entry at all (backfilled today). That is six.
  #
  #     The part that matters more than the count: v2.34's own changelog entry, on 2026-07-30,
  #     diagnosed this exactly right -- "by the estate's own N>2 rule the instrument is wrong;
  #     it already derives the max G-step letter for G-L#35b, so it is ONE GREP AWAY from also
  #     asserting the header version has a changelog line" -- and then EJECTED IT AS A CARD.
  #     The card sat for sixteen days and the sixth instance happened anyway. When the fix is
  #     smaller than the card that describes it, carding it is the slower path. This is that
  #     one grep, finally written, and it is DERIVED from the file so it cannot itself rot.
  #     Deliberately only the CURRENT version: checking every historical version would need
  #     the header's git history and would fire on pre-rule entries, which is how a check
  #     earns itself a mute.
  _hv="$(grep -m1 -oE 'Version [0-9]+\.[0-9]+' "$CANON_GATE" 2>/dev/null | sed 's/Version //')"
  if [ -z "$_hv" ]; then
    FAILS+=("G-L#35c CANNOT VERIFY: could not read a 'Version X.YY' line from ${CANON_GATE/#$HOME/~} header, so the changelog-entry check ran against nothing.")
  elif ! grep -qE "^- v${_hv//./\\.} " "$CANON_GATE"; then
    FAILS+=("G-L#35c: HANDOFF-GATE header says v$_hv but the Changelog has no '- v$_hv' entry — the 'header version and this entry bumped in the SAME edit' rule slipped — it has slipped six times before (v2.29, v2.31 x2, v2.43, v2.55), which is why this check exists. Write the entry NOW, while you still remember what changed; a backfilled entry is always thinner than the one you'd have written today.")
  fi

  # --- G-L#35e · the header must not LAG a version this document already claims -------
  #     (born 2026-09-08, feynmanSync-11, from the seventh instance and the first one #35c
  #     was structurally blind to.)
  #
  #     #35c reads the version OUT OF THE HEADER and asserts a changelog line for it. So when
  #     the header is the thing that failed to move, #35c compares the stale version against
  #     its own already-present entry and passes. Silent, in the one direction where the rule
  #     was actually broken.
  #
  #     MEASURED: §G-AT shipped 2026-09-06 with "(v2.71, 2026-09-06)" in its own heading. The
  #     header sat at 2.70 and no v2.71 entry was ever written. #35c ran clean for two days
  #     over a section this file claimed and never recorded. Same shape as brief-check.sh
  #     comparing 2026-09-07d against 2026-09-07e and returning rc=0 -- a nag structurally
  #     unable to fire on the one case it exists for.
  #
  #     The fix is the OTHER grep, and it is the move v2.34's changelog entry recommended for
  #     #35c ("it is ONE GREP AWAY") before ejecting it as a card that sat sixteen days: read
  #     the MAXIMUM vX.YY this document mentions ANYWHERE and compare it to the header.
  #     Derived from the file, so it cannot rot the way a hardcoded version would.
  #
  #     Sorted by version NUMBER, not lexically: `sort -r` puts v2.9 above v2.70 and would
  #     announce a phantom lag forever, which is how a check earns itself a mute.
  _hvmax="$(LC_ALL=C grep -aoE 'v[0-9]+\.[0-9]+' "$CANON_GATE" 2>/dev/null | sed 's/^v//' \
             | sort -t. -k1,1n -k2,2n | tail -1)"
  if [ -n "$_hv" ] && [ -n "$_hvmax" ]; then
    if [ "$(printf '%s\n%s\n' "$_hv" "$_hvmax" | sort -t. -k1,1n -k2,2n | tail -1)" != "$_hv" ]; then
      FAILS+=("G-L#35e: HANDOFF-GATE's header says v$_hv but the document itself already claims v$_hvmax somewhere in its body (grep -n 'v$_hvmax' ${CANON_GATE/#$HOME/~}). A section shipped under a version the header never moved to, so G-L#35c compared the stale header against its own entry and passed. Bump the header to v$_hvmax, write the changelog entry for it, and run ~/Scripts/mirror-handoff-gate.sh -- all in the SAME edit.")
    fi
  fi

  # G-L#35c#drill · the control for the four lines above. Wired, not left to be remembered:
  # gate-roster-drill.sh had been failing since 2026-08-12 with nobody noticing precisely
  # because no gate ran it (v2.52). And this drill's FIRST cut stopped controlling ninety
  # seconds after it was written -- it hardcoded the version into its sed, the next bump made
  # the sed a no-op, and its "positive control" cheerfully passed an unmodified file. Every
  # control in it now DERIVES the version, and C5 asserts gate-selfcheck.sh still contains the
  # block the drill claims to be controlling.
  CL_DRILL="${CL_DRILL:-$HOME/code/darwin-mac-ops/gate-changelog-drill.sh}"
  if [ -x "$CL_DRILL" ]; then
    _cl_out="$(bash "$CL_DRILL" 2>&1)"; _cl_rc=$?
    case "$_cl_rc" in
      0) : ;;  # silent on success, house style -- G-L#35c itself speaks if the gate doc is wrong
      1) printf '%s\n' "$_cl_out" | sed 's/^/         /'
         FAILS+=("G-L#35c#drill: a control failed, so the header/changelog check cannot be trusted this run. Run: bash ~/code/darwin-mac-ops/gate-changelog-drill.sh") ;;
      2) printf '%s\n' "$_cl_out" | sed 's/^/         /'
         FAILS+=("G-L#35c#drill CANNOT VERIFY: the drill could not read the gate doc. Exit 2 is NOT a pass.") ;;
      *) FAILS+=("G-L#35c#drill: exited unexpectedly ($_cl_rc) -- treat as CANNOT VERIFY") ;;
    esac
  else
    bold "=== G-L#35c#drill · control for the header/changelog check ==="
    printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- the changelog check ran uncontrolled\n' "${CL_DRILL/#$HOME/~}"
    FAILS+=("G-L#35c#drill CANNOT VERIFY: $CL_DRILL is missing or not executable, so nothing proved the header/changelog check can still go red. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-changelog-drill.sh")
  fi
else
  # acmeLedger-24: this guard had no else, so a MISSING canonical gate doc — the strictly
  # worse state than a stale mirror — was the one condition this block stayed silent for.
  # It is also the input to MAXG, the version derivation and the range-drift detector
  # below, all of which then quietly degrade. Loud, once, here.
  bold "=== HANDOFF-GATE canonical doc ==="
  printf '  FAIL   CANNOT VERIFY: %s is missing -- no mirror-freshness, version or range check ran\n' "${CANON_GATE/#$HOME/~}"
  FAILS+=("HANDOFF-GATE CANNOT VERIFY: the canonical gate doc $CANON_GATE is missing, so the mirror-freshness check, the gate-version derivation and the G-L#35b range-drift detector all had nothing to read. Restore it: git -C ~/Desktop/downloads checkout -- HANDOFF-GATE.md")
fi

# --- G-L#35b · gate range-ref drift (born 2026-06-25 P0 audit: "G-A..R/P" range statements rot in
#     front doors after new steps (G-S/G-T) get added, because the range is COPIED not DERIVED.
#     Derive the live max G-step from the canonical gate, WARN any stale front-door range ref.
#     The gate's OWN changelog is excluded (it cites historical ranges by design). ---
# TWO-LETTER STEPS BROKE THIS BOTH WAYS (fixed 2026-08-05, S2 wealth-tensor). When G-AA and
# G-AB were added in v2.38/v2.40 the detector kept comparing SINGLE letters: `^## G-[A-Z]`
# matched "G-AB" as "G-A", so MAXG came out Z instead of AB and the gate's true ceiling was
# understated; and `endp` took the last uppercase letter of a range string, so a CORRECT
# reference to "G-A→G-AA" scored endp=A and fired a warning reading "cites 'G-A..A'". The
# check that exists to stop range statements rotting was itself rotting, and crying wolf while
# it did -- and a warning that cries wolf is a warning everyone learns to scroll past.
# Both ends now use gstep_rank(): letters -> a number, so AB(28) > Z(26) orders correctly.
gstep_rank() {  # G-step id (A..Z, AA..ZZ) -> ordinal. Empty input -> 0.
  local id="$1" n=0 i c
  [ -n "$id" ] || { echo 0; return; }
  for (( i=0; i<${#id}; i++ )); do
    c="${id:$i:1}"
    n=$(( n * 26 + $(LC_ALL=C printf '%d' "'$c") - 64 ))
  done
  echo "$n"
}
# VANISH-OK: the identical `-f $CANON_GATE` condition now FAILs loudly ~30 lines above, and
# a missing MAXG is reported again at the triad ("G-A->? (could not read ...)"). A second
# CANNOT VERIFY here would be the same news told three times.
if [ -f "$CANON_GATE" ]; then
  MAXG=""; MAXR=0
  while IFS= read -r g; do
    r=$(gstep_rank "$g"); [ "$r" -gt "$MAXR" ] && { MAXR=$r; MAXG=$g; }
  done < <(grep -oE '^## G-[A-Z]{1,2}\b' "$CANON_GATE" | sed 's/.*G-//')
  if [ -n "$MAXG" ]; then
    # Scope grew from four to SIX on 2026-08-15 (stateMachineRename-1). AGENTS.md -- the
    # Codex-facing twin of CLAUDE.md, same doctrine, different reader -- was never in the list
    # and had rotted to "G-A→G-U", TWENTY-FOUR letters stale, while its sibling one file over
    # was kept current by this very check. It was invisible to the drift detector for the same
    # reason it was invisible to git (no allowlist line, fixed in the same pass): nobody had
    # written its name down anywhere. STANDING-BRIEF-CURRENT.md joins for the same reason, and
    # it is the harder case to argue away -- it hedges with "the version moves; trust the file,
    # not this line", and it was still four letters stale. A hedge is not a detector.
    for RF in "$CANON_GATE" "$HOME/repos/claude-blackbook/lessons.py" "$HOME/Desktop/downloads/CLAUDE.md" "$HOME/Desktop/downloads/AGENTS.md" "$HOME/Desktop/downloads/STANDING-BRIEF-CURRENT.md" "$HOME/repos/strike-zone/docs/HANDOFF-PROMPT.md"; do
      # A named front door that is GONE used to `continue` in silence -- the vanishing-instrument
      # class (G-AI) applied to the subject rather than the tool. Say so instead.
      if [ ! -f "$RF" ]; then
        FAILS+=("gate range-ref drift CANNOT VERIFY: named front door ${RF/#$HOME/~} is missing, so its range statement was not checked. A door that is not there cannot be certified honest.")
        continue
      fi
      if [ "$RF" = "$CANON_GATE" ]; then CONTENT=$(awk '/^## Changelog/{exit} {print}' "$RF"); else CONTENT=$(cat "$RF"); fi
      # Collect every range endpoint in this door first, THEN judge -- because the canonical
      # gate and the other five doors need different verdicts from the same evidence.
      ENDPS=()
      while IFS= read -r m; do
        # The END of the range is whatever follows the SEPARATOR -- not the last letter (which
        # broke on two-letter steps) and not the last "G-xx" token either, because the common
        # written form "G-A..Z" leaves the endpoint unprefixed, so a G--anchored search finds
        # "G-A" and reports the START as the end. Strip through the separator instead.
        endp=$(printf '%s' "$m" | sed -E 's/.*(\.\.|->|→|through)+ *(G-)?//' | tr -d ' ')
        [ -n "$endp" ] && ENDPS+=("$endp")
      done < <(printf '%s\n' "$CONTENT" | grep -hoE 'G-A *(\.\.|->|→|through)+ *(G-)?[A-Z]{1,2}')

      # THE GATE'S OWN BODY NARRATES HISTORY (fixed 2026-09-04, darlishCaddyInode-1). Excluding
      # only "## Changelog" was too narrow: §G-AQ's backfill note quotes "v2.68 already carried
      # the refs to G-A→G-AR", and older sections cite the range current when they were written.
      # Those are correct AS HISTORY. Judging every occurrence made this BLOCKER unclearable by
      # any session without falsifying the record -- and a gate that can never pass is a gate
      # everyone learns to scroll past, which is precisely what the S42 note below argues
      # against. So for THIS file judge the HIGHEST range claim: the rot being hunted is a front
      # door that tells a zero-memory session to walk a gate ending SHORT, and a door whose top
      # claim reaches the live max is not doing that. The other five doors carry ONE live range
      # statement each, so they stay per-occurrence strict and lose no strength.
      if [ "$RF" = "$CANON_GATE" ] && [ "${#ENDPS[@]}" -gt 0 ]; then
        BESTE=""; BESTR=0
        for endp in "${ENDPS[@]}"; do
          r=$(gstep_rank "$endp"); [ "$r" -gt "$BESTR" ] && { BESTR=$r; BESTE="$endp"; }
        done
        ENDPS=("$BESTE")
      fi
      for endp in ${ENDPS[@]+"${ENDPS[@]}"}; do
        if [ -n "$endp" ] && [ "$(gstep_rank "$endp")" -lt "$MAXR" ]; then
          # BLOCKER, not a warning (S42, 2026-08-07). This check was born in v2.19 for exactly
          # this rot, it WARNed correctly when v2.41 added G-AC, and the session that added
          # G-AC shipped past it anyway — leaving five front doors telling the next session to
          # walk a gate that ends one letter short. That is this file's own N>2 rule turned on
          # its own instrument: a warning nobody is REQUIRED to clear is a warning that
          # accumulates, and this one had accumulated across a version bump whose whole point
          # was a new letter. The remedy is one perl -pi -e per front door, so blocking costs
          # minutes while not blocking costs a front door that lies to a zero-memory session.
          # Scope: the SIX named front doors (four until 2026-08-15 — see the comment above the
          # loop for why AGENTS.md and STANDING-BRIEF-CURRENT.md joined); gate changelog still
          # excluded by design, since it quotes historical ranges on purpose.
          FAILS+=("gate range-ref drift: ${RF/#$HOME/~} cites 'G-A..$endp' but the gate documents through G-$MAXG — update the live range statement (one perl -pi -e per front door; BLOCKER since S42)")
        fi
      done
    done
  fi
fi

echo
# --- G-U · learning-harvest challenge (born 2026-06-25, Jason ruling: across 500+ handoffs, ZERO
#     ever truly found "nothing to add" -> a session that banks 0 lessons is almost certainly
#     UN-harvested, not clean. The empirical prior FLIPS the POV: finding nothing is near-impossible
#     and must be justified in writing. Deterministic nudge so the harvest stops depending on Jason
#     remembering to ask -- failure-now is cheaper than failure in a real project; learnings compound.
#     WARN-level (never blocks a hygiene-clean wrap); phone/web-safe skip if no blackbook.) ---
gate_ran "G-U"
BB="$HOME/repos/claude-blackbook"
if [ -d "$BB/.git" ]; then
  # DJ-4.1 fix: the 6h window FALSE-0s a long (>6h) session whose lessons were committed early. Make
  # the window configurable (export SZ_GATE_HARVEST_WINDOW='12 hours ago' or your session-start) and add
  # a 24h secondary signal so a long, midnight-crossing session is not falsely told it harvested nothing.
  WINDOW="${SZ_GATE_HARVEST_WINDOW:-6 hours ago}"
  LCOUNT="$(git -C "$BB" log --since="$WINDOW" --oneline -- lessons/ 2>/dev/null | grep -c .)"
  LWIDE="$(git -C "$BB" log --since='24 hours ago' --oneline -- lessons/ 2>/dev/null | grep -c .)"
  bold "=== G-U · learning-harvest challenge (lessons banked: ${LCOUNT:-0} in [$WINDOW], ${LWIDE:-0} in 24h) ==="

  # --- G-U.2 · CONCURRENT-SESSION LEAF CHECK (born 2026-07-13, learned the hard way) ---
  # Jason runs PARALLEL cowork sessions and they all bank into the SAME tree. On 2026-07-13 a
  # session banked a leaf on "cheap models aren't worth it" while a CONCURRENT session had that
  # same day banked a far better one (5-day live A/B with hard data) — a FORKED TWIN, the exact
  # thing lessons.py warns against. Worse, the two DISAGREED on detail, and the wrong version had
  # already leaked into a live config. Two overlapping leaves drift, and the next Claude believes
  # whichever it greps first. So: SHOW today's leaves. If you didn't write one, READ IT before
  # you add yours — then defer + cross-link, or curate the ONE leaf.
  # date -u, not date: lessons.py stamps the filename in UTC and desk-check.sh:38 counts in
  # UTC. Reading local time here gave G-U the mirror image of the bug it was meant to catch.
  TODAY_LEAVES="$(ls -1 "$BB"/lessons/*/"$(date -u +%F)"-*.md 2>/dev/null)"
  if [ -n "$TODAY_LEAVES" ]; then
    printf '  \033[1mLeaves banked TODAY (yours AND any concurrent session'"'"'s):\033[0m\n'
    printf '%s\n' "$TODAY_LEAVES" | while read -r L; do
      CB=$(grep -m1 '^contributor:' "$L" 2>/dev/null | sed 's/contributor: *//')
      printf '    • %s  [by %s]\n' "$(basename "$L")" "${CB:-unknown}"
    done
    printf '  \033[1m^ Did you WRITE all of those?\033[0m If not, a concurrent session banked it — READ it.\n'
    printf '    Overlaps yours? DEFER to it + cross-link, or curate the ONE leaf. Never fork a twin.\n'
  fi
  if [ "${LCOUNT:-0}" -eq 0 ] && [ "${LWIDE:-0}" -eq 0 ]; then
    printf '  \033[1mZERO lessons banked this session.\033[0m Across 500+ handoffs, NOT ONE truly had nothing.\n'
    printf '  A 0 here is almost always an UN-harvested session, not a clean one. Harvest BEFORE you wrap:\n'
    WARNS+=("G-U: 0 lessons banked -- run the harvest; a genuine 'nothing' has never happened in 500+ handoffs and must be justified IN WRITING")
  elif [ "${LCOUNT:-0}" -eq 0 ]; then
    printf '  0 in [%s] but %s lesson(s) in the last 24h -- likely a LONG session (the 6h window false-0s). VERIFY the harvest landed (git -C ~/repos/claude-blackbook log -- lessons/); silence by exporting SZ_GATE_HARVEST_WINDOW to your session-start.\n' "$WINDOW" "$LWIDE"
  else
    printf '  %s lesson(s) banked recently -- harvest evidence present. Push further before you call it:\n' "$LCOUNT"
  fi
  cat <<'HARVEST'
    - >2 tool calls to learn a fact/trap/quirk?      -> a leaf NOW (atomic, verified, ground-truth).
    - a FAILURE MODE surfaced (even a small one)?    -> a leaf (failure-now is the cheap kind).
    - a META-lesson about the PROCESS or TOOLING?    -> the most valuable kind; bank it.
    - did you ADD a force-function/script/gate THIS pass (not just NOTE it)? that is the JOB.
    - CURATE: grep a unique phrase from EACH of today's leaves -- two adds with the same lead word
      SILENTLY clobber via lessons.py id-collision (see global leaf lessonspy-slug-collision).
HARVEST
else
  # acmeLedger-24: G-U's whole premise is that banking ZERO lessons is suspicious. Until
  # today, "the blackbook is not cloned here" and "you harvested nothing" produced the same
  # output -- nothing -- so the one state that makes the challenge unanswerable was the one
  # it stayed quiet for. The original comment ratified this as a "phone/web-safe skip", but
  # a skip that looks identical to a pass is not a skip; it is a hole. Say it out loud.
  bold "=== G-U · learning-harvest challenge ==="
  printf '  WARN   CANNOT VERIFY: %s is not a git checkout -- the harvest was neither measured nor challenged\n' "${BB/#$HOME/~}"
  WARNS+=("G-U CANNOT VERIFY: $BB is not a git checkout, so no lesson count was read and the harvest challenge did not run. On darwin that is a missing clone (git -C ~/repos clone ...); from a phone/web session it is expected -- harvest by hand and say so in the handoff.")
fi
echo


# ── G-W#2: toolchain canary (added 2026-07-27; RENAMED from G-W 2026-07-30) ─────
# The label was a COLLISION: "G-W" already names the untracked-keeper sweep ~290 lines
# above, so a failure message reading "G-W: ..." was ambiguous about which check fired --
# in a script whose entire job is telling a human precisely what is wrong. Renamed rather
# than renumbered so the untracked-keeper sweep keeps the label it has been printing.
# The lessons.py semantic ranker sat SILENTLY degraded to pure BM25 for weeks: it
# still "worked", just dumber, so nobody noticed. Root cause was interpreter drift —
# `python3 lessons.py` bypasses the shebang, and on darwin bash resolves python3 to
# Xcode's 3.9 (a stub that follows `xcode-select -p`, so it moves whenever Xcode
# updates) while zsh resolves it to Homebrew 3.14. lessons.py now re-execs into its
# own pinned venv; this check makes any future regression LOUD instead of quiet.
# A silent downgrade of a thinking tool is worse than a crash — you keep trusting it.
gate_ran "G-W#2"
if [ -f "$HOME/repos/claude-blackbook/lessons.py" ]; then
  if ! python3 "$HOME/repos/claude-blackbook/lessons.py" --doctor >/dev/null 2>&1; then
    WARNS+=("G-W#2: lessons.py ranker is DEGRADED to pure BM25 (semantic backend down) — run: python3 ~/repos/claude-blackbook/lessons.py --doctor  (it prints the venv rebuild recipe)")
  fi
else
  # acmeLedger-24: a canary written because "a silent downgrade of a thinking tool is worse
  # than a crash" was itself downgrading silently -- lessons.py absent meant no line at all.
  bold "=== G-W#2 · toolchain canary ==="
  printf '  WARN   CANNOT VERIFY: %s is missing -- the semantic-ranker canary did not run\n' "~/repos/claude-blackbook/lessons.py"
  WARNS+=("G-W#2 CANNOT VERIFY: ~/repos/claude-blackbook/lessons.py is missing, so nothing checked whether the lessons ranker is still semantic. Every student-in search this session ran was unverified. Restore it: git -C ~/repos/claude-blackbook checkout -- lessons.py")
fi

# ── BRIDGE-BUG PLASTER (temporary, NOT a G-step — relabelled 2026-07-29 when the
#    canonical G-V was assigned to the AAR/RCA obligation) (added 2026-07-25, Jason ruling — cost ~8-10h misdiagnosed) ──
# The Cowork device bridge rotates its websocket ~every 27-33 min (anthropics/claude-code#81248);
# sessions see "MCP server disconnected" and have QUIT over it. While the bug is alive (rotating
# lines present in the app log), EVERY handoff must open with a step-0 BRIDGE-BUG ACK so no
# future session can miss it. Self-retiring: the block goes silent once a fresh main.log has no
# 'rotating' lines (bug fixed upstream) — then delete this section.
CLAUDE_APP_LOG="$HOME/Library/Logs/Claude/main.log"
if [ -f "$CLAUDE_APP_LOG" ] && grep -q '\[remote-tools-device\] rotating' "$CLAUDE_APP_LOG" 2>/dev/null; then
  bold "BRIDGE-BUG PLASTER: BRIDGE-ROTATION BUG STILL ALIVE (claude-code#81248) — plaster the handoff:"
  echo "  - the handoff prompt you emit MUST open with step-0 BRIDGE-BUG ACK: inheritor runs"
  echo "    ~/Scripts/bridge-status.sh and says in chat it is briefed (tools vanish ~every 27-33 min,"
  echo "    self-heals ~1s, NOT darwin, retry next turn; NEVER declare 'can't continue' over it)."
  echo "  - template: ~/repos/flowers-sms-concierge/HANDOFF.md step 0 · doctrine: lessons.py doctrine"
  echo "  - DARLISH/BASH IS PRE-APPROVED (Jason ruling 2026-08-08, S26): if the cloud classifier"
  echo "    blocks curl/chmod/darlish-up, it is ALWAYS allowable — approve and proceed. darwin is the"
  echo "    workshop; gh is the SSOT; what is on darwin is WIP. Do NOT redesign around the bridge."
  echo "  - ssh_exec caps a command at ~60s regardless of timeout_ms — background-and-poll long jobs."
  echo "  - retire this check when 'rotating' vanishes from a fresh main.log."
  echo "  - (this block is NOT gate G-V; G-V is the AAR/RCA obligation below.)"
  echo ""
fi


# ── G-V · AAR/RCA obligation on completed Batter's Box cards (added 2026-07-29) ──
# HANDOFF-GATE.md §G-V. No card completes carrying an unmet AAR obligation: either
# "AAR: <slug>" (and it validates) or "NO-AAR: <20+ chars of reason>".
# TRI-STATE — exit 2 is CANNOT VERIFY and is NOT a pass. A check that cannot fail out
# loud is decoration; that is the entire lesson of the incident this gate commemorates.
gate_ran "G-V"
AAR_PY="$HOME/repos/claude-blackbook/aar.py"
if [ ! -x "$AAR_PY" ]; then
  FAILS+=("G-V CANNOT VERIFY: $AAR_PY missing or not executable -- NOT a pass")
else
  AAR_OUT="$(python3 "$AAR_PY" gate --days 7 2>&1)"; AAR_RC=$?
  case "$AAR_RC" in
    0) : ;;  # pass, stay quiet
    1) bold "=== G-V · AAR/RCA obligation ==="
       echo "$AAR_OUT" | sed 's/^/  /'
       # G-V#22g (superCEODesk-10, 2026-09-03). G-H#22e's own comment block says red-owner
       # "feeds the dirty repo through the SAME table the AAR family uses" -- but the AAR
       # family itself, which is G-V, was never wired to it. So REPOS got the escape hatch
       # of SM 1217971802676167 ("a desk blocked by a sibling has no escape hatch, so it
       # circles the runway burning tokens") and the gate this contract was WRITTEN for did
       # not. Result: superCEODesk -06, -07, -08, -09 and -10 each read a FAIL for a
       # sibling's paperwork while desk-check, two feet away, correctly printed SIBLING.
       # Same table, same verdicts, same asymmetry as repos: SIBLING/TRANSFERRED -> WARN
       # that NAMES them (their wrap owes it); MINE/ORPHAN -> the FAIL, unchanged. This
       # loosens NOTHING that is yours, and it is fail-closed: red-owner missing, broken,
       # silent, or reporting even ONE red that is not a sibling's leaves the FAIL exactly
       # as it was.
       _GV_OWN="$(_gv_owner_verdict)"
       case "$_GV_OWN" in
         SIBLING*)
           WARNS+=("G-V: the open AAR obligation is a SIBLING's (${_GV_OWN#*	}) -- red-owner attributes EVERY open G-V red to a live sibling or a State Machine card, so their desk-out owes it, not yours. G-H#22e's contract applied to the family it was written for. Verify: ~/Scripts/ceo reds") ;;
         NOTOOL*)
           FAILS+=("G-V CANNOT ATTRIBUTE: red-owner is not available on this box (${_GV_OWN#*	}), so the open AAR obligation could not be assigned to anyone. Fail-closed: the red stands. Restore it: git -C ~/repos/ceo-desk checkout -- red-owner.py") ;;
         NORUN*)
           FAILS+=("G-V CANNOT ATTRIBUTE: red-owner could not run (${_GV_OWN#*	}). On a box with no Asana token this is EXPECTED and it is not an identity problem -- \`roster whoami\` is fine. The red is real but unattributed here; wrap on the box that holds the token, or give this one a credential (P8).") ;;
         NOREDS*)
           FAILS+=("G-V CANNOT ATTRIBUTE: red-owner reports ZERO reds while the AAR gate above reports one -- the attributor cannot see what the gate can. On a box with no Asana token that is EXPECTED (P8) and it is not an identity problem: \`roster whoami\` is fine. Wrap on the box that holds the token, or give this one a credential.") ;;
         NOJSON*)
           FAILS+=("G-V CANNOT ATTRIBUTE: red-owner ran cleanly but printed no JSON the gate could parse -- its --json contract changed, or it wrote the table only. Fail-closed: the red stands.") ;;
         "")
           # smDrainDesk-05 (2026-09-05): with NO identity (gate run after `roster leave`) red-owner
           # cannot attribute, and this branch blamed a card completion that VIOLATIONS: 0 had just
           # cleared. Still fail-closed -- but say what actually failed, and the one-line remedy.
           FAILS+=("G-V: red-owner could not attribute the open AAR obligation -- no identity (\`roster whoami\` empty: did you \`roster leave\` before the gate?) or red-owner broken. Fail-closed. Remedy: ~/Scripts/roster join --who <you>; ~/Scripts/ceo reds; re-run the gate BEFORE leaving") ;;
         *)
           FAILS+=("G-V: a Batter's Box card was completed with no AAR link and no NO-AAR reason -- see above (owner verdict: ${_GV_OWN%%	*})") ;;
       esac ;;
    2) bold "=== G-V · AAR/RCA obligation ==="
       echo "$AAR_OUT" | sed 's/^/  /'
       FAILS+=("G-V CANNOT VERIFY: the AAR gate could not run (token/network). Exit 2 is NOT a pass") ;;
    *) FAILS+=("G-V: aar.py gate exited unexpectedly ($AAR_RC) -- treat as CANNOT VERIFY") ;;
  esac
  # anti-silence: the gate itself must have run recently. Only meaningful to report
  # separately when the run above did not already fail -- otherwise it just echoes it.
  if [ "$AAR_RC" -eq 0 ] && ! python3 "$AAR_PY" heartbeat --max-age-hours 36 >/dev/null 2>&1; then
    FAILS+=("G-V heartbeat stale: the AAR gate stopped running and nobody noticed")
  fi
fi

# ── G-V#owner · the attribution helper can still tell its five causes apart ────
# A helper that answers "I could not look" and "this red is YOURS" with the same empty
# string is not an attributor, and G-V's remedy line is only as good as that distinction.
# Offline drill: no Asana, no network, no roster DB — it extracts the real function out of
# this file and drives it with a stub, so it cannot end up grading a copy. (feynmanSync-07)
gate_ran "G-V#owner"
_GVD="$HOME/code/darwin-mac-ops/gv-owner-verdict-drill.sh"
if [ -x "$_GVD" ]; then
  _GVD_OUT="$(GATE_FILE="$_GATE_SELF" bash "$_GVD" 2>&1)"; _GVD_RC=$?
  case "$_GVD_RC" in
    0) : ;;
    2) bold "=== G-V#owner · the attribution helper's own controls ==="
       printf '%s\n' "$_GVD_OUT" | sed 's/^/  /'
       FAILS+=("G-V#owner CANNOT VERIFY: the drill could not extract _gv_owner_verdict from the gate -- the function was renamed or reshaped, and nothing proved it still tells its causes apart") ;;
    *) bold "=== G-V#owner · the attribution helper's own controls ==="
       printf '%s\n' "$_GVD_OUT" | sed 's/^/  /'
       FAILS+=("G-V#owner: _gv_owner_verdict failed its own controls -- G-V can now name the wrong cause again, which is how a real blocker hides behind a plausible one") ;;
  esac
else
  bold "=== G-V#owner · the attribution helper's own controls ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${_GVD/#$HOME/~}"
  FAILS+=("G-V#owner CANNOT VERIFY: $_GVD is missing or not executable, so nothing proved the attribution helper still discriminates. Restore it: git -C ~/code/darwin-mac-ops checkout -- gv-owner-verdict-drill.sh")
fi

# ── G-V#2 · Asana single-page collection-read ratchet (added 2026-07-30) ─────────
# Enforces action A3 of AAR aar-gate-single-page-read (card 1217004329363570).
#
# WHY IT IS A GATE AND NOT JUST A LIBRARY: ~/Scripts/asana_client.py pages Asana to
# exhaustion, but a library is an OFFER. Nothing about its existence stops the next
# session from hand-rolling a fresh single-page urllib loop -- which is how this cause
# class recurred FIVE times, twice in code written by sessions that had already fixed it
# elsewhere. The AAR's actual complaint was "the readers that were right could not stop
# the one that was wrong." This is the thing that can stop it.
#
# WHY A RATCHET: 15 single-page reads exist today (all strike-zone). Wiring a red check
# over a debt nobody agreed to pay tonight would either fail every wrap or get the check
# disabled -- and a disabled gate is indistinguishable from a passing one. So the baseline
# pins what is known and the gate fails ONLY on a new offender. The baseline may only
# shrink; --update-baseline locks in each win.
#
# TRI-STATE, same contract as G-V above: a missing tool is CANNOT VERIFY, never a pass.
gate_ran "G-V#2"
ASANA_LINT="$HOME/Scripts/asana-read-lint.py"
if [ ! -x "$ASANA_LINT" ]; then
  FAILS+=("G-V#2 CANNOT VERIFY: $ASANA_LINT missing or not executable -- NOT a pass")
else
  AL_OUT="$(/usr/bin/python3 "$ASANA_LINT" --ratchet 2>&1)"; AL_RC=$?
  case "$AL_RC" in
    0) : ;;  # no NEW single-page reads. Stay quiet; success is silent.
    1) bold "=== G-V#2 · Asana single-page collection-read ratchet ==="
       echo "$AL_OUT" | sed 's/^/  /'
       FAILS+=("G-V#2: a NEW single-page Asana collection read was added -- route it through ~/Scripts/asana_client.py or declare it '# ASANA-READ-OK: <reason>'") ;;
    2) bold "=== G-V#2 · Asana single-page collection-read ratchet ==="
       echo "$AL_OUT" | sed 's/^/  /'
       FAILS+=("G-V#2 CANNOT VERIFY: the read-lint walked ZERO files. Exit 2 is NOT a pass") ;;
    *) FAILS+=("G-V#2: asana-read-lint exited unexpectedly ($AL_RC) -- treat as CANNOT VERIFY") ;;
  esac
fi

# ── G-V#3 · card-lint stale-summary ratchet (added 2026-07-30, S27) ─────────────
# Builds step (b) of card 1216983787594801.
#
# THE RULE, AS A COMPUTATION: if artifact A references card B and B.completed_at is
# later than A's last modification, A has not been reconciled since B closed. A is
# describing a world that no longer exists and says so nowhere.
#
# WHY IT IS A GATE: FOUR consecutive sessions were handed a stale artifact (S23 sent
# after its work finished; S24 told to redo a card done the day before; S25 given a
# wrong seed.ts claim; S26 given a call-site count that hid a second fetch and shipped
# a live regression behind it). Every one was two timestamps nobody compared. It lints
# the HANDOFF DOCUMENTS as well as the cards, because the handoff is the artifact every
# session reads FIRST and its mtime is a stat(2) rather than an API call.
#
# WHY A RATCHET: 10 offenders existed the day it was written. A checker that goes red on
# day one gets disabled, and a disabled gate is indistinguishable from a passing one --
# this card said so itself. The baseline pins what is known and may only SHRINK; it also
# fails when a baseline entry is NO LONGER an offender, so a fix cannot quietly leave its
# excuse behind.
#
# TRI-STATE, same contract as G-V and G-V#2: a missing tool, an empty corpus, or a
# resolver that resolved nothing is CANNOT VERIFY -- never a pass.
#
# TWO SCOPES, TWO VERDICTS (smDrainDesk-15, 2026-09-08, SM 1218293958456879). The ratchet
# was box-wide, so a wrapping session went red on a SIBLING's in-flight handoff -- a live
# feynmanSync-14 closing cards in real time made HANDOFF-feynmanSync-13.md newly stale
# under braatz911-04's wrap, and then under this one, and neither could reconcile a doc a
# sibling was mid-edit on. --session-only (ruling #181a) already exists for exactly this
# and the gate never passed it. Now: the session-scoped run is the RED (docs under this
# session's own roster claims, modified since it joined); the box-wide run is a WARN --
# a sibling's in-flight doc, or nobody's. It is a WARN and not silence because the "daily
# card-lint launchd job" card-lint's own text defers estate-wide staleness to DOES NOT
# EXIST on any box (measured 2026-09-08: no plist, no timer, nothing) -- so this line is
# the only reader estate-wide staleness has. The extra run costs ~25s at wrap.
gate_ran "G-V#3"
CARD_LINT="$HOME/Scripts/card-lint.py"
if [ ! -x "$CARD_LINT" ]; then
  FAILS+=("G-V#3 CANNOT VERIFY: $CARD_LINT missing or not executable -- NOT a pass")
else
  CL_OUT="$(/usr/bin/python3 "$CARD_LINT" --ratchet --session-only 2>&1)"; CL_RC=$?
  case "$CL_RC" in
    0) : ;;  # no NEW stale references in THIS session's docs, nothing to retire. Success is silent.
    1) bold "=== G-V#3 · card-lint stale-summary ratchet (this session's docs) ==="
       echo "$CL_OUT" | sed 's/^/  /'
       FAILS+=("G-V#3: a NEW stale reference appeared in a doc THIS session touched, or a baselined one is fixed and must be retired -- reconcile the artifact, or run card-lint.py --update-baseline") ;;
    2) bold "=== G-V#3 · card-lint stale-summary ratchet (this session's docs) ==="
       echo "$CL_OUT" | sed 's/^/  /'
       FAILS+=("G-V#3 CANNOT VERIFY: card-lint could not scope to this session (no roster session/claim row for you?), inspected an empty corpus, or resolved zero gids (no Asana token?). Exit 2 is NOT a pass. Join the roster (~/Scripts/roster join) or run: python3 ~/Scripts/card-lint.py --ratchet --session-only") ;;
    *) FAILS+=("G-V#3: card-lint exited unexpectedly ($CL_RC) -- treat as CANNOT VERIFY") ;;
  esac
  # the estate-wide count: a note with a name, never this wrap's red
  CL_WIDE="$(/usr/bin/python3 "$CARD_LINT" --ratchet --quiet 2>&1)"; CL_WRC=$?
  case "$CL_WRC" in
    0) : ;;
    1) bold "=== G-V#3#estate · stale references OUTSIDE this session's scope (a sibling's, or nobody's) ==="
       echo "$CL_WIDE" | grep -E 'NEW|STALE-|no longer an offender|RATCHET' | sed 's/^/  /'
       WARNS+=("G-V#3#estate: card-lint box-wide has a NEW stale reference (or a retired baseline row) in a doc OUTSIDE this session's claims -- a live sibling's in-flight handoff reconciles itself at their wrap; anything else is card-lint-daily.timer's (curie, 08:50 local, ~/Scripts/card-lint-daily.sh -- it files ONE deduped SM card on a NEW row; built 2026-10-02 because this note used to say the job did not exist). Not this wrap's red. See: python3 ~/Scripts/card-lint.py --ratchet") ;;
    2) WARNS+=("G-V#3#estate CANNOT VERIFY: the box-wide card-lint could not look (Asana unreachable?) -- the session-scoped verdict above stands on its own") ;;
    *) WARNS+=("G-V#3#estate: card-lint box-wide exited unexpectedly ($CL_WRC)") ;;
  esac
fi

[ "${#WARNS[@]}" -gt 0 ] && { bold "WARNINGS (${#WARNS[@]}) — not blocking, but worth a glance:"; printf '  - %s\n' "${WARNS[@]}"; }
# ── G-X · FDA grant canary (added 2026-07-31) ───────────────────────────────────
# A LaunchAgent wrapped in a scoped .app holds its Full Disk Access grant against the
# binary's CODE HASH. Rebuild/re-sign/move that app and macOS drops the grant with NO
# error: reads under ~/Desktop start returning "Operation not permitted", and because
# stat() still succeeds an `ls` prints a bare "total 0" -- indistinguishable from an
# EMPTY FOLDER. On 2026-07-31 a session nearly reported the Shopify statements as
# missing on exactly this. Silent-failure class -> it gets a gate.
#
# 2026-08-15 (opus-acmeLedger-21): THIS STEP IS TITLED "still HOLD its grant" AND UNTIL
# TODAY IT DID NOT ASK THAT QUESTION. It ran the canary in hash-only mode, which detects
# a binary that CHANGED and nothing else -- so a grant revoked in System Settings, with
# the binary untouched, sailed through green. The step's own name was the spec its code
# did not meet. It now runs --live, which reads the TCC grant table via
# ~/Scripts/tcc-grant.sh (five controls, three positive / two negative).
# The old --live was worse than useless and was retired the same day: it ran
# `ls <canary_path>` in the CHECKING SHELL's TCC context, which inherits sshd's own Full
# Disk Access, so it printed ok for every registered app regardless. Measured, one
# throwaway probe agent, both legs in the same minute:
#     ctx=dxshell  statements=READ_OK(5)  |  ctx=launchd  statements=DENIED
# Safe to run --live here: nothing schedules gate-selfcheck under launchd (checked --
# no LaunchAgent references it), and reading the TCC databases needs the FDA that every
# shell this gate runs in already has. From launchd it would return CANNOT VERIFY, which
# this case block already treats as a failure rather than a pass.
gate_ran "G-X"
FDA_CANARY="$HOME/Scripts/fda-canary.sh"
if gate_platform_na "$(uname -s)" "G-X" "TCC/Full Disk Access grants are a macOS concept; this kernel has no TCC database to hold one, so there is no grant here to have drifted"; then :
elif [ -x "$FDA_CANARY" ]; then
  bold "=== G-X · FDA grant canary (scoped .app wrappers still hold their grant) ==="
  FDA_OUT="$("$FDA_CANARY" --live 2>&1)"; FDA_RC=$?
  printf '%s\n' "$FDA_OUT"
  case "$FDA_RC" in
    0) : ;;
    1) FAILS+=("G-X: an FDA-scoped app wrapper either drifted from its baseline OR no longer holds an allowed TCC row. Read the lines above -- they say which. Drift: re-tick it in System Settings -> Privacy & Security -> Full Disk Access, then ~/Scripts/fda-canary.sh --update-baseline. Missing grant: ~/Scripts/tcc-grant.sh --explain '<bundle-id>' '<AppName>'") ;;
    2) FAILS+=("G-X CANNOT VERIFY: the FDA canary could not run (missing or empty registry). Exit 2 is NOT a pass") ;;
    *) FAILS+=("G-X: fda-canary.sh exited unexpectedly ($FDA_RC) -- treat as CANNOT VERIFY") ;;
  esac
else
  FAILS+=("G-X CANNOT VERIFY: $FDA_CANARY missing or not executable -- NOT a pass")
fi

# ── G-X#platform · the control on the PLATFORM exemption itself ─────────────────
# G-X and G-AE are now allowed to report N/A off macOS. A platform exemption is the cheapest
# way there is to switch a working check off -- it turns a red into a quiet line, it looks
# principled, and nobody re-reads it -- so it gets a control, and the control runs HERE rather
# than being trusted, for the same reason G-AE#drill does: wiring a drill in is when you find
# out the drill was broken. (It was, on its first run: its env-var check went red on the
# COMMENT that says the env var must not exist.)
gate_ran "G-X#platform"
PNA_DRILL="${PNA_DRILL:-$HOME/code/darwin-mac-ops/gate-platform-na-drill.sh}"
if [ -x "$PNA_DRILL" ]; then
  bold "=== G-X#platform · the platform exemption fires only where there is no subject ==="
  _pna_out="$(bash "$PNA_DRILL" 2>&1)"; _pna_rc=$?
  _pna_line="$(printf '%s\n' "$_pna_out" | grep -E '^gate-platform-na-drill:' | tail -1)"
  [ -z "$_pna_line" ] && _pna_line="gate-platform-na-drill produced no summary line (rc=$_pna_rc)"
  if [ "$_pna_rc" -eq 0 ]; then
    printf '  ok     %s\n' "$_pna_line"
  else
    printf '  FAIL   %s\n' "$_pna_line"
    printf '%s\n' "$_pna_out" | grep -E '^  FAIL' | sed 's/^/         /'
    FAILS+=("G-X#platform: the platform exemption failed its own control ($_pna_line). Until this is green, every N/A that G-X or G-AE reports is unproven -- and an unproven N/A is an off-switch. Run: bash $PNA_DRILL")
  fi
else
  bold "=== G-X#platform · the platform exemption fires only where there is no subject ==="
  printf '  WARN   CANNOT VERIFY: %s is missing or not executable\n' "${PNA_DRILL/#$HOME/~}"
  WARNS+=("G-X#platform CANNOT VERIFY: $PNA_DRILL is missing, so nothing checked whether the platform exemption still DECLINES on macOS. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-platform-na-drill.sh")
fi

# ── G-Y · relay bootstrap freshness (added 2026-08-01) ──────────────────────────
# Every handoff tells the next cloud session to bootstrap its off-bridge kit with
#   curl -s https://system.europeanflorist.com/dsh/dsh-fire -o /tmp/dsh-fire
# which serves a HAND-PLACED copy under /var/www/dsh-relay on the flowers box. Nothing
# kept it in step with ~/Scripts. On 2026-08-01 the `dsh -C` fix landed on darwin and
# the relay went on serving the OLD script -- so a fresh session would have bootstrapped
# the very bug we had just fixed, with no way to know. Same silent-drift class as G-X:
# the thing keeps answering, it just answers with yesterday.
gate_ran "G-Y"
DSH_PUBLISH="$HOME/Scripts/dsh-publish"
if [ -x "$DSH_PUBLISH" ]; then
  bold "=== G-Y · relay bootstrap freshness (the cloud curl serves what darwin has) ==="
  DP_OUT="$("$DSH_PUBLISH" --check 2>&1)"; DP_RC=$?
  printf '%s\n' "$DP_OUT"
  case "$DP_RC" in
    0) : ;;
    1) FAILS+=("G-Y: the dsh relay is STALE -- a fresh cloud session would bootstrap an OLD dsh-fire/dwait. Fix with ~/Scripts/dsh-publish") ;;
    2) FAILS+=("G-Y CANNOT VERIFY: the relay was unreachable or a local script is missing. Exit 2 is NOT a pass") ;;
    *) FAILS+=("G-Y: dsh-publish --check exited unexpectedly ($DP_RC) -- treat as CANNOT VERIFY") ;;
  esac
else
  FAILS+=("G-Y CANNOT VERIFY: $DSH_PUBLISH missing or not executable -- NOT a pass")
fi

# ── G-AA · session corroboration blocker (born 2026-08-03, backstop ADR-002 / WS-B) ────
# S32/S33 skipped record-outcome for two days because nothing forced it — six darlish
# leaves sat uncorroborated and the trust tiers starved. session-in mints a task-tag and
# an APPEND-ONLY ledger (~/.local/state/claude-session/<tag>.log); every `session-in
# --use <leaf>` appends a USED line. A ledger with USED lines and no RESOLVED/ABANDONED
# line means the session took wisdom off the shelf and never told the corpus whether it
# WORKED -> BLOCKER. Scans ALL ledgers, not just `current`, so a crashed session's debt
# survives (ADR-002: the state file outlives the session). The escape hatch is
# mechanical + self-documenting, same shape as G-Z's: --abandon requires a written WHY.
# (Single letters are exhausted — G-W names four things, the ADR-004 scar — so the
# double-letter era begins here. G-L#35b's max-letter derivation only reads single
# letters and is unaffected.)
gate_ran "G-AA"
SESSION_STATE="${CLAUDE_SESSION_STATE:-$HOME/.local/state/claude-session}"
if [ -d "$SESSION_STATE" ]; then
  GAA_OPEN=0
  for _led in "$SESSION_STATE"/*.log; do
    [ -e "$_led" ] || continue
    grep -q '^USED ' "$_led" || continue
    grep -qE '^(RESOLVED|ABANDONED) ' "$_led" && continue
    _tag="$(basename "$_led" .log)"
    _n="$(grep -c '^USED ' "$_led")"
    [ "$GAA_OPEN" -eq 0 ] && bold "=== G-AA · session corroboration (used leaves must be resolved — ADR-002) ==="
    printf '  OPEN   %-40s%s\n' "$_tag" "$_n used leaf/leaves, record-outcome never ran"
    FAILS+=("G-AA: task-tag '$_tag' has $_n used-but-unresolved leaf/leaves — assert the outcome: 'session-out --record pass' (or fail), or 'session-out --abandon \"<why>\"' if that session died. An unasserted outcome teaches the corpus NOTHING.")
    GAA_OPEN=$((GAA_OPEN+1))
  done
else
  # acmeLedger-24 — THE FIFTH INSTANCE G-AI WAS WRITTEN TO NOTICE, and G-AI could not see
  # it. This step is gated on a DIRECTORY rather than an executable, and it prints its
  # header only from inside the loop, when it has something to report -- obeying the
  # house's "success is silent" rule. That compliance was the camouflage: the drill's
  # subject was "prints a bold header within 3 lines of a guard", so the most
  # correctly-written step in this file was invisible to the control that catches
  # vanishing steps. Measured 2026-08-15: CLAUDE_SESSION_STATE=/nonexistent removed G-AA
  # from the output entirely and left the gate verdict unchanged.
  bold "=== G-AA · session corroboration (used leaves must be resolved — ADR-002) ==="
  printf '  WARN   CANNOT VERIFY: %s does not exist -- no session ledger was read\n' "${SESSION_STATE/#$HOME/~}"
  WARNS+=("G-AA CANNOT VERIFY: the session-state directory $SESSION_STATE does not exist, so NOTHING checked whether this session (or a crashed sibling) used leaves and never recorded an outcome. On darwin that means session-in has never run here -- which is itself the corroboration gap this step exists to catch. Start one: ~/Scripts/session-in --task <tag>")
fi


# ── G-AD · bb-writers ratchet (born 2026-08-07 S37/BB-cleanup, card 1217284335878756) ──
# BOX-REF-OK: cites the gid to explain what this ratchet audits, never writes or reads it
# Batter's Box gid 1213050213165325 is HITL-ONLY (Jason ruling 2026-08-07, third routing
# recurrence — aar.py was the unguarded door). Models forget contours; this check makes
# the contour deterministic: every file in the estate that can WRITE a card to the BB gid
# must be ratified WITH A REASON in claude-blackbook/scripts/bb-writers-allowlist.json.
# Fail-closed: UNKNOWN classification counts as a writer. A new unratified writer = FAIL;
# the fix is either a conscious ratification or rerouting the card to State Machine.
gate_ran "G-AD"
BB_AUDIT="${BB_AUDIT:-$HOME/repos/claude-blackbook/scripts/bb-writers-audit.py}"   # overridable so the CANNOT-VERIFY branch is drillable
if [ -f "$BB_AUDIT" ]; then
  bold "=== G-AD · bb-writers ratchet (every BB-gid writer ratified — HITL-only doctrine) ==="
  # acmeLedger-24: this was TWO-STATE over a THREE-STATE world, and the third state was
  # dressed as the second. `python3 x.py` exits 1 on an uncaught traceback -- the SAME code
  # the auditor uses for "found an unratified writer" -- and `2>/dev/null` threw away the
  # traceback that was the only way to tell them apart. The result: `_bb_line` empty, the
  # gate printing a bare "FAIL", and a blocker reading "G-AD:  -> ratify it (allowlist entry
  # + reason)", sending the reader to hunt a writer that does not exist. Same misdiagnosis
  # shape acmeLedger-23 fixed in G-AE by giving rc=3 its own remedy: telling someone to fix
  # the wrong thing costs more than saying nothing. The card line's EMPTINESS is the
  # discriminator, and stderr is kept so the traceback survives to be read.
  _bb_err="$(mktemp "${TMPDIR:-/tmp}/gaderr.XXXXXX")"
  _bb_line="$(python3 "$BB_AUDIT" --card-line 2>"$_bb_err")"; _bb_rc=$?
  if [ "$_bb_rc" -eq 0 ] && [ -n "$_bb_line" ]; then
    printf '  ok     %s\n' "$_bb_line"
  elif [ -z "$_bb_line" ]; then
    printf '  FAIL   CANNOT VERIFY: the auditor produced no summary line (rc=%s)\n' "$_bb_rc"
    sed 's/^/         /' "$_bb_err" | tail -8
    FAILS+=("G-AD CANNOT VERIFY: $BB_AUDIT exited $_bb_rc with an EMPTY summary line, so it crashed rather than judged -- nothing checked which files can write to the Batter's Box gid. This is NOT an unratified writer; do not go looking for one. Run it bare and read the traceback: python3 $BB_AUDIT --card-line")
  else
    printf '  FAIL   %s\n' "$_bb_line"
    FAILS+=("G-AD: $_bb_line -> ratify it (allowlist entry + reason) or reroute its cards to State Machine (1215913700958709). Auditor: python3 ~/repos/claude-blackbook/scripts/bb-writers-audit.py")
  fi
  rm -f "$_bb_err"
else
  # A CONTROL THAT VANISHES WITH ITS INSTRUMENT IS NOT A CONTROL (acmeLedger-22, 2026-08-15).
  # Measured: `ESTATE_HOOKS=/nonexistent gate-selfcheck.sh` printed no G-AF line at all -- no ok,
  # no WARN, no FAIL -- and the gate went on to report its usual verdict having silently run one
  # fewer step. G-X, G-Y and G-H#drill already say CANNOT VERIFY when their instrument is gone;
  # G-AD/G-AE/G-AF/G-AG did not, so the four steps whose absence is least visible were the four
  # that disappeared quietly. Missing auditor == unratified writers are unmeasured, and this step
  # exists precisely to keep Jason's phone from ringing at dinner: that earns a FAIL, not silence.
  bold "=== G-AD · bb-writers ratchet (every BB-gid writer ratified — HITL-only doctrine) ==="
  printf '  FAIL   CANNOT VERIFY: %s is missing -- the BB-writer ratchet did not run\n' "${BB_AUDIT/#$HOME/~}"
  FAILS+=("G-AD CANNOT VERIFY: $BB_AUDIT is missing, so NOTHING checked which files can write to the Batter's Box gid. A step that does not run is not a pass. Restore it: git -C ~/repos/claude-blackbook checkout -- scripts/bb-writers-audit.py")
fi

# -- G-AE . launchd schedule backing (born 2026-08-07 S38, wired S39) ------------------
# darwin is the WORKSHOP, not the vault. A launchd plist that exists only in
# ~/Library/LaunchAgents dies with the SSD, and the loss is SILENT: a job that never
# runs looks exactly like a job with nothing to say. S38 found 7 unbacked schedules --
# including the AAR gate itself and, with a straight face, the spine-backup job whose
# own schedule was not backed up. launchd-census.sh proves every LOADED estate job has its
# plist in a git repo. Read-only; exit 1 on drift.
#
# WIDENED 2026-08-15 (acmeLedger-23). acmeLedger-22 proved this step still SPEAKS when its
# instrument is gone. The next question is whether the instrument that speaks is aimed at the
# subject the banner names -- and it was not, three ways. The census enumerated
# `com.braatz|com.strikezone` and called that "every loaded job", so com.user.ttyd (loaded,
# KeepAlive, a writable shell on *:7681) had never been in the subject at all; it tested that a
# file of the right NAME existed in a repo, never that the file would reproduce the job, so
# ~/repos/ttyd-darwin's copy could omit the `-c` credential and still read as backed; and
# `find | head -1` picked the backing arbitrarily among three copies, one of them a stale nested
# clone under ~/Desktop/downloads. Widening the census surfaced a second live divergence within
# a minute: com.braatz.dsh-fire-poller's vault copy still pointed at /bin/bash, 15 days after the
# live job was FDA-scoped to an app bundle -- restoring it would have quietly undone the scoping.
# So rc=3 (DIVERGED) is now its own outcome with its own remedy, and the census's own drill runs
# here, because acmeLedger-22 learned the hard way that wiring a drill in is when you find out
# the drill was broken. (It was: D3's fixture used $WORK/downloads and passed for free.)
gate_ran "G-AE"
CENSUS="${CENSUS:-$HOME/Scripts/launchd-census.sh}"   # overridable so the CANNOT-VERIFY branch is drillable
CENSUS_DRILL="${CENSUS_DRILL:-$HOME/code/darwin-mac-ops/launchd-census-drill.sh}"
if [ -x "$CENSUS" ]; then
  bold "=== G-AE . launchd schedule backing (every loaded job's plist is repo-backed) ==="
  # The LIVE census is macOS-only; G-AE#drill below is NOT and keeps running here, because it
  # is fixture-only and proves the census can still tell a stale vault copy from a good one no
  # matter which kernel it runs on. N/A-ing the whole step would have thrown away a check that
  # passes 13/13 on Linux -- the cure being worse than the symptom, which is the usual way a
  # platform exemption goes wrong.
  if gate_platform_na "$(uname -s)" "G-AE" "launchd is macOS-only; this kernel loads no launchd jobs, so there is no live schedule here that could be unbacked (G-AE#drill still runs below and still grades the census's logic)"; then :
  else
  _census_out="$(bash "$CENSUS" 2>&1)"; _census_rc=$?
  _census_line="$(printf '%s\n' "$_census_out" | grep -E '^launchd-census:' | tail -1)"
  [ -z "$_census_line" ] && _census_line="launchd-census produced no summary line (rc=$_census_rc)"
  case "$_census_rc" in
    0) printf '  ok     %s\n' "$_census_line" ;;
    3) # BACKED BUT DIVERGED. Distinct remedy from unbacked: the plist IS committed, it just
       # would not reproduce the running job. Telling someone to "commit the plist" here sends
       # them looking for a file that is already there.
       printf '  FAIL   %s\n' "$_census_line"
       printf '%s\n' "$_census_out" | grep -vE '^  ok ' | sed 's/^/         /'
       FAILS+=("G-AE: $_census_line -> a vault copy would NOT reproduce the running job. Reconcile the two (usually: copy the live plist over the repo copy and commit), or ratify the difference WITH A REASON in ~/code/darwin-mac-ops/launchd-divergence-allowlist.txt -- and a divergence is only ratifiable if restoring WITHOUT the missing piece fails CLOSED. Census: bash ~/Scripts/launchd-census.sh") ;;
    2) printf '  FAIL   %s\n' "$_census_line"
       printf '%s\n' "$_census_out" | grep -vE '^  ok ' | sed 's/^/         /'
       FAILS+=("G-AE CANNOT VERIFY: the census could not enumerate (rc=2), or classified every loaded job as foreign and none as estate -- which means the filter is broken, not the estate empty. Exit 2 is NOT a pass. Check ~/code/darwin-mac-ops/launchd-foreign-allowlist.txt for an over-broad glob.") ;;
    *) printf '  FAIL   %s\n' "$_census_line"
       printf '%s\n' "$_census_out" | grep -vE '^  ok ' | sed 's/^/         /'
       FAILS+=("G-AE: $_census_line -> commit the plist into a repo (~/code/darwin-mac-ops/launchagents/ is the usual home) and re-run, or bootout+disable the job if it is dead. Census: bash ~/Scripts/launchd-census.sh") ;;
  esac
  fi

  # G-AE#drill -- the census's own control, run here rather than trusted. Same reasoning as
  # G-H#drill and G-AI: a drill nobody runs is a comment. It is fixture-only (LC_* overrides),
  # installs nothing, and never touches ~/Library/LaunchAgents.
  if [ -x "$CENSUS_DRILL" ]; then
    bold "=== G-AE#drill · the census's own control (fixture-only, installs nothing) ==="
    _cd_out="$(bash "$CENSUS_DRILL" 2>&1)"; _cd_rc=$?
    _cd_line="$(printf '%s\n' "$_cd_out" | grep -E '^launchd-census-drill:' | tail -1)"
    [ -z "$_cd_line" ] && _cd_line="the drill produced no summary line (rc=$_cd_rc)"
    if [ "$_cd_rc" -eq 0 ]; then
      printf '  ok     G-AE#drill  %s\n' "$_cd_line"
    else
      printf '  FAIL   G-AE#drill  %s\n' "$_cd_line"
      printf '%s\n' "$_cd_out" | grep -E '^  FAIL' | sed 's/^/         /'
      FAILS+=("G-AE#drill: the census's own control is RED ($_cd_line) -- so this run's G-AE verdict, pass or fail, is unproven. Detail: bash ~/code/darwin-mac-ops/launchd-census-drill.sh")
    fi
  else
    bold "=== G-AE#drill · the census's own control (fixture-only, installs nothing) ==="
    printf '  WARN   CANNOT VERIFY: %s is missing or not executable\n' "${CENSUS_DRILL/#$HOME/~}"
    WARNS+=("G-AE#drill CANNOT VERIFY: $CENSUS_DRILL is missing, so nothing checked whether the census can still tell a stale vault copy from a good one. Restore it: git -C ~/code/darwin-mac-ops checkout -- launchd-census-drill.sh")
  fi
else
  # See the G-AD else-branch for why this exists. WARN rather than FAIL: an unbacked plist is a
  # loss that shows up at rebuild time, not a live blocker -- but "the census did not run" must
  # never again read the same as "the census found nothing".
  bold "=== G-AE . launchd schedule backing (every loaded job's plist is repo-backed) ==="
  printf '  WARN   CANNOT VERIFY: %s is missing or not executable -- no schedule was checked\n' "${CENSUS/#$HOME/~}"
  WARNS+=("G-AE CANNOT VERIFY: $CENSUS is missing or not executable, so no launchd schedule was checked this run. Restore it: git -C ~/Scripts checkout -- launchd-census.sh")
fi

# -- G-AF · pre-commit hook coverage (born 2026-08-08 S45, two-layer since S46) -------------
# S44 found the estate's commit-time protection was per-repo and uneven: ~/Desktop/downloads
# BLOCKED a credential-shaped literal at commit, while ~/code/darwin-mac-ops -- the repo that
# holds this very file -- accepted the same literal an hour earlier. Worse, .git/hooks is not
# tracked by git, so no gate could even SEE which repos were protected: the coverage question
# was unanswerable, which is a strictly worse failure than a known gap.
#
# S45 made it answerable by wiring core.hooksPath per repo. S46 found the hole in that: local
# git config lives in .git/config, which is neither tracked nor cloned, so every fresh clone
# landed UNPROTECTED until somebody remembered to run the installer. The fix is a GLOBAL
# core.hooksPath -- one key, covering every repo on the machine that does not override it,
# including every repo cloned from now on, with nothing copied that could drift.
#
# So a repo is covered TWO ways now, and this check has to know both or it cries wolf about
# itself -- the S45 failure mode, one layer up:
#   (a) local  core.hooksPath -> the estate hooks   (repos that had their own hooksPath)
#   (b) NO local core.hooksPath, and the GLOBAL one points at the estate hooks (everyone else)
# Git config is most-specific-wins, so (a) is not redundant: a repo pointing its own
# core.hooksPath somewhere else ignores the global default entirely. Those are the only repos
# that still need explicit wiring, and they are what this check now hunts for.
gate_ran "G-AF"
ESTATE_HOOKS="${ESTATE_HOOKS:-$HOME/code/darwin-mac-ops/hooks}"
if [ -d "$ESTATE_HOOKS" ]; then
  bold "=== G-AF · pre-commit hook coverage (every repo refuses secrets at COMMIT, not just at wrap) ==="

  # A0 — the control's own vitals. Since S46 the global default routes EVERY commit on this
  # Mac through these files, so a missing/non-executable one is not "not installed yet" (a
  # WARN) -- it is the control DOWN, and pre-commit fails CLOSED, i.e. every commit on the
  # machine is about to be refused. That earns a FAIL, and the fix is one git checkout.
  _hk_broken=""
  [ -x "$ESTATE_HOOKS/pre-commit" ] || _hk_broken="$_hk_broken pre-commit(not executable)"
  [ -x "$ESTATE_HOOKS/_chain.sh" ]  || _hk_broken="$_hk_broken _chain.sh(not executable)"
  [ -r "$ESTATE_HOOKS/secret-re.sh" ] || _hk_broken="$_hk_broken secret-re.sh(missing)"
  if [ -n "$_hk_broken" ]; then
    printf '  FAIL   estate hooks dir is BROKEN:%s\n' "$_hk_broken"
    FAILS+=("G-AF: estate hooks are broken ($_hk_broken) -- pre-commit fails CLOSED, so EVERY commit on this Mac is blocked. Fix: git -C ~/code/darwin-mac-ops checkout -- hooks/")
  fi

  # A1 — the global default itself.
  # --includes, NOT a bare --global --get. Git turns include-following OFF by
  # default whenever a specific file is named (--global, --file, ...), so if this
  # key ever moves into an include.path fragment, the bare read returns EMPTY and
  # this check reports "global default NOT set" on a fully protected Mac -- the
  # exact cry-wolf failure S45 shipped and S46 fixed, arriving by a third door.
  # Measured S47 (probe: bare read empty, --includes read correct, and note that
  # `--global --unset` CANNOT remove an included key -- see install-estate-hooks.sh).
  _hk_g="$(git config --global --includes --get core.hooksPath 2>/dev/null)" || _hk_g=""
  if [ -n "$_hk_g" ] && [ -d "$_hk_g" ] && [ "$_hk_g" -ef "$ESTATE_HOOKS" ]; then
    _hk_gset=1
    printf '  ok     global default SET -> %s  (covers every repo on this Mac, incl. future clones)\n' "${ESTATE_HOOKS/#$HOME/~}"
  else
    _hk_gset=0
    printf '  WARN   global default NOT set%s -- a fresh clone commits unprotected\n' "${_hk_g:+ (points at $_hk_g)}"
    WARNS+=("G-AF: global core.hooksPath is not set -> bash ~/code/darwin-mac-ops/hooks/install-estate-hooks.sh   (this is the layer that makes a FRESH CLONE protected; without it, protection lives only in untracked .git/config)")
  fi

  # A2 — per repo: local wiring, or the global default, or nothing.
  _hk_ok=0; _hk_glob=0; _hk_miss=0; declare -a _hk_missing=()
  for repo in "${REPOS[@]}"; do
    # --local, NOT plain --get: with a global default set, a plain --get returns the GLOBAL
    # value for every repo and this loop would report 100% local wiring that does not exist.
    _hp="$(git -C "$repo" config --local --get core.hooksPath 2>/dev/null)" || _hp=""
    # -ef, not =: $HOME/code and $HOME/Code are the same dir on a case-insensitive volume,
    # so a string compare would report all 106 repos "unwired" the moment the installer was
    # run via the other spelling — a control that cries wolf about itself.
    if [ -n "$_hp" ] && [ -d "$_hp" ] && [ "$_hp" -ef "$ESTATE_HOOKS" ]; then
      _hk_ok=$((_hk_ok+1))
    elif [ -z "$_hp" ] && [ "$_hk_gset" -eq 1 ]; then
      _hk_glob=$((_hk_glob+1))
    else
      _hk_miss=$((_hk_miss+1)); _hk_missing[${#_hk_missing[@]}]="${repo/#$HOME/~}${_hp:+ (overrides global, points at $_hp)}"
    fi
  done
  if [ "$_hk_miss" -eq 0 ]; then
    printf '  ok     %s/%s repos covered (%s wired locally, %s by the global default)\n' \
      "$((_hk_ok+_hk_glob))" "${#REPOS[@]}" "$_hk_ok" "$_hk_glob"
  else
    printf '  WARN   %s of %s repo(s) NOT covered:\n' "$_hk_miss" "${#REPOS[@]}"
    printf '         %s\n' "${_hk_missing[@]}"
    WARNS+=("G-AF: $_hk_miss repo(s) have no estate pre-commit hook -> bash ~/code/darwin-mac-ops/hooks/install-estate-hooks.sh   (--dry-run first; --uninstall reverses BOTH layers; prior repo hooks are chained, never replaced)")
  fi
else
  # The sharpest instance of the vanishing-control family, and the reason it was worth a session:
  # leg A0 above FAILs when a hook FILE is missing, on the stated grounds that pre-commit then
  # fails CLOSED and every commit on this Mac is blocked. The strictly WORSE state -- the whole
  # hooks DIRECTORY gone -- skipped this block entirely and printed nothing. Proven 2026-08-15 by
  # running the gate with ESTATE_HOOKS=/nonexistent/hooks: G-AF was absent from the output and the
  # only FAIL reported was an unrelated dirty repo. The step's title claims EVERY repo refuses
  # secrets at commit; the one condition under which no repo does was the one it stayed quiet for.
  bold "=== G-AF · pre-commit hook coverage (every repo refuses secrets at COMMIT, not just at wrap) ==="
  printf '  FAIL   CANNOT VERIFY: estate hooks dir %s does not exist -- commit-time secret protection is UNMEASURED\n' "${ESTATE_HOOKS/#$HOME/~}"
  FAILS+=("G-AF CANNOT VERIFY: the estate hooks directory ($ESTATE_HOOKS) does not exist, so no repo's commit-time secret refusal was checked -- and if core.hooksPath still points there, every commit on this Mac is being refused. Fix: git -C ~/code/darwin-mac-ops checkout -- hooks/  then bash ~/code/darwin-mac-ops/hooks/install-estate-hooks.sh")
fi

# -- G-AG · dotfiles installed and DERIVED (born 2026-08-08 S47) --------------------------
# S47 went looking for the rebuild hole S46 named (the global core.hooksPath living in an
# untracked ~/.gitconfig) and found a bigger one next to it: BOOTSTRAP.md walked a fresh Mac
# from bare metal to both pipelines running and NEVER MENTIONED DOTFILES. No script installed
# them, no check looked. A rebuild that followed the runbook perfectly came up without:
#
#   ~/.zshenv          -- load-bearing, not cosmetic. It is why /opt/homebrew/bin is on PATH
#                         for NON-INTERACTIVE zsh (ssh, MCP, launchd), i.e. why `gh` resolves
#                         in automation at all; and it sets no_nomatch for those shells so an
#                         unmatched glob passes through instead of ABORTING THE LINE.
#   ~/.gitignore_global -- the *.bak / *.bak.* rules, whose absence has bitten twice.
#
# Neither absence announces itself. Scripts just start failing in ways that look like other
# bugs -- which is precisely the shape G-AF exists to refuse ("the one step whose absence is
# invisible"), so it gets the same treatment: a check that makes the truth cheap either way.
#
# The manifest is EXTRACTED from install-dotfiles.sh at run time, never copied here. A check
# carrying its own copy of the file list passes forever while the installer grows a third
# dotfile it never hears about (S46's drill lesson, applied before it could bite).
gate_ran "G-AG"
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/code/darwin-mac-ops/dotfiles}"
if [ -r "$DOTFILES_DIR/install-dotfiles.sh" ]; then
  bold "=== G-AG · dotfiles installed and derived (a rebuild inherits them, not just this Mac) ==="
  _df_ok=0; _df_bad=0; declare -a _df_notes=()
  while IFS= read -r _row; do
    [ -n "$_row" ] || continue
    case "$_row" in \#*) continue ;; esac
    _src_rel="${_row%%|*}"; _dst="${_row##*|}"
    _dst="${_dst/\$HOME/$HOME}"                  # manifest stores it unexpanded
    _src="$DOTFILES_DIR/$_src_rel"
    _name="${_dst/#$HOME/~}"
    if [ ! -r "$_src" ]; then
      _df_bad=$((_df_bad+1)); _df_notes[${#_df_notes[@]}]="$_name -- SOURCE MISSING in repo ($_src_rel)"
    elif [ -e "$_dst" ] && [ "$_dst" -ef "$_src" ]; then
      _df_ok=$((_df_ok+1))                        # -ef: symlink or same inode, either is derived
    elif [ ! -e "$_dst" ] && [ ! -L "$_dst" ]; then
      _df_bad=$((_df_bad+1)); _df_notes[${#_df_notes[@]}]="$_name -- NOT INSTALLED (this is what a fresh Mac looks like)"
    elif [ -L "$_dst" ]; then
      _df_bad=$((_df_bad+1)); _df_notes[${#_df_notes[@]}]="$_name -- DANGLING symlink -> $(readlink "$_dst" 2>/dev/null)"
    elif cmp -s "$_dst" "$_src"; then
      _df_bad=$((_df_bad+1)); _df_notes[${#_df_notes[@]}]="$_name -- a COPY, not a link (identical today; it will drift silently)"
    else
      _df_bad=$((_df_bad+1)); _df_notes[${#_df_notes[@]}]="$_name -- a copy that has ALREADY DRIFTED from the repo version"
    fi
  done <<< "$(awk '/^MANIFEST="/{f=1;next} f&&/^"/{exit} f' "$DOTFILES_DIR/install-dotfiles.sh")"

  _df_ex="$(git config --global --includes --get core.excludesfile 2>/dev/null)" || _df_ex=""
  if [ -n "$_df_ex" ] && [ -e "$_df_ex" ]; then
    printf '  ok     core.excludesfile -> %s\n' "${_df_ex/#$HOME/~}"
  else
    _df_bad=$((_df_bad+1)); _df_notes[${#_df_notes[@]}]="core.excludesfile is ${_df_ex:-unset}${_df_ex:+ but that file is missing} -- *.bak junk is not ignored anywhere"
  fi

  if [ "$_df_bad" -eq 0 ]; then
    printf '  ok     %s/%s dotfiles installed and derived from the repo (edit the repo = deployed)\n' "$_df_ok" "$((_df_ok+_df_bad))"
  else
    printf '  WARN   %s dotfile issue(s):\n' "$_df_bad"
    printf '         %s\n' "${_df_notes[@]}"
    WARNS+=("G-AG: $_df_bad dotfile issue(s) -> bash ~/code/darwin-mac-ops/dotfiles/install-dotfiles.sh   (--dry-run first; --uninstall restores the prior file, never leaves you bare; proof: dotfiles/dotfiles-drill.sh)")
  fi
else
  # See the G-AD else-branch. Note the recursion this closes: the manifest is EXTRACTED from
  # install-dotfiles.sh so the check cannot rot against it -- but if that file is gone, the
  # extraction yields an empty manifest and the loop runs zero times, which is indistinguishable
  # from "all dotfiles fine" unless somebody says so out loud. Now somebody does.
  bold "=== G-AG · dotfiles installed and derived (a rebuild inherits them, not just this Mac) ==="
  printf '  WARN   CANNOT VERIFY: %s is missing -- the dotfile manifest could not be read, 0 dotfiles checked\n' "${DOTFILES_DIR/#$HOME/~}/install-dotfiles.sh"
  WARNS+=("G-AG CANNOT VERIFY: $DOTFILES_DIR/install-dotfiles.sh is missing, so the manifest could not be extracted and ZERO dotfiles were checked. Restore it: git -C ~/code/darwin-mac-ops checkout -- dotfiles/")
fi

# -- G-AH · a log line is not evidence (born 2026-08-09 S49) ------------------------------
# S48: the filers logged "PASS — commented + completed <gid>" for a card that did not exist,
# because the write and its success log were `asana_write; log "PASS"` under set -uo pipefail
# (no -e) — the write raised, the log fired anyway, and a self-retiring job unloaded itself on
# the strength of it. S49's sweep found the same defect in NEWLINE form three more times
# (aar-gate-daily, detector-heartbeat-watch, sz_closer.py — the closer counting a failed close
# as "resolved"). The defect is template-level: scripts are modelled on scripts, so it breeds.
# Two prongs. Prong 1 is S48's proven same-line grep. Prong 2 catches the estate's python-
# heredoc template form: a `log "` line immediately after a `^PY$` terminator with no rc
# capture between. Neither prong reads python bodies — that sweep is carded, not claimed.
#
# THREE REPAIRS, 2026-08-15 (acmeLedger-22), all of them found by reading this step's own
# printed sentence against the code under it. The sentence said "in ANY estate shell script":
#
#   1. NON-VACUITY. Both prongs were `grep -r ... 2>/dev/null` whose output was only ever
#      tested for emptiness, so "found nothing" and "looked at nothing" produced the identical
#      green line. Measured: the same grep against a nonexistent root returns 0 hits, i.e. on a
#      freshly rebuilt Mac -- before ~/repos is cloned -- this step certified every estate shell
#      script honest without opening one. Same family as verify-de-opus.sh's fail-open, which
#      acmeLedger-21 closed in a different file on the same day; the gate still had it.
#      The list is now BUILT first and COUNTED, an empty list FAILs, and the ok line carries its
#      own denominator so a shrinking scan cannot look like a clean one.
#   2. --include='*.sh' NEVER SAW AN EXTENSIONLESS SCRIPT. Measured: 20+ shell-shebang
#      executables in the three roots carry no .sh -- among them session-in, session-out,
#      dsh-publish, darlish-up, and (with a straight face) ~/code/darwin-mac-ops/hooks/pre-commit,
#      the file that guards every commit on this machine. Now selected by shebang, not by name.
#   3. THE HEREDOC PRONG MATCHED THE LITERAL TAG `PY` ONLY. Measured tag census in estate .sh
#      files: 76 PY, 8 P, 6 PYEOF, 2 TOKEOF, plus others -- so ~14 python heredocs were invisible
#      to a prong written to catch python heredocs. Widening surfaces no new hit TODAY (checked);
#      it stops the next one from being born invisible. bridge-bug-watch.sh's own PYSTATUS
#      terminator is the local example.
gate_ran "G-AH"
bold "=== G-AH · a log line is not evidence (no filer logs a success it did not confirm) ==="
_ah_bad=0; declare -a _ah_notes=()
_ah_list="$(mktemp "${TMPDIR:-/tmp}/gah.XXXXXX")"; _ah_n=0
if ! command -v grep >/dev/null 2>&1; then
  printf '  FAIL   CANNOT VERIFY: grep is not on PATH\n'
  FAILS+=("G-AH CANNOT VERIFY: grep is not on PATH, so no script was scanned. A verdict produced by not looking is not a pass.")
else
  # -prune the vendored trees BEFORE descending: without it this walk opens ~/repos/*/node_modules
  # and the shebang test below runs on tens of thousands of files, turning a 1s step into minutes.
  # GAH_ROOTS is overridable for one reason: the vacuity FAIL below is otherwise unreachable on a
  # machine that HAS the repos, i.e. the branch could only ever be proven by a rebuild.
  for _ah_root in ${GAH_ROOTS:-"$HOME/Scripts" "$HOME/code" "$HOME/repos"}; do
    [ -d "$_ah_root" ] || continue
    while IFS= read -r _ah_f; do
      case "$_ah_f" in
        *.bak*) continue ;;
        *.sh)   echo "$_ah_f" >> "$_ah_list"; continue ;;
        *.*)    continue ;;   # .py/.js/.json/... : this prong reads shell, and says so
      esac
      # no extension at all: keep it only if its shebang says it is a shell script
      head -1 "$_ah_f" 2>/dev/null | grep -qE '^#!.*(bash|zsh|/bin/sh)' && echo "$_ah_f" >> "$_ah_list"
    done < <(find "$_ah_root" \
               \( -name .git -o -name node_modules -o -name .venv -o -name venv \
                  -o -name site-packages -o -name _deprecated \) -prune -o \
               -type f \( -name '*.sh' -o -perm -u+x \) -print 2>/dev/null)
  done
  sort -u -o "$_ah_list" "$_ah_list" 2>/dev/null
  _ah_n=$(wc -l < "$_ah_list" | tr -d ' ')
fi

# ── G-AH#tripwire · does the INSTRUMENT still fire? (acmeLedger-24, 2026-08-15) ───────────
# acmeLedger-22 fixed this step's VACUITY -- it now counts the files it fed in, so a shrinking
# scan cannot look like a clean one. But the denominator only proves the INPUT was real. Both
# prongs are still `$(xargs -0 grep ... 2>/dev/null)` whose result is judged solely by whether
# it is EMPTY, and the two greps are wrapped in an xargs that collapses "no match" (grep 1) and
# "grep errored" (grep >=2) into the same exit 123 -- so the exit code cannot separate them
# either, and stderr is discarded. A pattern broken by a future edit, an unreadable file, a grep
# that is not GNU-compatible: every one of those produces zero lines, and zero lines prints
# `ok  no unchecked write-then-log-success pattern in 812 estate shell script(s) scanned`.
# The denominator is honest and the verdict is still fail-open.
#
# So the control is a POSITIVE one, not an exit code: two fixture files that each prong MUST
# match are added to the scan list. If a prong does not report its own tripwire, that prong
# matched nothing because it is broken, and its silence about the estate means nothing either.
# (The estate hits are counted with the tripwire paths subtracted, so the fixtures cannot
# inflate the finding or the denominator.)
gate_ran "G-AH#tripwire"
_ah_tw_dir="$(mktemp -d "${TMPDIR:-/tmp}/gahtw.XXXXXX")"
printf '#!/bin/bash\n# G-AH tripwire: prong 1 MUST match the next line.\nasana_write "$gid"; log "PASS -- commented + completed"\n' > "$_ah_tw_dir/tripwire-sameline.sh"
printf '#!/bin/bash\n# G-AH tripwire: prong 2 MUST match the log line after the terminator.\npython3 - <<PYEOF\nprint(1)\nPYEOF\nlog "OK"\n' > "$_ah_tw_dir/tripwire-heredoc.sh"
if [ "${_ah_n:-0}" -gt 0 ]; then
  printf '%s\n%s\n' "$_ah_tw_dir/tripwire-sameline.sh" "$_ah_tw_dir/tripwire-heredoc.sh" >> "$_ah_list"
fi

if [ "${_ah_n:-0}" -eq 0 ]; then
  # Reached when grep is absent, or when the three roots hold no shell script at all -- which is
  # what a rebuilt Mac looks like before the repos are cloned. Silence here used to read as clean.
  if command -v grep >/dev/null 2>&1; then
    printf '  FAIL   CANNOT VERIFY: 0 shell scripts found under ~/Scripts ~/code ~/repos -- nothing was scanned\n'
    FAILS+=("G-AH CANNOT VERIFY: the sweep found 0 shell scripts under ~/Scripts, ~/code and ~/repos, so it certified nothing. Either the roots are not cloned on this machine yet, or the file selection is broken. A step that scans zero files is not a pass.")
  fi
else
_ah_tw1=0; _ah_tw2=0
while IFS= read -r _hit; do
  [ -n "$_hit" ] || continue
  case "$_hit" in "$_ah_tw_dir"/*) _ah_tw1=$((_ah_tw1+1)); continue ;; esac
  _ah_bad=$((_ah_bad+1)); _ah_notes[${#_ah_notes[@]}]="same-line: $_hit"
done <<< "$(xargs -0 grep -HnE '^[^#]*(asana_|curl |urlopen)[^;]*;[[:space:]]*log "(PASS|OK|FAIL|STALE|CARDED)' < <(tr '\n' '\0' < "$_ah_list") 2>/dev/null)"
# Any ALL-CAPS heredoc terminator, not just the literal PY (see repair 3 above).
# -H is load-bearing: xargs batches, and grep given a SINGLE file omits the filename prefix, so
# the last (often 1-file) batch would print bare line numbers and slip past the filter below.
while IFS= read -r _hit; do
  [ -n "$_hit" ] || continue
  case "$_hit" in "$_ah_tw_dir"/*) _ah_tw2=$((_ah_tw2+1)); continue ;; esac
  _ah_bad=$((_ah_bad+1)); _ah_notes[${#_ah_notes[@]}]="after-heredoc: $_hit"
done <<< "$(xargs -0 grep -Hn -A1 -E '^[A-Z][A-Z0-9_]*$' < <(tr '\n' '\0' < "$_ah_list") 2>/dev/null \
  | grep -E '^[^:]+-[0-9]+-[[:space:]]*log "' )"
# The tripwire verdict. A prong that cannot find the hit planted for it is a prong whose
# silence about the other 800 files is not evidence of anything.
if [ "$_ah_tw1" -eq 0 ] || [ "$_ah_tw2" -eq 0 ]; then
  printf '  FAIL   CANNOT VERIFY: prong tripwire(s) not detected (same-line=%s, after-heredoc=%s)\n' "$_ah_tw1" "$_ah_tw2"
  FAILS+=("G-AH CANNOT VERIFY: a prong failed to match its own planted tripwire (same-line=$_ah_tw1, after-heredoc=$_ah_tw2, both must be >=1), so that prong is not matching anything and its clean sweep of $_ah_n script(s) proves nothing. The pattern, xargs, or grep is broken -- not the estate. Reproduce: bash -x ~/Scripts/gate-selfcheck.sh 2>&1 | grep -A3 tripwire")
fi
fi
rm -rf "$_ah_tw_dir"
rm -f "$_ah_list"
if [ "$_ah_bad" -eq 0 ] && [ "${_ah_n:-0}" -gt 0 ]; then
  # The denominator states the estate count, not the scan count: the two tripwire fixtures
  # were appended to the list and must not pad the number the reader is asked to trust.
  printf '  ok     no unchecked write-then-log-success pattern in %s estate shell script(s) scanned (both prong tripwires fired: %s/%s)\n' "$_ah_n" "${_ah_tw1:-0}" "${_ah_tw2:-0}"
elif [ "$_ah_bad" -gt 0 ]; then
  printf '  WARN   %s dishonest log line(s) — a success logged on a path where the work can fail:\n' "$_ah_bad"
  printf '         %s\n' "${_ah_notes[@]}"
  WARNS+=("G-AH: $_ah_bad write-then-log hit(s) -> capture the rc (WRC=\$?) and branch the log; on failure log UNCONFIRMED and let the next firing retry. Pattern + proof: HANDOFF-GATE.md §G-AH, filer-honesty-drill.sh")
fi

# -- G-AI · no gate step vanishes with its instrument (born 2026-08-15, acmeLedger-22) -------
# The class this closes: a step written as `if [ -x "$INSTRUMENT" ]; then ... fi` with no else
# disappears ENTIRELY when the instrument is missing -- no ok, no WARN, no FAIL, no line -- and
# the gate prints its usual verdict having silently run one fewer check. G-X, G-Y and G-H#drill
# already said CANNOT VERIFY; G-AD, G-AE, G-AF and G-AG did not, and the sharpest instance was
# G-AF, whose A0 leg calls a missing hook FILE a blocker while the strictly worse state -- the
# whole hooks DIRECTORY gone -- was the one it stayed quiet for (measured with
# ESTATE_HOOKS=/nonexistent/hooks: G-AF absent from the output, gate verdict unchanged).
# All four now speak. This step is what notices the FIFTH one, whenever it is written.
# Structural on purpose: proving it behaviourally costs a full gate run per step (minutes);
# parsing costs 30ms and catches the defect at authoring time. The drill carries its own
# positive AND negative controls, so a parser that can no longer go red refuses to go green.
gate_ran "G-AI"
CV_DRILL="${CV_DRILL:-$HOME/code/darwin-mac-ops/gate-cannot-verify-drill.sh}"
if [ -x "$CV_DRILL" ]; then
  bold "=== G-AI · no gate step vanishes with its instrument (every instrument-gated step has an else) ==="
  _cv_out="$(bash "$CV_DRILL" 2>&1)"; _cv_rc=$?
  case "$_cv_rc" in
    0) printf '  ok     %s\n' "$(printf '%s\n' "$_cv_out" | grep -E '^=== drill:' | tail -1)" ;;
    1) printf '%s\n' "$_cv_out" | sed 's/^/         /'
       FAILS+=("G-AI: a gate step would VANISH SILENTLY if its instrument went missing -- add an else branch printing CANNOT VERIFY (copy the shape from G-X or G-AF). Detail: bash ~/code/darwin-mac-ops/gate-cannot-verify-drill.sh") ;;
    2) printf '%s\n' "$_cv_out" | sed 's/^/         /'
       FAILS+=("G-AI CANNOT VERIFY: the vanishing-control drill could not run or failed its own controls. Exit 2 is NOT a pass. Run: bash ~/code/darwin-mac-ops/gate-cannot-verify-drill.sh") ;;
    *) FAILS+=("G-AI: gate-cannot-verify-drill.sh exited unexpectedly ($_cv_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  # Practising what the step preaches: this step is itself instrument-gated, so it gets the
  # else it exists to require. Anything less would be the joke telling itself.
  bold "=== G-AI · no gate step vanishes with its instrument (every instrument-gated step has an else) ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- no gate step was structurally checked\n' "${CV_DRILL/#$HOME/~}"
  FAILS+=("G-AI CANNOT VERIFY: $CV_DRILL is missing or not executable, so nothing checked whether the gate's own steps can vanish. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-cannot-verify-drill.sh")
fi

# -- G-AI#skipped · the gate cannot certify a run in which a check never ran --------------
# The sibling class G-AI is structurally blind to (wealthTensor-109). G-AI asks whether a
# step vanishes when its INSTRUMENT is gone; this asks whether the verdict can still read
# PASS when a step was skipped by an UPSTREAM BRANCH. Both are "absence reads as health",
# one letter apart. The drill EXECUTES this file's own gate_verdict_is_pass rather than a
# copy of the rule, so it cannot go stale against it.
gate_ran "G-AI#skipped"
SK_DRILL="${SK_DRILL:-$HOME/code/darwin-mac-ops/gate-skipped-drill.sh}"
if [ -x "$SK_DRILL" ]; then
  _sk_out="$(bash "$SK_DRILL" 2>&1)"; _sk_rc=$?
  case "$_sk_rc" in
    0) : ;;
    1) bold "=== G-AI#skipped · a skipped check must not be certifiable as a pass ==="
       printf '%s\n' "$_sk_out" | sed 's/^/         /'
       FAILS+=("G-AI#skipped: the gate can report PASS over a check that never ran, or the skip ledger is no longer written to. Detail: bash ~/code/darwin-mac-ops/gate-skipped-drill.sh") ;;
    2) bold "=== G-AI#skipped · a skipped check must not be certifiable as a pass ==="
       printf '%s\n' "$_sk_out" | sed 's/^/         /'
       FAILS+=("G-AI#skipped CANNOT VERIFY: the skipped-check drill could not run or failed its own controls. Exit 2 is NOT a pass. Run: bash ~/code/darwin-mac-ops/gate-skipped-drill.sh") ;;
    *) FAILS+=("G-AI#skipped: gate-skipped-drill.sh exited unexpectedly ($_sk_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  # Instrument-gated, so it carries the else its own family requires.
  bold "=== G-AI#skipped · a skipped check must not be certifiable as a pass ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- the skip ledger went unproven\n' "${SK_DRILL/#$HOME/~}"
  FAILS+=("G-AI#skipped CANNOT VERIFY: $SK_DRILL is missing or not executable, so nothing proved the gate still refuses to certify a run in which a check was skipped. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-skipped-drill.sh")
fi

# -- G-AJ · a renamed object must stop teaching its old name (born 2026-08-15, stateMachineRename-1)
# Asana project 1215913700958709 was renamed Bullpen -> "State Machine" on 2026-07-10, and the
# rename was done PROPERLY: lesson banked, RENAME banner at the top of BATTERS-BOX-HYGIENE.md,
# GID unchanged so zero code broke, UNDO recorded. It rotted anyway. For FIVE WEEKS the two files
# a zero-memory session reads FIRST -- CLAUDE.md and AGENTS.md -- still opened a section with
# "## Bullpen" and taught the dead name as current. Jason found it by eye on 2026-08-15.
# This is G-L#35b's family (a value COPIED into prose rots) with a NAME instead of a gate range,
# and the estate should not have to learn it once per renamed object. Registry-driven: adding a
# rename is one row in retired-names.tsv. The rule is loose so it cannot cry wolf -- a doc may say
# the old name freely, it just may not say it WITHOUT acknowledging the rename somewhere in the
# same file (one "fka" or one banner clears it), which is why the period-correct history in
# BATTERS-BOX-HYGIENE.md and CANON-GEOGRAPHY passes untouched.
gate_ran "G-AJ"
ND_CHECK="${ND_CHECK:-$HOME/code/darwin-mac-ops/name-drift-check.sh}"
if [ -x "$ND_CHECK" ]; then
  bold "=== G-AJ · a renamed object stops teaching its old name (front doors vs retired-names.tsv) ==="
  _nd_out="$(bash "$ND_CHECK" 2>&1)"; _nd_rc=$?
  case "$_nd_rc" in
    0) printf '  ok     %s\n' "$(printf '%s\n' "$_nd_out" | grep -E '^=== name-drift:' | tail -1)" ;;
    1) printf '%s\n' "$_nd_out" | sed 's/^/         /'
       FAILS+=("G-AJ: a front door teaches a RETIRED name with no acknowledgement -- rename the prose, or add an 'fka <old>' note / RENAME banner to that file. Detail: bash ~/code/darwin-mac-ops/name-drift-check.sh") ;;
    2) printf '%s\n' "$_nd_out" | sed 's/^/         /'
       FAILS+=("G-AJ CANNOT VERIFY: the name-drift checker could not run, found no rows, lost a scoped front door, or failed its own controls. Exit 2 is NOT a pass. Run: bash ~/code/darwin-mac-ops/name-drift-check.sh") ;;
    *) FAILS+=("G-AJ: name-drift-check.sh exited unexpectedly ($_nd_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  # G-AI exists to require this else. Writing the step without one would be the first
  # violation of the rule the step immediately above it enforces.
  bold "=== G-AJ · a renamed object stops teaching its old name (front doors vs retired-names.tsv) ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- zero front doors were checked for retired names\n' "${ND_CHECK/#$HOME/~}"
  FAILS+=("G-AJ CANNOT VERIFY: $ND_CHECK is missing or not executable, so no front door was checked for retired names. Restore it: git -C ~/code/darwin-mac-ops checkout -- name-drift-check.sh")
fi

# -- G-AK · a ratification is re-read (born 2026-08-15, acmeLedger-25) -----------------
# Every exception record in this estate fails CLOSED at authoring time and not one of them
# had an expiry. -22 found controls that print nothing when unplugged; -23 controls aimed
# at the wrong set; -24 a control whose subject was an allowlist of the familiar. This is
# the next turn: the exceptions those controls grant, which nothing ever re-read. A dead
# allowlist entry suppresses nothing, so it prints nothing, so nobody learns it died --
# and it is fail-open in the FUTURE tense, pre-authorising whatever lands at that path
# next under a reason written for something else.
gate_ran "G-AK"
RAT_CENSUS="${RAT_CENSUS:-$HOME/code/darwin-mac-ops/ratification-census.sh}"
if [ -x "$RAT_CENSUS" ]; then
  _rc_out="$(bash "$RAT_CENSUS" 2>&1)"; _rc_rc=$?
  case "$_rc_rc" in
    0) : ;;  # every ratification still describes something true. Success is silent.
    1) bold "=== G-AK · every ratification still describes something true ==="
       printf '%s\n' "$_rc_out" | sed 's/^/         /'
       FAILS+=("G-AK: an exception record excuses a subject that no longer exists, OR a record shape was found that the census cannot check (it fails CLOSED on purpose). Retire the dead entry, or teach the census. Detail: bash ~/code/darwin-mac-ops/ratification-census.sh") ;;
    2) bold "=== G-AK · every ratification still describes something true ==="
       printf '%s\n' "$_rc_out" | sed 's/^/         /'
       FAILS+=("G-AK CANNOT VERIFY: a subject enumeration came back empty (zero launchd labels, zero files, zero repos), OR this box holds a subset of the estate and some entries point into repos that are not cloned here (phase 2z lists them by name -- that is a ROUTING fact, not rot: re-run on the box with the whole estate), or a delegate was missing. Either way a clean report would mean nothing. Exit 2 is NOT a pass. Run: bash ~/code/darwin-mac-ops/ratification-census.sh") ;;
    *) FAILS+=("G-AK: ratification-census.sh exited unexpectedly ($_rc_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  # G-AI requires this else, and G-AK is about exceptions that stop being true -- a step
  # about rot that could itself rot away silently would be the joke telling itself.
  bold "=== G-AK · every ratification still describes something true ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- ZERO exception records were re-read\n' "${RAT_CENSUS/#$HOME/~}"
  FAILS+=("G-AK CANNOT VERIFY: $RAT_CENSUS is missing or not executable, so not one allowlist entry, baseline row or inline ratification was checked against reality. Restore it: git -C ~/code/darwin-mac-ops checkout -- ratification-census.sh")
fi

# -- G-AK#drill · the census can still go red (run its controls, do not trust them) -----
gate_ran "G-AK#drill"
RAT_DRILL="${RAT_DRILL:-$HOME/code/darwin-mac-ops/ratification-census-drill.sh}"
if [ -x "$RAT_DRILL" ]; then
  _rd_out="$(bash "$RAT_DRILL" 2>&1)"; _rd_rc=$?
  case "$_rd_rc" in
    0) : ;;
    *) bold "=== G-AK#drill · the ratification census can still go red ==="
       printf '%s\n' "$_rd_out" | sed 's/^/         /'
       FAILS+=("G-AK#drill: the ratification census failed its own controls ($_rd_rc) -- a census that can no longer report a stale entry is decorative, and a decorative control is indistinguishable from a passing one. Run: bash ~/code/darwin-mac-ops/ratification-census-drill.sh") ;;
  esac
else
  bold "=== G-AK#drill · the ratification census can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- the census went unproven this run\n' "${RAT_DRILL/#$HOME/~}"
  FAILS+=("G-AK#drill CANNOT VERIFY: $RAT_DRILL is missing or not executable, so nothing proved the census can still go red. Restore it: git -C ~/code/darwin-mac-ops checkout -- ratification-census-drill.sh")
fi


# -- G-AL · the session knew what DONE looks like (born 2026-08-15, acmeLedger-25b) -----
# Jason's ruling, in session: "if we all agree on what done looks like it's much harder for
# a session to wander off the reservation, since it knows up front what piece it's working
# on in the final puzzle."
#
# It was earned by measurement, not theory. braatzio-plan's ARCHITECTURE.md has been RATIFIED
# since 2026-08-14 with REQ-1..10 binding and a Layer 0-3 build order. Handoffs acmeLedger-07
# through -20 all cite it. Handoffs -21 through -25 cite NOTHING -- five consecutive sessions
# worked without opening the document that defines done, and the thread drifted off the ladder
# into estate control-hardening (real work, and REQ-5 covers it, but it is not a layer).
# Nobody noticed for five sessions. Meanwhile L0a's done-when -- "blast-radius rows 1-4 have
# passing tests" -- was marked "carried to acmeLedger-07" and was still carried EIGHTEEN
# sessions later, with zero implementation files for the coax spine anywhere in the repo.
#
# The estate had ~39 gate steps auditing whether DOCUMENTS were current and not one asking
# whether the WORK was aimed at the project's own stated finish line. Same family as G-AE and
# G-AK: the instrument was fine, nobody had pointed it at the subject.
#
# So: charter-read.sh prints the board at student-in and stamps the session ledger with the
# criteria file's SHA. This checks the stamp. The SHA matters -- reading a charter that has
# since been amended does not count, because you read a different document than the one now
# in force.
# -- G-AL#tag · the wrap order must not blind this check (smDrainHandoff-13, SM 1217805451663111) --
# G-AL resolves "which project is this session?" from $SESSION_STATE/current below. That made it
# silently killable from OUTSIDE this file: `session-out --record pass` deleted the pointer and
# then printed "Now walk the gate: session-out", so on the wrap order session-out itself documents,
# G-AL warned CANNOT VERIFY and G-AL#board was SKIPPED -- every local wrap, for a month. Cloud runs
# set GATE_ROSTER_WHO and never saw it, which is exactly why nobody did.
# The fix lives in ~/Scripts/session-out (darwin-scripts). This is the control that keeps it fixed:
# a check whose subject lives in another repo is one `git pull` away from being a note again.
gate_ran "G-AL#tag"
_SOD="$HOME/Scripts/session-out-tag-drill.sh"
if [ -x "$_SOD" ]; then
  bold "=== G-AL#tag · the wrap order preserves the session tag (offline drill) ==="
  _SOD_OUT="$("$_SOD" 2>&1)"; _SOD_RC=$?
  printf '%s\n' "$_SOD_OUT" | tail -2
  case "$_SOD_RC" in
    0) : ;;
    *) FAILS+=("G-AL#tag: the tag-lifecycle control FAILED -- something in the wrap path destroys or staleifies \$SESSION_STATE/current again, which mutes G-AL and G-AL#board without either of them going red. That is a check being switched off, not a check failing. Run: bash $_SOD --verbose") ;;
  esac
else
  WARNS+=("G-AL#tag: $_SOD missing or not executable -- nothing proves the wrap order still leaves G-AL able to identify this session, and the failure mode is SILENCE, not a red light")
fi

gate_ran "G-AL"
CHARTER_READ="${CHARTER_READ:-$HOME/Scripts/charter-read.sh}"
CHARTER_REG="${PROJECT_CHARTERS:-$HOME/code/darwin-mac-ops/project-charters.tsv}"
if [ -x "$CHARTER_READ" ] && [ -f "$CHARTER_REG" ]; then
  # WHO IS ASKING? $SESSION_STATE/current is a single global file, so with parallel sessions
  # (Jason runs 2-3) it names whoever ran session-in last, not the session running this gate.
  # Prefer an explicit per-session identity; fall back to the shared file unchanged.
  #   CHARTER_SLUG=...            explicit override, wins
  #   GATE_ROSTER_WHO=big-foo-52  the roster identity already set on every cloud call
  #   $SESSION_STATE/current      the original behaviour, for a solo session
  _ch_tag="${CHARTER_SLUG:-}"
  if [ -z "$_ch_tag" ] && [ -n "${GATE_ROSTER_WHO:-}" ]; then
    # No tier-stripping here any more. This line used to carry its own
    # `orchestrator|big|mid|fast|cloud` alternation, which had no `opus` in it -- so every
    # Opus session that ran this gate warned "no charter registered", while session-in had
    # resolved the same project without complaint. charter-read.sh --resolve now owns the
    # whole question, tier prefixes included, and the charter drill covers it.
    _ch_tag="$GATE_ROSTER_WHO"
  fi
  #   ...and if we DO fall back to the shared file, check that it is still warm.
  # STALENESS GUARD (born 2026-08-16, ctxband-01). $SESSION_STATE/current is cleared only by
  # `session-out --abandon` (smDrainHandoff-13: --record used to clear it too, which muted this
  # whole check on the documented wrap order -- see G-AL#drill above), so in the normal case
  # a session that skipped session-in silently inherits whoever ran it last. G-AL then
  # reports a CONFIDENT FAIL about a STRANGER'S project -- "the definition of done was
  # amended after you read it, you have been working toward a finish line that moved" --
  # for a charter this session never opened. That is worse than silence: it burns a fresh
  # Opus's context chasing a drift that belongs to someone else, and it trains sessions to
  # wave G-AL through. Measured 2026-08-16: current pointed at acme-ledger-25b, 22h cold.
  # A ledger not written in 12h is not this session's. Refuse it -- an honest CANNOT VERIFY
  # beats a precise lie. Drilled BOTH directions at author time: cold pointer -> CANNOT
  # VERIFY, freshly-minted pointer -> used normally.
  _ch_stale=""
  if [ -z "$_ch_tag" ]; then
    _ch_cur="$(cat "$SESSION_STATE/current" 2>/dev/null || true)"
    if [ -n "$_ch_cur" ]; then
      _ch_log="$SESSION_STATE/$_ch_cur.log"
      if [ -f "$_ch_log" ] && [ -z "$(find "$_ch_log" -mmin -720 2>/dev/null)" ]; then
        _ch_stale="$_ch_cur"
      else
        _ch_tag="$_ch_cur"
      fi
    fi
  fi
  _ch_key="$(printf '%s' "$_ch_tag" | sed -E 's/-[0-9]+[a-z]?$//' | tr '[:upper:]' '[:lower:]' | tr -cd '[:alnum:]')"
  if [ -z "$_ch_tag" ] && gate_charter_is_na ""; then
    # UNCHARTERED BY DESIGN. A scheduled/confirmation run has no project key and no charter to
    # read, so there is no finish line to have drifted from. Say N/A out loud and skip the board
    # check with an EXPLICIT else -- not via gate_skipped, because "never ran" is what SKIPPED
    # means and this check has no subject to run against.
    bold "=== G-AL · the session knew what DONE looks like ==="
    gate_na "G-AL" "unchartered by design ($(gate_charter_na_why)) -- this session is not a chartered project, so there is no definition of done to have read"
    gate_na "G-AL#board" "no charter, so no generated DONE board exists to be stale"
  elif [ -z "$_ch_tag" ]; then
    bold "=== G-AL · the session knew what DONE looks like ==="
    printf '  WARN   CANNOT VERIFY: no current session tag, so no project charter was checked\n'
    if [ -n "$_ch_stale" ]; then
      WARNS+=("G-AL CANNOT VERIFY: $SESSION_STATE/current still points at '$_ch_stale', whose ledger has not been written in over 12h -- that is a PREVIOUS session's pointer, not this one's, so G-AL refused to grade this session against that project's charter (it would have reported a stranger's moved finish line as yours). Open your own: ~/Scripts/session-in <slug>")
    else
      WARNS+=("G-AL CANNOT VERIFY: $SESSION_STATE/current is empty or missing, so nothing could tell which project this session belongs to, let alone whether it read that project's definition of done. Open one: ~/Scripts/session-in <slug>")
    fi
    # THIS is the line whose absence let -108 hand off green. G-AL#board lives inside the
    # branch we are NOT taking, so it is about to be skipped in silence unless we say so.
    gate_skipped "G-AL#board" "G-AL could not identify this session, and the board staleness check runs inside G-AL. Re-run as: GATE_ROSTER_WHO=<tier>-<project>-<n> ~/Scripts/gate-selfcheck.sh"
  else
    # ONE matcher, not two. This block used to carry a second copy of charter-read.sh's row
    # loop -- and the copies drifted twice: charter-read gained PREFIX matching for voice-box
    # (2026-08-16) which this never got, and this carried a tier-strip list missing `opus`.
    # Both bugs were invisible because gate-charter-drill.sh exercises charter-read.sh only.
    # So G-AL now ASKS charter-read, and the drill's controls cover both by construction.
    _ch_row=""
    if _ch_res="$(PROJECT_CHARTERS="$CHARTER_REG" "$CHARTER_READ" --resolve "$_ch_tag" 2>/dev/null)"; then
      _ch_row="$(printf '%s' "$_ch_res"  | cut -f1)"
      _ch_crit="$(eval printf '%s' "$(printf '%s' "$_ch_res" | cut -f3)")"
      _ch_brief="$(eval echo "$(printf '%s' "$_ch_res" | cut -f4)")"
    fi
    if gate_charter_is_na "$_ch_row"; then
      # Same N/A as above, for the honest-tag case: `GATE_ROSTER_WHO=cloud-atxFanoutConfirm`
      # names a real session that is not a project. Unreachable for anything charter-read can
      # resolve, so a chartered project that exports GATE_UNCHARTERED is still graded and can
      # still FAIL -- drilled in gate-charter-drill.sh.
      bold "=== G-AL · the session knew what DONE looks like ==="
      gate_na "G-AL" "unchartered by design ($(gate_charter_na_why)) -- '$_ch_key' is not a registered charter key and is not meant to be"
      gate_na "G-AL#board" "no charter, so no generated DONE board exists to be stale"
    elif [ -z "$_ch_row" ] && _ch_smallf="$(gate_small_dod "$_ch_tag")"; then
      # `session-in --small '<DoD>'` stamped a definition of done at the door and promised "the wrap reads
      # it". Nothing here did, so every small fix wrapped RED for a board it cannot have (2026-12-21).
      bold "=== G-AL · the session knew what DONE looks like ==="
      printf '  ok     small fix, DoD stamped at the door: %s\n' "$(sed -n 's/^SMALL-DOD [^ ]* //p' "$_ch_smallf" | head -1)"
      gate_na "G-AL#board" "a small fix has one sentence of DoD, not a generated board"
    elif [ -z "$_ch_row" ]; then
      # NOT silence. A multi-session project with no written definition of done is the very
      # condition this step exists to surface -- it is how -21..-25 happened.
      bold "=== G-AL · the session knew what DONE looks like ==="
      printf '  warn   no charter registered for project %s\n' "$_ch_key"
      # A session that invents its own project key lands here, and the old message sent it off
      # to WRITE a charter for a project that already has one under its real name. psRetireWatch-1
      # (2026-08-31) joined the roster as big_worker-psRetireWatch -- its session id -- when the
      # project key was paintsSticks, and the gate failed on a project that was fully chartered.
      # Fuzzy-matching would not have helped (the two strings share nothing), so show the answer:
      # the convention, and every key that actually exists. One glance instead of one FAIL.
      printf '         GATE_ROSTER_WHO must be <tier>-<projectKey>-<n>, and <projectKey> must be a\n'
      printf '         key below -- NOT this session id. Inventing one fails a chartered project.\n'
      printf '         REGISTERED CHARTER KEYS: '
      awk -F'\t' '!/^#/ && NF>1 && $1!="" {printf "%s ", $1}' "$CHARTER_REG" 2>/dev/null
      printf '\n'
      WARNS+=("G-AL: project '$_ch_key' has no row in ${CHARTER_REG/#$HOME/~}, so nobody has written down what DONE looks like for it. Multi-session projects drift without one -- acmeLedger lost five sessions to exactly this. Write the criteria and register them.")
      gate_skipped "G-AL#board" "project '$_ch_key' has no charter row, so nothing named a criteria ledger to check for staleness. Register it in ${CHARTER_REG/#$HOME/~}"
    elif [ ! -f "$_ch_crit" ]; then
      bold "=== G-AL · the session knew what DONE looks like ==="
      printf '  FAIL   CANNOT VERIFY: %s criteria file %s is missing\n' "$_ch_row" "${_ch_crit/#$HOME/~}"
      FAILS+=("G-AL CANNOT VERIFY: $_ch_row's criteria file $_ch_crit is missing, so this session could not have read a definition of done and nothing can reconstruct one. A project whose finish line has vanished is in a worse state than one that never had it.")
      gate_skipped "G-AL#board" "$_ch_row's criteria file is gone, so the board could not be regenerated to compare against. Restore $_ch_crit first"
    else
      _ch_sha="$(shasum -a 256 "$_ch_crit" | cut -c1-12)"
      _ch_log="$SESSION_STATE/$_ch_tag.log"
      # A session has TWO names: the SLUG it opened with (`session-in acme-ledger-26`, which
      # keys the ledger) and the ROSTER IDENTITY it works under (`opus-acmeLedger-26`, which
      # keys this gate). Same session, two names. Looking only under the roster identity made
      # G-AL FAIL a session that had read its charter ten seconds after boot -- a confident
      # accusation about a thing that did happen. So: the exact ledger first, then any WARM
      # ledger (<12h) carrying a stamp for THIS project, and NAME the file when it is not the
      # expected one -- a stamp borrowed from a genuine sibling should be visible, not silent.
      _ch_hitfile=""; _ch_anyfile=""; _ch_borrowed=0
      # THE WRITE PATH NORMALISES THE TIER PREFIX AND THIS READ PATH DID NOT, so every cloud
      # session that followed its handoff's `GATE_ROSTER_WHO=<tier>-<slug>` instruction missed
      # its OWN stamp. charter-read.sh writes `$SESSION_STATE/wealthTensor-101.log`; this gate
      # is handed `big-wealthTensor-101` and looked for `big-wealthTensor-101.log`, which never
      # exists. The exact-file grep missed, the `elif` fired on the absent file, and the warm
      # scan below graded the session against whichever sibling `find` returned first -- then
      # printed `ok` while NAMING that stranger's file, which reads as the borrow being
      # deliberate. Found at wealthTensor-101, where the borrowed stamp was the session's own
      # predecessor (-100) and G-AL had been vacuous for every tier-prefixed session before it.
      # Fix: try the tier-stripped ledger name BEFORE the blind scan. Deliberately not a list
      # of known tiers -- that list is exactly what drifted here once already (it had no
      # `opus`), so this strips ONE leading `<word>-` and lets the file's existence decide.
      _ch_cands=("$_ch_log")
      case "$_ch_tag" in
        *-*) _ch_cands+=("$SESSION_STATE/${_ch_tag#*-}.log") ;;
      esac
      # ...AND THE MINTED TAG IS A THIRD NAME (smBacklog-27, 2026-09-25). The roster identity's
      # `-27` is the SESSION number; the ledger's `-9` is the corroboration mint (session-in
      # mints `<slug>-<n>` past a RESOLVED line). They agreed only by coincidence until a
      # project outlived its own numbering: big_worker-smBacklog-27 normalises to smbacklog27,
      # the ledger is smbacklog-9, both targeted lookups above missed, and the warm scan graded
      # the session against smbacklog-7 -- a BORROWED verdict for a session whose own stamp was
      # sitting in its own ledger. `session-out --record` itself prints "current still names
      # <tag>, so G-AL can identify you", so honour that: a WARM current is a name this session
      # answers to. Cold (>12h) is the stranger the staleness guard above already refuses.
      _ch_curtag="$(cat "$SESSION_STATE/current" 2>/dev/null || true)"
      if [ -n "$_ch_curtag" ] && [ -n "$(find "$SESSION_STATE/$_ch_curtag.log" -mmin -720 2>/dev/null)" ]; then
        _ch_cands+=("$SESSION_STATE/$_ch_curtag.log")
      fi
      # ...AND THE TWO NAMES DIFFER BY MORE THAN THE TIER PREFIX (acmeLedger-38, 2026-08-24).
      # The ledger is keyed by the SLUG passed to session-in -- `acme-ledger-38`, kebab-case --
      # and this gate is handed the ROSTER identity `opus-acmeLedger-38`, camelCase. Stripping
      # the tier yields `acmeLedger-38`, which is not `acme-ledger-38`, so BOTH candidates
      # above miss and the warm scan below grades the session against whichever sibling `find`
      # returns first. At acmeLedger-38 that was its own PREDECESSOR's ledger, and G-AL printed
      # `ok` -- a session graded on the previous session's evidence, which is the exact
      # false-green the wealthTensor-101 fix was written to kill, one transformation further in.
      # Fix in the same spirit: also try the ledger whose name NORMALISES to the same key
      # (lowercased, non-alphanumerics removed) -- the transformation _ch_key already uses a
      # few lines up. Deliberately NOT a list of known casings: that shape has now drifted
      # twice here. A targeted lookup by key, never a blind scan; the exact names above still
      # win, because they are tried first.
      _ch_norm() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -cd '[:alnum:]'; }
      _ch_k1="$(_ch_norm "$_ch_tag")"
      _ch_k2="$(_ch_norm "${_ch_tag#*-}")"
      while IFS= read -r _f; do
        [ -n "$_f" ] || continue
        _ch_b="$(_ch_norm "$(basename "$_f" .log)")"
        if [ "$_ch_b" = "$_ch_k1" ] || [ "$_ch_b" = "$_ch_k2" ]; then _ch_cands+=("$_f"); fi
      done < <(find "$SESSION_STATE" -maxdepth 1 -name '*.log' 2>/dev/null | sort)
      for _f in "${_ch_cands[@]}"; do
        if grep -q "^CHARTER $_ch_row $_ch_sha " "$_f" 2>/dev/null; then
          _ch_hitfile="$_f"; _ch_log="$_f"; break
        fi
      done
      if [ -n "$_ch_hitfile" ]; then
        :
      elif ! grep -q "^CHARTER $_ch_row " "$_ch_log" 2>/dev/null; then
        while IFS= read -r _f; do
          [ -n "$_f" ] || continue
          # a hit HERE is a hit on somebody else's ledger -- the targeted lookups above have
          # already tried every name this session answers to. Flag it; the verdict is
          # produced by gate_charter_stamp_line and drilled by name.
          if grep -q "^CHARTER $_ch_row $_ch_sha " "$_f" 2>/dev/null; then _ch_hitfile="$_f"; _ch_borrowed=1; break; fi
          # ...and remember a stamp at ANY version, so the stale-version branch below can
          # fire. Without this, a session that DID read the charter and then amended it gets
          # accused of never having read it -- the wrong finding, and the wrong remedy.
          [ -z "$_ch_anyfile" ] && grep -q "^CHARTER $_ch_row " "$_f" 2>/dev/null && _ch_anyfile="$_f"
        done < <(find "$SESSION_STATE" -name '*.log' -mmin -720 2>/dev/null)
      fi
      if [ -n "$_ch_hitfile" ]; then
        _ch_verdict="$(gate_charter_stamp_line "$_ch_borrowed" "$(basename "$_ch_hitfile")" "$_ch_tag" "$_ch_row")"
        case "$_ch_verdict" in
          WARN\|*)
            bold "=== G-AL · the session knew what DONE looks like ==="
            printf '  WARN   charter stamp BORROWED from %s -- not this session'"'"'s own\n' "$(basename "$_ch_hitfile")"
            WARNS+=("${_ch_verdict#WARN|}") ;;
        esac
        : ;  # read the charter in force. Success is otherwise silent.
      elif grep -q "^CHARTER $_ch_row " "$_ch_log" 2>/dev/null || [ -n "$_ch_anyfile" ]; then
        bold "=== G-AL · the session knew what DONE looks like ==="
        printf '  FAIL   charter was read, but at a DIFFERENT version than the one now in force (%s)\n' "$_ch_sha"
        FAILS+=("G-AL: this session stamped a charter read for '$_ch_row' at a different SHA than $_ch_crit carries now ($_ch_sha) -- the definition of done was amended after you read it, so you have been working toward a finish line that moved. Re-read it: ~/Scripts/charter-read.sh $_ch_tag")
      else
        bold "=== G-AL · the session knew what DONE looks like ==="
        printf '  FAIL   %s never read its charter this session\n' "$_ch_tag"
        FAILS+=("G-AL: session '$_ch_tag' belongs to project '$_ch_row' but never read its definition of done, so it cannot say which piece of the finished puzzle it built. Read it (it takes ten seconds): ~/Scripts/charter-read.sh $_ch_tag")
      fi
      # And the board itself must not be stale: a lane that closed -- or RE-OPENED -- since
      # the last commit means the doc in the repo describes a world that moved on.
      _ch_gen="$(dirname "$_ch_crit")/tools/gen-done.py"
      if [ -f "$_ch_gen" ]; then
        _ch_out="$(/usr/bin/python3 "$_ch_gen" --check 2>&1)"; _ch_rc=$?
        case "$_ch_rc" in
          0) : ;;
          1) bold "=== G-AL#board · the generated DONE board is stale ==="
             printf '%s\n' "$_ch_out" | sed 's/^/         /'
             FAILS+=("G-AL#board: a lane changed status since DONE.md was generated -- the committed board describes a world that moved on. Regenerate and commit: python3 ${_ch_gen/#$HOME/~}") ;;
          *) bold "=== G-AL#board · the generated DONE board is stale ==="
             printf '%s\n' "$_ch_out" | sed 's/^/         /'
             FAILS+=("G-AL#board CANNOT VERIFY: the board generator exited $_ch_rc (missing or empty criteria). An empty board must never read as a finished project. Run: python3 ${_ch_gen/#$HOME/~}") ;;
        esac
      elif printf '%s' "${_ch_brief:-}" | grep -q 'board\.py'; then
        # THE SHARED ENGINE. board.py generates docs/CHECKLIST.md for every project that did
        # not write its own generator, and it has the same --check contract: 0 fresh, 1 stale,
        # 2 empty criteria. The per-project gen-done.py being absent is how the generic path
        # LOOKS, not evidence of a hand-maintained board.
        _ch_bcheck="$(printf '%s' "$_ch_brief" | sed 's/--brief/--check/')"
        # THE TIMEOUT IS PART OF THE INVOCATION, HERE TOO (wealthTensor-97).
        # board.py runs every `cmd:` criterion under BOARD_CHECK_TIMEOUT, default 25s.
        # `-96` measured a real project whose criterion takes 16s idle -- a 1.6x margin --
        # and watched a CLOSED lane come back CANNOT VERIFY purely from concurrent load. It
        # repaired the REGENERATOR (regen-board.sh exports 300) and the gate's own check was
        # left on the default, which is the worse half: the gate runs at WRAP, when this
        # file's own recommended workflow has long builds backgrounded, and a false red in
        # committed state is how a guard gets switched off. Scoped to the subshell so a
        # caller's explicit value still wins.
        # TWIN RULE (fable-freshCanary-10, 2026-09-12): the `cmd:` rows of a board measure STATE — evidence trees,
        # launchd jobs, receipts — and that state lives on the board host, not on a twin. Measured on feynman the
        # committed 6bnCanary board read STALE (25/35) while the same --check ON darwin read "matches measured
        # reality" (31/35); a regenerate-and-commit from the twin would have shipped a lie. So on a twin the
        # check runs ON the board host over ssh (its own $HOME, its own checkout, pulled first); an unreachable
        # host is CANNOT VERIFY, never a pass and never a red for the wrong box. GATE_BOARD_LOCAL=1 keeps it local.
        _ch_bh="$(cat "$HOME/.config/pitching-machine/board-host" 2>/dev/null | tr -d '[:space:]')"
        if [ -n "$_ch_bh" ] && [ "$_ch_bh" != "$(hostname -s)" ] && [ "${GATE_BOARD_LOCAL:-0}" != "1" ]; then
          _ch_remote="$(printf '%s' "$_ch_bcheck" | sed "s#$HOME#\$HOME#g")"
          _ch_out="$(ssh -o BatchMode=yes -o ConnectTimeout=10 "$_ch_bh" "export PATH=/opt/homebrew/bin:/usr/local/bin:\$PATH BOARD_CHECK_TIMEOUT=${BOARD_CHECK_TIMEOUT:-300}; _r=\$(printf '%s' \"$_ch_remote\" | sed -n 's/.*--criteria *\\([^ ]*\\)\\/docs\\/.*/\\1/p'); [ -n \"\$_r\" ] && git -C \"\$_r\" pull -q --ff-only >/dev/null 2>&1; $_ch_remote" 2>&1)"; _ch_rc=$?
          case "$_ch_rc" in
            255) bold "=== G-AL#board · the generated board (measured on the board host) ==="
                 printf '  ?      board host %s unreachable over ssh -- CANNOT VERIFY the board from this twin\n' "$_ch_bh"
                 WARNS+=("G-AL#board CANNOT VERIFY: board host '$_ch_bh' unreachable; the board's cmd: rows live there. Re-run when it answers, or GATE_BOARD_LOCAL=1 to measure this box (usually wrong).")
                 _ch_rc=0 ;;
            0)   printf '  ok     G-AL#board: board measured ON the board host %s (this box is a twin)\n' "$_ch_bh" ;;
          esac
        else
          _ch_out="$(export BOARD_CHECK_TIMEOUT="${BOARD_CHECK_TIMEOUT:-300}"; eval "$_ch_bcheck" 2>&1)"; _ch_rc=$?
        fi
        case "$_ch_rc" in
          0) : ;;
          1) bold "=== G-AL#board · the generated board is stale ==="
             printf '%s\n' "$_ch_out" | sed 's/^/         /'
             # The fix command is the brief MINUS --brief: with neither flag board.py WRITES
             # the full file, which is what --check compares against. Quoting the --brief
             # command here sent a CEO through three stale->regenerate->stale loops
             # (ceoDesk-6, 2026-08-27): --brief prints a slice, --check wants the body.
             _ch_regen="${_ch_brief/ --brief/}"
             # ...and the SAME timeout the check above used (deskTenancy-01, 2026-09-02): a bare regen
             # runs board.py at its 25 s default, so a criterion that takes 32 s (L0's tenancy drill)
             # flips to CANNOT VERIFY in the regenerated file, which the 300 s check then calls stale
             # again. Different timeouts = the --brief loop with a new hat.
             # ...and do not staple a SECOND copy of that assignment on. _ch_regen is derived
             # from the check command, which already carries it, so the printed remedy read
             # "BOARD_CHECK_TIMEOUT=300 BOARD_CHECK_TIMEOUT=300 python3 ...". Harmless to
             # bash and corrosive to a human: a remedy line is copy-pasted, and one that
             # looks like a typo is one a tired session decides not to trust. (feynmanSync-07)
             case "$_ch_regen" in
               *BOARD_CHECK_TIMEOUT=*) _ch_pfx="" ;;
               *)                      _ch_pfx="BOARD_CHECK_TIMEOUT=300 " ;;
             esac
             FAILS+=("G-AL#board: a lane changed status since the board was generated -- the committed board describes a world that moved on. Regenerate and commit: ${_ch_pfx}${_ch_regen/#$HOME/~}") ;;
          *) bold "=== G-AL#board · the generated board could not be checked ==="
             printf '%s\n' "$_ch_out" | sed 's/^/         /'
             FAILS+=("G-AL#board CANNOT VERIFY: the shared board engine exited $_ch_rc (missing or empty criteria). An empty board must never read as a finished project. Run: ${_ch_bcheck/#$HOME/~}") ;;
        esac
      else
        FAILS+=("G-AL#board CANNOT VERIFY: neither $_ch_gen nor a board.py brief command in the charter registry -- so the board is a hand-maintained state doc, which ARCHITECTURE.md §12 forbids precisely because it rots with a straight face.")
      fi
      # -- G-AL#done · a FINISHED charter is not a licence to keep working (luxuryDesk-18, 2026-09-02) --
      # luxuryDesk's board closed 21/21 at session -01. Seventeen sessions then read that finished
      # charter, stamped it, and passed G-AL -- the gate checked "did you read the finish line"
      # and never "is the finish line already behind you". The mirror of acmeLedger-21..-25.
      # ONE verdict, ONE helper: ~/Scripts/architect-audit (the architect bat's step 0 runs the
      # same thing). Reads the COMMITTED checklist (--board-from), so no second board run at
      # wrap and no recursion through a criterion that calls the audit. WARN, never FAIL:
      # paperwork is not code, and the remedy (abridge close / a successor charter) is a ruling.
      _aa="$HOME/Scripts/architect-audit"
      _aa_board="$(dirname "$_ch_crit")/CHECKLIST-${_ch_row}.md"
      [ -f "$_aa_board" ] || _aa_board="$(dirname "$_ch_crit")/CHECKLIST.md"
      if [ -x "$_aa" ] && [ -f "$_aa_board" ]; then
        # ...and the WARN has a CLOCK on it (SM 1218110267393649, force-function hook 3 of 3).
        # A warning that never hardens is a warning nobody acts on: luxuryDesk ran seventeen
        # sessions and braatzLedgerParity a whole day with no abridge row, every one of them
        # reading this same amber line and deciding it could wait. --blocker-at 2 (the default)
        # returns rc 3 once a SECOND session has stamped the charter with still no ledger row
        # or no initial estimate. Session one is a project being born and must never block;
        # session two is a project that has been worked on without ever being measured, and the
        # estimate corpus cannot recover that after the fact. UNCHARTERED, DONE-BUT-OPEN and
        # CANNOT VERIFY still WARN -- only the missing-receipt family escalates.
        # Set AUDIT_BLOCKER_AT=0 to stand it down; that is a ruling, so say it out loud.
        _aa_out="$(AUDIT_BLOCKER_AT="${AUDIT_BLOCKER_AT:-2}" /usr/bin/python3 "$_aa" "$_ch_row" --gate --board-from "$_aa_board" 2>&1)"; _aa_rc=$?
        case "$_aa_rc" in
          0) : ;;
          1) bold "=== G-AL#done · the charter's paperwork has a finding ==="
             printf '  WARN   %s\n' "$_aa_out"
             WARNS+=("$_aa_out  (architect-audit ${_ch_row} for the table; the architect bat is the remedy checklist)") ;;
          3) bold "=== G-AL#done · a project that has been WORKED ON but never MEASURED ==="
             printf '  FAIL   %s\n' "$_aa_out"
             FAILS+=("$_aa_out  (a project cannot EXIST without its ledger row: this is session n>=${AUDIT_BLOCKER_AT:-2} with no abridge receipt. Remedy is the project-init in the line above, or AUDIT_BLOCKER_AT=0 with a reason you are willing to write down.)") ;;
          *) WARNS+=("G-AL#done CANNOT VERIFY: architect-audit exited $_aa_rc -- $_aa_out") ;;
        esac
      elif [ ! -x "$_aa" ]; then
        WARNS+=("G-AL#done CANNOT VERIFY: ~/Scripts/architect-audit missing or not executable")
      else
        WARNS+=("G-AL#done CANNOT VERIFY: no committed checklist next to $_ch_crit (looked for CHECKLIST-${_ch_row}.md and CHECKLIST.md) -- regenerate the board, then the audit can read it")
      fi
    fi
  fi
else
  bold "=== G-AL · the session knew what DONE looks like ==="
  printf '  FAIL   CANNOT VERIFY: %s or %s missing -- no project charter was checked\n' \
     "${CHARTER_READ/#$HOME/~}" "${CHARTER_REG/#$HOME/~}"
  FAILS+=("G-AL CANNOT VERIFY: $CHARTER_READ or $CHARTER_REG is missing, so NO project on this machine was asked whether its session knew what done looks like. Restore: git -C ~/code/darwin-mac-ops checkout -- project-charters.tsv; git -C ~/Scripts checkout -- charter-read.sh")
  gate_skipped "G-AL#board" "the charter resolver or registry is missing, so no project's board was checked for staleness on this machine at all"
fi

# -- G-AL#registry · a criteria ledger nobody registered is a ledger nobody reads --------
# wealthTensor-109, AAR green-suite-hid-two-ship-blockers action A3.
#
# G-AL#board above reads the board of THIS session's project, resolved through
# project-charters.tsv. A project with no row there gets a WARN from G-AL and nothing else:
# G-AL#board never runs for it, so its board's freshness is never anybody's business. That
# is a per-session check with an estate-shaped hole, and the hole is invisible from inside
# any single session -- you only see it by enumerating the ledgers and asking which ones
# resolve.
#
# MEASURED the day this was wired: six ledgers, five registered. The sixth was
# paints-and-sticks-web -- a live storefront whose own sessions had just written G-AM and
# G-AN into this gate -- and regenerating its unwatched board found FIVE criteria flipped
# MET -> UNMET behind a committed board still reporting CLOSED.
gate_ran "G-AL#registry"
CLC="${CLC:-$HOME/code/darwin-mac-ops/criteria-ledger-census.sh}"
if [ -x "$CLC" ]; then
  _clc_out="$(bash "$CLC" 2>&1)"; _clc_rc=$?
  case "$_clc_rc" in
    0) : ;;
    1) bold "=== G-AL#registry · every criteria ledger is read by something ==="
       printf '%s\n' "$_clc_out" | sed 's/^/         /'
       FAILS+=("G-AL#registry: a project on this machine carries a done-criteria ledger with no row in project-charters.tsv, so G-AL#board never reads it and its board can rot unwatched. Detail: bash ~/code/darwin-mac-ops/criteria-ledger-census.sh") ;;
    2) bold "=== G-AL#registry · every criteria ledger is read by something ==="
       printf '%s\n' "$_clc_out" | sed 's/^/         /'
       FAILS+=("G-AL#registry CANNOT VERIFY: the criteria-ledger census could not enumerate (no registry, or ZERO ledgers found -- a broken finder, not an empty estate). Exit 2 is NOT a pass. Run: bash ~/code/darwin-mac-ops/criteria-ledger-census.sh") ;;
    *) FAILS+=("G-AL#registry: criteria-ledger-census.sh exited unexpectedly ($_clc_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  bold "=== G-AL#registry · every criteria ledger is read by something ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- no ledger was checked for a reader\n' "${CLC/#$HOME/~}"
  FAILS+=("G-AL#registry CANNOT VERIFY: $CLC is missing or not executable, so nothing checked whether every criteria ledger on this machine resolves to a charter row. Restore it: git -C ~/code/darwin-mac-ops checkout -- criteria-ledger-census.sh")
fi

# -- G-AL#census · REGISTERED IS NOT MEASURED (smDrainHandoff-17, SM 1217904193313336) --
# G-AL#board grades ONE board: the one belonging to whichever project this session is. It
# resolves that subject through project-charters.tsv, and a check that resolves its subject
# through a registry can only ever grade the row it landed on. Nineteen projects are
# registered; on any given wrap eighteen of them are green by OMISSION -- not passing, not
# failing, never asked. And the project whose sessions have stopped happening is exactly the
# one whose board nobody will ever check again.
#
# G-AL#registry above asks the neighbouring question -- which criteria ledger has no ROW.
# This asks the one after it: which ROW has no READER. Both holes are invisible from inside
# a session; you only see them by enumerating the registry from outside.
#
# MEASURED BEFORE IT WAS WIRED, and the measurement killed the cheap version. A git
# commit-date proxy (board committed before its criteria => stale) costs nothing and
# reported all nineteen rows GREEN. Running the real board engine on the first three found
# voiceBox, mcpMirror AND wealthTensor STALE in the same minute -- a board rots because a
# `cmd:` criterion changed status OUT IN THE WORLD, and nothing in git history moves when
# that happens. The cheap axis is not a weaker version of the real one; it is
# indistinguishable from health.
#
# SO IT ROTATES, AND THE ROTATION IS THE COMPROMISE, NAMED. A full pass is ~19 board runs at
# 3-11 s each -- minutes, at wrap, which is how a control gets switched off (smDrainHandoff-15
# left G-E's PAN sweep unwired for exactly this cost and said so out loud). --rotate 1 pays
# ONE board run per wrap and covers the registry over the next twenty. Weaker than "measured
# every run"; enormously stronger than "never measured at all".
#
# WARN, NEVER FAIL -- and this is the line to think twice about before changing. The stale
# board belongs to SOMEBODY ELSE'S project. Failing this session's gate for it makes every
# wrap on this machine red for rot the session cannot fix, and an always-red light is a light
# that gets removed, at which point its true-positive rate is zero too (the Diners-38 lesson
# in a new costume). The DRILL below is a FAIL, because a control that can no longer go red
# is decorative and that IS this session's business.
gate_ran "G-AL#census"
CBC="${CBC:-$HOME/code/darwin-mac-ops/charter-board-census.sh}"
if [ -x "$CBC" ]; then
  bold "=== G-AL#census · a registered board nobody measures (1 row per wrap, rotating) ==="
  # THE WRAP BUDGET IS PART OF THE INVOCATION. Measured 2026-09-04: acmeLedger's row is a
  # per-project gen-done.py that did not finish in 45 s, so at the census's own 300 s default
  # ONE unlucky rotation row could add five minutes to every wrap it lands on -- and a gate
  # step that sometimes takes five minutes is a gate step somebody starts skipping. Capped at
  # 90 s here (the census enforces +30 s of slack around it). A row too slow to measure inside
  # a wrap then reports CANNOT VERIFY, which is the honest answer and still a WARN: "this
  # board cannot be measured in the time a wrap has" is real information about the board.
  # ...AND THE RUNG HAS ITS OWN WALL CLOCK (SM 1218904200290331). The paragraph above caps
  # the census's PER-ROW budget. Nothing capped the RUNG, so the rung inherited whatever the
  # census did with that budget -- and on 2026-09-26 that was: nothing. Three session-out
  # runs on darwin printed this header as their LAST line and never returned (>500 s, outer
  # rc=124), so the wrap could not end. Two separate defects, both closed here:
  #
  #   1. NO RUNG BOUND AT ALL. An instrument that cannot answer must SAY so, not hang
  #      (the G-AI rule). CBC_TIMEOUT bounds one board run *inside* the census; it says
  #      nothing about how many runs happen or whether the census returns.
  #   2. `$( )` WAITS FOR EOF, NOT FOR EXIT -- so simply wrapping the old line in `timeout`
  #      would NOT have fixed it. Measured 2026-09-26: a command substitution around a
  #      process whose descendant outlives it blocks forever on the inherited pipe even
  #      after the process itself is killed on time. Capturing to a FILE removes the EOF
  #      dependency entirely: an orphan may hold that fd as long as it likes and this rung
  #      still returns. (The census no longer leaks such orphans either -- it kills the
  #      board engine's whole process group -- but the rung must not DEPEND on that.)
  #
  # `timeout` runs the child in its own process group and signals the group, so the census
  # and its board engine go down together; -k adds the SIGKILL backstop. </dev/null so a
  # board engine that reads stdin fails fast instead of blocking on an inherited terminal.
  _cbc_budget="${CBC_RUNG_BUDGET:-150}"   # CBC_TIMEOUT 90 + the census's own +30 slack + 30 to report
  _cbc_tmp="$(mktemp "${TMPDIR:-/tmp}/gate-cbc.XXXXXX")"
  timeout -k 5 "$_cbc_budget" \
    env CBC_TIMEOUT="${CBC_TIMEOUT:-90}" bash "$CBC" --rotate 1 >"$_cbc_tmp" 2>&1 </dev/null
  _cbc_rc=$?
  _cbc_out="$(cat "$_cbc_tmp" 2>/dev/null)"; rm -f "$_cbc_tmp"
  [ -n "$_cbc_out" ] && printf '%s\n' "$_cbc_out" | sed 's/^/         /'
  case "$_cbc_rc" in
    0) : ;;
    1) WARNS+=("G-AL#census: a REGISTERED project's board is stale or unreadable and no session was ever going to notice -- G-AL#board only grades the current session's row. It is not yours to fix; it is yours to have seen. Detail: bash ~/code/darwin-mac-ops/charter-board-census.sh --rotate 1") ;;
    2) FAILS+=("G-AL#census CANNOT VERIFY: the charter-board census could not enumerate project-charters.tsv (missing, or ZERO rows -- a broken reader, not an empty estate). Exit 2 is NOT a pass. Run: bash ~/code/darwin-mac-ops/charter-board-census.sh --list") ;;
    # 124 = the rung budget expired (timeout), 137 = the -k SIGKILL backstop landed. The
    # census was killed with its process group, so nothing was measured this run. WARN, not
    # FAIL, for the SAME reason a stale board is a WARN (see the header block): the row being
    # measured belongs to somebody else's project, and a wrap that goes red for a slow
    # stranger is a light that gets removed. "This board cannot be measured in the time a
    # wrap has" is real information, and it is now SAID instead of hung on.
    124|137) WARNS+=("G-AL#census CANNOT VERIFY: the board census did not finish inside the rung's ${_cbc_budget}s wrap budget and was killed with its process group, so no registered board was measured this run. Exit 124 is NOT a pass. Find the slow row (each prints its own last-measured time): bash ~/code/darwin-mac-ops/charter-board-census.sh --list -- then run that one row by hand. Raise the budget for one run with CBC_RUNG_BUDGET=<seconds>.") ;;
    *) FAILS+=("G-AL#census: charter-board-census.sh exited unexpectedly ($_cbc_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  bold "=== G-AL#census · a registered board nobody measures ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- no registered board was measured\n' "${CBC/#$HOME/~}"
  FAILS+=("G-AL#census CANNOT VERIFY: $CBC is missing or not executable, so nothing asked whether any registered board other than this session's still describes the world. Restore: git -C ~/code/darwin-mac-ops checkout -- charter-board-census.sh")
fi

# -- G-AL#census#drill · the census can still go red ------------------------------------
gate_ran "G-AL#census#drill"
CBC_DRILL="${CBC_DRILL:-$HOME/code/darwin-mac-ops/charter-board-census-drill.sh}"
if [ -x "$CBC_DRILL" ]; then
  _cbcd_out="$(bash "$CBC_DRILL" 2>&1)"; _cbcd_rc=$?
  case "$_cbcd_rc" in
    0) : ;;
    *) bold "=== G-AL#census#drill · the board census can still go red ==="
       printf '%s\n' "$_cbcd_out" | sed 's/^/         /'
       FAILS+=("G-AL#census#drill: the board census failed its own controls ($_cbcd_rc). A census that can no longer report a stale board is decorative -- and it is the ONLY thing measuring eighteen of the nineteen registered projects. Run: bash ~/code/darwin-mac-ops/charter-board-census-drill.sh") ;;
  esac
else
  bold "=== G-AL#census#drill · the board census can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing -- G-AL#census ran uncontrolled this session\n' "${CBC_DRILL/#$HOME/~}"
  FAILS+=("G-AL#census#drill CANNOT VERIFY: $CBC_DRILL is missing or not executable, so nothing proved G-AL#census can still go red. Restore: git -C ~/code/darwin-mac-ops checkout -- charter-board-census-drill.sh")
fi

# -- G-AL#drill · the charter check can still go red -----------------------------------
gate_ran "G-AL#drill"
CHARTER_DRILL="${CHARTER_DRILL:-$HOME/code/darwin-mac-ops/gate-charter-drill.sh}"
if [ -x "$CHARTER_DRILL" ]; then
  _cd_out="$(bash "$CHARTER_DRILL" 2>&1)"; _cd_rc=$?
  case "$_cd_rc" in
    0) : ;;
    *) bold "=== G-AL#drill · the charter force function can still go red ==="
       printf '%s\n' "$_cd_out" | sed 's/^/         /'
       FAILS+=("G-AL#drill: the charter force function failed its own controls ($_cd_rc). A drift check that can no longer report drift is decorative. Run: bash ~/code/darwin-mac-ops/gate-charter-drill.sh") ;;
  esac
else
  bold "=== G-AL#drill · the charter force function can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing -- G-AL ran uncontrolled this session\n' "${CHARTER_DRILL/#$HOME/~}"
  FAILS+=("G-AL#drill CANNOT VERIFY: $CHARTER_DRILL is missing or not executable, so nothing proved G-AL can still go red. Restore: git -C ~/code/darwin-mac-ops checkout -- gate-charter-drill.sh")
fi


# -- G-V#ship · a card whose fix this session SHIPPED is closed, or consciously left open
#    (luxuryDesk-01 build 8, 2026-09-01; LUXURY DESK punch list item 8). GeoBuyPathWtch01 shipped
#    08-13, its card stayed open and recruited a duplicate build on 08-29. close-on-ship.py sweeps
#    this session's commits (by tag / project slug) for card gids still OPEN on BB/SM. WARN: a
#    partial ship is legitimate; an ACCIDENTAL open card is what this retires.
gate_ran "G-V#ship"
if [ -x "$HOME/Scripts/close-on-ship.py" ] && [ -n "${GATE_ROSTER_WHO:-}" ]; then
  bold "=== G-V#ship · cards named in this session's commits are closed (or knowingly open) ==="
  _cos_out="$(python3 "$HOME/Scripts/close-on-ship.py" --hours 24 --who "$GATE_ROSTER_WHO" 2>&1)"; _cos_rc=$?
  case "$_cos_rc" in
    0) printf '  ok     %s\n' "$(printf '%s\n' "$_cos_out" | tail -1)" ;;
    1) printf '%s\n' "$_cos_out" | sed 's/^/         /'
       WARNS+=("G-V#ship: a card named in this session's commits is STILL OPEN — shipped its fix? close it (bb-close.py, one line above each); partial ship? comment the remainder on the card so the next reader does not rebuild the shipped half.") ;;
    *) printf '  WARN   CANNOT VERIFY: close-on-ship.py rc=%s (Asana unreachable?)\n' "$_cos_rc" ;;
  esac
else
  printf '  WARN   CANNOT VERIFY: close-on-ship.py missing or no GATE_ROSTER_WHO -- G-V#ship did not run (restore: git -C ~/Scripts checkout -- close-on-ship.py; identity: roster join)\n'
fi

# -- G-AO . an exit code is never read through a pipe (born 2026-08-31, paintsSticks-9) ----
# The species: a bare pipeline followed by a read of $? reports the LAST command's status --
# tail's, head's, sed's -- which is 0 essentially always. It is the mechanism by which a RED
# sweep gets handed over as a GREEN one, and this estate already knows that: six global lessons
# say it, seven handoffs warn about it in prose, and THREE consecutive paints-and-sticks
# sessions read the warning and walked into it anyway, one of them while measuring whether a
# watch was green. A warning you have read is not a control. This is the control.
#
# It reads SHELL semantics, not grep semantics, which is the whole reason it can be a blocker
# rather than a nag: a pipe inside quotes is text, and a pipe inside $(..) belongs to the
# substitution -- whose $? IS its last command, and therefore correct. So the only thing it
# reddens on is a bare pipeline whose exit code somebody then reads. Docs count: a recipe in a
# handoff is pasted by the next session, which is exactly how this species propagates. Where
# the pipeline's last command really IS the assertion, mark the line with the audit's opt-out
# comment and say why -- the marker is honoured anywhere in the comment block above the line.
gate_ran "G-AO"
RC_PIPE_AUDIT="${RC_PIPE_AUDIT:-$HOME/code/darwin-mac-ops/rc-through-pipe-audit.py}"
if [ -x "$RC_PIPE_AUDIT" ]; then
  bold "=== G-AO . no exit code is read through a pipe (scripts AND docs) ==="
  # The detector's own controls FIRST. A detector that can no longer go red cannot certify a
  # green -- the same rule G-AK#drill and G-AL#drill apply to their instruments.
  _rp_self="$(/usr/bin/python3 "$RC_PIPE_AUDIT" --selftest 2>&1)"; _rp_srr=$?
  if [ "$_rp_srr" -ne 0 ]; then
    printf '%s\n' "$_rp_self" | sed 's/^/         /'
    FAILS+=("G-AO CANNOT VERIFY: rc-through-pipe-audit.py failed its own selftest ($_rp_srr). A detector that cannot go red cannot certify a green. Run: /usr/bin/python3 ~/code/darwin-mac-ops/rc-through-pipe-audit.py --selftest")
  else
    _rp_out="$(/usr/bin/python3 "$RC_PIPE_AUDIT" 2>&1)"; _rp_rc=$?
    case "$_rp_rc" in
      0) printf '  ok     %s\n' "$(printf '%s\n' "$_rp_out" | head -1)" ;;
      1) printf '%s\n' "$_rp_out" | sed 's/^/         /'
         FAILS+=("G-AO: an exit code is being read through a pipe. That measurement reports the LAST command's status, not the tool's, and is how a red sweep gets handed over as a green. Fix each site, or mark it with the audit opt-out comment and say why. Detail: /usr/bin/python3 ~/code/darwin-mac-ops/rc-through-pipe-audit.py") ;;
      2) printf '%s\n' "$_rp_out" | sed 's/^/         /'
         FAILS+=("G-AO CANNOT VERIFY: the audit found no readable roots, so nothing was swept. Exit 2 is not a pass.") ;;
      *) FAILS+=("G-AO CANNOT VERIFY: rc-through-pipe-audit.py exited unexpectedly ($_rp_rc) -- treat as CANNOT VERIFY") ;;
    esac
  fi
else
  # instrument-gated, so it gets the else that G-AI exists to require
  bold "=== G-AO . no exit code is read through a pipe (scripts AND docs) ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- nothing swept for piped exit codes\n' "${RC_PIPE_AUDIT/#$HOME/~}"
  FAILS+=("G-AO CANNOT VERIFY: $RC_PIPE_AUDIT is missing or not executable, so no exit-code-through-a-pipe sweep ran. Restore: git -C ~/code/darwin-mac-ops checkout -- rc-through-pipe-audit.py")
fi


# -- G-AP . every declared verdict has been SEEN TO FIRE (born 2026-09-03, smBacklog-9) --
# Card 1218126670100000: seven lying instruments in two sessions, every one failing in the
# FLATTERING direction. The worst -- flowers-sms-sender-watch.sh v1 -- shipped a PASS branch
# that was structurally unreachable and sat in front of a proven security fix for a session
# and a half, READING AS CAUTION the whole time. "Nothing observed" and "no results" are the
# two readings nobody argues with, and they are exactly the two a broken instrument produces.
# So: a script that gates a decision declares its exit-code contract, and a drill PROVES, by
# running, that every declared code can fire. The census reads an EXECUTED fact (the drill's
# VERDICTS-EXERCISED line), never a grep -- measured 2026-09-03, a grep over the whole estate
# found ONE of the sender watch's three exit codes, because `exit "$rc"` is invisible to it.
gate_ran "G-AP"
VERDICT_CENSUS="${VERDICT_CENSUS:-$HOME/code/darwin-mac-ops/verdict-contract-census.sh}"
if [ -x "$VERDICT_CENSUS" ]; then
  _vc_out="$(bash "$VERDICT_CENSUS" </dev/null 2>&1)"; _vc_rc=$?
  case "$_vc_rc" in
    0) : ;;  # every declared verdict was seen to fire. Success is silent.
    1) bold "=== G-AP . every declared verdict has been SEEN TO FIRE ==="
       printf '%s\n' "$_vc_out" | sed 's/^/         /'
       FAILS+=("G-AP: a script declares a verdict its drill never fired, or its drill is missing, silent or failing. An unproven branch is a claim, not a control. Run: bash ~/code/darwin-mac-ops/verdict-contract-census.sh") ;;
    2) bold "=== G-AP . every declared verdict has been SEEN TO FIRE ==="
       printf '%s\n' "$_vc_out" | sed 's/^/         /'
       FAILS+=("G-AP CANNOT VERIFY: zero contracts were found, the drills were skipped, or the subject list was truncated. Exit 2 is NOT a pass -- an opt-in census with no subjects is an unentered room. Run: bash ~/code/darwin-mac-ops/verdict-contract-census.sh") ;;
    *) FAILS+=("G-AP CANNOT VERIFY: verdict-contract-census.sh exited unexpectedly ($_vc_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  bold "=== G-AP . every declared verdict has been SEEN TO FIRE ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- ZERO verdict contracts were proven\n' "${VERDICT_CENSUS/#$HOME/~}"
  FAILS+=("G-AP CANNOT VERIFY: $VERDICT_CENSUS is missing or not executable. Restore it: git -C ~/code/darwin-mac-ops checkout -- verdict-contract-census.sh")
fi

# -- G-AP#drill . the census can still go red (run its controls, do not trust them) -------
gate_ran "G-AP#drill"
VERDICT_DRILL="${VERDICT_DRILL:-$HOME/code/darwin-mac-ops/verdict-contract-census-drill.sh}"
if [ -x "$VERDICT_DRILL" ]; then
  _vd_out="$(bash "$VERDICT_DRILL" </dev/null 2>&1)"; _vd_rc=$?
  case "$_vd_rc" in
    0) : ;;
    *) bold "=== G-AP#drill . the verdict census can still go red ==="
       printf '%s\n' "$_vd_out" | sed 's/^/         /'
       FAILS+=("G-AP#drill: the verdict census failed its own controls ($_vd_rc). A control that can no longer report an unproven verdict is decorative, and decorative is indistinguishable from passing. Run: bash ~/code/darwin-mac-ops/verdict-contract-census-drill.sh") ;;
  esac
else
  bold "=== G-AP#drill . the verdict census can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- the census went unproven this run\n' "${VERDICT_DRILL/#$HOME/~}"
  FAILS+=("G-AP#drill CANNOT VERIFY: $VERDICT_DRILL is missing or not executable, so nothing proved the census can still go red. Restore it: git -C ~/code/darwin-mac-ops checkout -- verdict-contract-census-drill.sh")
fi


# -- G-AQ . an inherited thread survives the handoff (born 2026-09-03, smDrainHandoff-7) ---
# Card 1218152478656223. HANDOFF-GATE.md v2.23 has required a one-line `verify:` on every
# carried-over OPEN item since 2026-06-29 and it was PROSE ONLY for 66 days: nothing in this
# file ever read the INBOUND handoff at all. The estate built G-AL to catch drift away from
# the definition of DONE, and had nothing catching drift away from the definition of what is
# OPEN. Measured, from real history: smBacklog-11 handed -12 three live threads plus the
# project's own drain scoreboard; -12's handoff carried ONE. Every claim -12 made was true.
# It was an OMISSION, which is the one defect a narrative cannot self-detect.
#
# The unit is the 16-digit State Machine gid, not the sentence -- machine-checkable, and
# already how every card in this estate is cited. Gids are read from PROSE only (fenced
# blocks and blockquotes stripped from both sides) or the check would enforce copy-paste.
#
# WHEN THIS DOES NOT APPLY, and why that is an N/A rather than a pass. Most sessions -- every
# rail lane, every scheduled run -- do not write a numbered HANDOFF-<project>-<n>.md into the
# downloads folder, so there is no outbound document to grade. Say so out loud. But an
# outbound that EXISTS with its predecessor missing is CANNOT VERIFY, never silence: an
# unreadable inbound is the state in which a dropped thread is invisible.
# The predecessor's FILENAME, which is two bugs deep if you write it inline (feynmanSync-07).
#
#   OCTAL. _htc_n comes off the session slug as a STRING, so `07` is octal to bash
#   arithmetic and $((07-1)) is 6. G-AQ went looking for HANDOFF-feynmanSync-6.md, never
#   found it, and reported "the inbound handoff could not be read" -- an accusation aimed
#   at the predecessor's paperwork for a defect in this line. And two sessions on it stops
#   being a wrong answer and becomes a FATAL one: $((08-1)) is a hard bash error, "value
#   too great for base". `10#` is not decoration here, it is the whole fix.
#
#   PADDING. Even decoded, 7-1=6 spells "-6.md" while the file on disk is "-06.md". The
#   predecessor width has to be REBUILT, or -10 goes hunting for -9 instead of -09.
#
# Both candidates are offered and the FILE'S EXISTENCE decides between them -- the same
# idiom the slug loop above already uses, because this estate has handoffs written both
# padded and bare and neither spelling is wrong.
gate_ran "G-AQ"
_htc_predecessor() {   # <dir> <project> <n-as-written> -> path, or empty for a first handoff
  local _d="$1" _proj="$2" _n="$3" _dec _cand
  _dec=$((10#$_n)) || return 0
  [ "$_dec" -gt 1 ] || return 0
  for _cand in "$(printf "%0${#_n}d" "$((_dec-1))")" "$((_dec-1))"; do
    # VANISH-OK: not an instrument guard -- this is candidate SELECTION between the padded and
    # the bare spelling of a predecessor filename, and its absence branch is three lines below:
    # the fallback that still NAMES the file it wanted, so G-AQ's CANNOT VERIFY can say which.
    # Nothing can vanish silently here; falling through the loop is the designed path.
    if [ -f "$_d/HANDOFF-$_proj-$_cand.md" ]; then
      printf '%s' "$_d/HANDOFF-$_proj-$_cand.md"; return 0
    fi
  done
  # none on disk: name the same-width one, so the CANNOT VERIFY below says what it wanted
  printf '%s' "$_d/HANDOFF-$_proj-$(printf "%0${#_n}d" "$((_dec-1))").md"
}

# A SESSION'S HANDOFF IS NOT ALWAYS NAMED FOR THE SESSION'S SLUG (SM 1218798969221226, filed
# by fable-freshCanary-13 on its own wrap, mailed to a holder who died unread, and bounced
# back by the dead-letter office 147h later). ceo-desk sessions call themselves
# `freshcanary-13` and write HANDOFF-ceoFreshCanary-13.md, so the exact-name derivation below
# missed on EVERY handoff that project has ever written -- and the miss is a quiet `n/a`,
# which reads as "there was nothing to check". By 2026-09-27 that was FIVE suppressed steps,
# not the four the card reported: G-AQ, G-AQ#dod, G-R, G-AR and G-AZ, because every step
# downstream REUSES $_htc_out rather than deriving the path again. Five fallbacks would have
# been five places to drift; the resolution is one place, so the fix is here.
#
# The rule is deliberately narrow. Same NUMBER, decoded with 10# so `04` and `4` are one
# number (the octal lesson above, reused); and the slug's project is a case-insensitive
# SUFFIX of the file's project AT A WORD BOUNDARY -- `ceofreshcanary` ends with
# `freshcanary`, and the boundary test (an upper-case letter at the seam, or a dash just
# before it) is what stops a slug `anary-13` from claiming the same file.
#
# AMBIGUITY IS NEVER RESOLVED BY GUESSING. Two matches mean rc 2 and the basenames on
# stdout, so the N/A can name them and a human can point HTC_OUTBOUND at the right one:
# a gate that grades the WRONG session's handoff is worse than one that grades nothing,
# because its verdict is confident.
_htc_resolve_out() {  # <dir> <project> <n> -> unique path (rc 0) | nothing (rc 1) | basenames (rc 2)
  local _d="$1" _proj="$2" _n="$3" _f _b _fp _fn _plow _low _start _hits=0 _hit= _all=
  [ -d "$_d" ] || return 1
  case "$_n" in ''|*[!0-9]*) return 1 ;; esac
  _plow="$(printf '%s' "$_proj" | tr '[:upper:]' '[:lower:]')"
  [ -n "$_plow" ] || return 1
  for _f in "$_d"/HANDOFF-*.md; do
    [ -f "$_f" ] || continue
    _b="${_f##*/}"; _b="${_b%.md}"; _b="${_b#HANDOFF-}"
    case "$_b" in *-*) : ;; *) continue ;; esac      # HANDOFF-GATE.md and friends: no number
    _fn="${_b##*-}"; _fp="${_b%-*}"
    case "$_fn" in ''|*[!0-9]*) continue ;; esac
    [ "$((10#$_fn))" -eq "$((10#$_n))" ] || continue
    _low="$(printf '%s' "$_fp" | tr '[:upper:]' '[:lower:]')"
    case "$_low" in "$_plow"|*"$_plow") : ;; *) continue ;; esac
    _start=$(( ${#_low} - ${#_plow} ))
    if [ "$_start" -gt 0 ]; then
      case "${_fp:$_start:1}" in
        [A-Z]) : ;;
            *) [ "${_fp:$((_start-1)):1}" = "-" ] || continue ;;
      esac
    fi
    _hits=$((_hits+1)); _hit="$_f"; _all="${_all:+$_all }${_f##*/}"
  done
  case "$_hits" in
    0) return 1 ;;
    1) printf '%s' "$_hit"; return 0 ;;
    *) printf '%s' "$_all"; return 2 ;;
  esac
}

HTC_CHECK="${HTC_CHECK:-$HOME/code/darwin-mac-ops/handoff-thread-continuity.sh}"
HTC_DIR="${HTC_DIR:-$HOME/Desktop/downloads}"
_htc_in="${HTC_INBOUND:-}"; _htc_out="${HTC_OUTBOUND:-}"
if [ -z "$_htc_out" ] && [ -n "${_ch_tag:-}" ]; then
  # `opus-smBacklog-13` / `smBacklog-13` -> project smBacklog, n 13. Same tag G-AL resolved,
  # asked once and reused -- a second copy of that resolution is how G-AL grew two matchers.
  # NO hard-coded tier list here (gate-charter-drill control: the list drifted once already, and
  # this copy had no `fable`). Strip ONE leading <word>- exactly as G-AL does, and let the
  # handoff file's EXISTENCE decide between the stripped and the raw tag. (multInfra-01)
  for _htc_slug in "${_ch_tag#*-}" "$_ch_tag"; do
    _htc_proj="$(printf '%s' "$_htc_slug" | sed -E 's/-[0-9]+[a-z]?$//')"
    _htc_n="$(printf '%s' "$_htc_slug" | sed -E 's/^.*-([0-9]+)[a-z]?$/\1/')"
    case "$_htc_n" in
      ''|*[!0-9]*) continue ;;
      *) _htc_out="$HTC_DIR/HANDOFF-$_htc_proj-$_htc_n.md"
         _htc_in="$(_htc_predecessor "$HTC_DIR" "$_htc_proj" "$_htc_n")"
         [ -f "$_htc_out" ] && break
         # The exact name is not on disk -- so ASK THE DIRECTORY before reporting n/a
         # (SM 1218798969221226). The predecessor is re-derived from the name that actually
         # matched, not from the slug: HANDOFF-ceoFreshCanary-12.md is what -13's inbound is
         # called, and handing _htc_predecessor the slug's spelling would find nothing and
         # then report the PREDECESSOR as unreadable -- the accuse-the-innocent shape the
         # octal comment above already paid for once.
         _htc_alt="$(_htc_resolve_out "$HTC_DIR" "$_htc_proj" "$_htc_n")"; _htc_alt_rc=$?
         case "$_htc_alt_rc" in
           0) _htc_out="$_htc_alt"
              _htc_b="${_htc_alt##*/}"; _htc_b="${_htc_b%.md}"; _htc_b="${_htc_b#HANDOFF-}"
              _htc_in="$(_htc_predecessor "$HTC_DIR" "${_htc_b%-*}" "${_htc_b##*-}")"
              break ;;
           2) _htc_ambig="$_htc_alt" ;;   # named in the N/A below; never chosen between
         esac ;;
    esac
  done
fi
# WHY there is nothing to grade -- resolved ONCE and appended by all five steps that reuse
# $_htc_out. Each of them used to say only "this session has no numbered handoff", which is
# indistinguishable from "there was nothing to check" and was FLATLY WRONG in the case that
# filed the card: the handoff existed, under a name the resolver never tried. A silence that
# cannot be told from a pass is the defect; naming the slug and the path it wanted is the fix.
_htc_na_want="${_htc_out:-}"; _htc_na_want="${_htc_na_want/#$HOME/~}"
if [ -n "${HTC_OUTBOUND:-}" ]; then
  # a hand-pointed path that is not there is its OWN sentence: reporting it as an unresolved
  # slug would blame the resolver for a typo in the override.
  _htc_na_why=" -- HTC_OUTBOUND names ${HTC_OUTBOUND/#$HOME/~}, which is not a file this gate can read"
elif [ -n "${_htc_ambig:-}" ]; then
  _htc_na_why=" -- slug '${_ch_tag:-?}' matches MORE THAN ONE handoff in ${HTC_DIR/#$HOME/~} ($_htc_ambig), and the gate refuses to guess between two sessions' documents: name the right one with HTC_OUTBOUND=<path>"
elif [ -n "${_ch_tag:-}" ]; then
  _htc_na_why=" -- slug '${_ch_tag}' wanted ${_htc_na_want:-(no session number in the tag)}, which is not on disk, and no HANDOFF-*.md there carries the same number with a project name ending in '${_htc_proj:-?}'. If you DID write one, re-run with HTC_OUTBOUND=<path>"
else
  _htc_na_why=" -- this session has no slug at all (no CHARTER_SLUG, no GATE_ROSTER_WHO, no session-in), so there is no name to look a handoff up by"
fi
if [ ! -x "$HTC_CHECK" ]; then
  bold "=== G-AQ . an inherited thread survives the handoff ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${HTC_CHECK/#$HOME/~}"
  FAILS+=("G-AQ CANNOT VERIFY: $HTC_CHECK is missing or not executable, so no handoff continuity was checked. Restore it: git -C ~/code/darwin-mac-ops checkout -- handoff-thread-continuity.sh")
elif [ -z "$_htc_out" ] || [ ! -f "$_htc_out" ]; then
  bold "=== G-AQ . an inherited thread survives the handoff ==="
  gate_na "G-AQ" "this session has no numbered handoff in ${HTC_DIR/#$HOME/~} to grade (rail lanes and scheduled runs write elsewhere)${_htc_na_why:-}"
elif [ -z "$_htc_in" ]; then
  bold "=== G-AQ . an inherited thread survives the handoff ==="
  gate_na "G-AQ" "$(basename "$_htc_out") is a FIRST handoff -- there is no predecessor whose threads could have been dropped"
else
  _htc_o="$(bash "$HTC_CHECK" --inbound "$_htc_in" --outbound "$_htc_out" </dev/null 2>&1)"; _htc_rc=$?
  case "$_htc_rc" in
    0) # Success is silent EXCEPT for the v2.23 half: a carried thread with no liveness
       # check is a WARN, never a FAIL. Option-(b) shape, same as G-AL#borrow -- the finding
       # is made visible and the exit code is left alone, so a future tightening has to
       # argue with card 1218152478656223 instead of quietly with ${#FAILS[@]}.
       # G-AQ#selfcount -- a verify: line that searches a glob covering THIS handoff counts
       # its own carriers: it can never reach zero and it RISES by one per diligent session.
       # Card 1218232604204962's line reported 1, 2, 3, 4 across feynmanSync-07..-10 for
       # debris cleaned on day one (downloads 274eff0: 87 -> 0). WARN, same severity as
       # NOVERIFY and for the same reason: the thread IS carried and the decision WAS made
       # on purpose; what is broken is the instrument, not the carrying.
       _htc_sc="$(printf '%s\n' "$_htc_o" | grep -c '^SELFCOUNT ')"
       if [ "$_htc_sc" -gt 0 ]; then
         bold "=== G-AQ#selfcount . a verify: line that counts its own carriers ==="
         printf '%s\n' "$_htc_o" | grep '^SELFCOUNT ' | sed 's/^/         /'
         WARNS+=("G-AQ#selfcount: $_htc_sc carried thread(s) in $(basename "$_htc_out") ship a verify: line whose path glob matches THIS handoff. It cannot ever reach zero and it rises by one for every session that carries the thread -- a number that moves reads as a live measurement, which is the whole trap. Point it at the state the card is about. Specimen: card 1218232604204962.")
       fi
       _htc_nv="$(printf '%s\n' "$_htc_o" | grep -c '^NOVERIFY ')"
       if [ "$_htc_nv" -gt 0 ]; then
         bold "=== G-AQ . an inherited thread survives the handoff ==="
         printf '%s\n' "$_htc_o" | sed 's/^/         /'
         WARNS+=("G-AQ#verify: $_htc_nv carried thread(s) in $(basename "$_htc_out") ship no one-line \`verify:\` liveness check (HANDOFF-GATE v2.23, anti-string-of-pearls). The next session then inherits a worry as GOSPEL instead of confirming-or-dropping it in one cheap call. Dropping a carried at-bat after a 1-command liveness check is a WIN.")
       fi ;;
    1) bold "=== G-AQ . an inherited thread survives the handoff ==="
       printf '%s\n' "$_htc_o" | sed 's/^/         /'
       FAILS+=("G-AQ: $(basename "$_htc_out") silently DROPS a thread it inherited from $(basename "$_htc_in") -- the gid appears nowhere in it. An inbound gid must land in the outbound as CARRIED (with a verify: line), CLOSED (with a receipt) or DROPPED (with the liveness check that justified it). Absent is not one of those: it is a decision nobody made. Re-run: bash ~/code/darwin-mac-ops/handoff-thread-continuity.sh --inbound $_htc_in --outbound $_htc_out") ;;
    2) bold "=== G-AQ . an inherited thread survives the handoff ==="
       printf '%s\n' "$_htc_o" | sed 's/^/         /'
       FAILS+=("G-AQ CANNOT VERIFY: the inbound handoff $_htc_in could not be read or yielded zero gids, so nothing could tell whether a thread was dropped. An unreadable predecessor is exactly the state in which an omission is invisible -- it is not a pass.") ;;
    *) FAILS+=("G-AQ CANNOT VERIFY: handoff-thread-continuity.sh exited unexpectedly ($_htc_rc) -- treat as CANNOT VERIFY") ;;
  esac
fi

# -- G-BA . the wrap Jason can SEE (born 2026-09-27, nightCrew-31) -----------------------
# Card 1218649246436186. G-AQ above resolves the session's outbound handoff in the folder
# Jason reads and, when it is not there, says n/a -- correctly, because most sessions (every
# rail lane, every scheduled run) hand off inside their project repo and never write a
# HANDOFF-<slug>.md at all. But that one n/a was answering TWO different questions with the
# same word, and only one of them is "nothing to check":
#
#   (a) this session wrote no HANDOFF-<slug>.md anywhere      -> genuinely nothing to grade
#   (b) this session wrote one, committed it to a repo, and    -> A WRAP JASON CANNOT SEE
#       never put a copy in the folder he actually opens
#
# (b) is not hypothetical and it is not cheap. 2026-09-19: fable-freshCanary-hardening wrapped
# CORRECTLY by every mechanical measure -- handoff committed to
# shopify-theme-corpus/docs/handoffs/HANDOFF-ceoFreshCanary-hardening-2026-09-19.md, five
# clean gate walks, roster left -- and no copy landed in ~/Desktop/downloads. Jason reads
# Finder. He saw only the KICKOFF file, concluded the job had not been done, and re-pasted the
# same kickoff into a fresh Fable, which re-seated, re-read everything and re-verified before
# noticing the work was already finished. Cost: ~40 min of a Fable and a duplicate roster
# identity. The brief has called ~/Desktop/downloads/HANDOFF-<slug>.md "the deliverable Jason
# lives for" the whole time; nothing checked it, here or in handoff-lint.
#
# WHY THIS IS A SEPARATE ROW AND NOT A TIGHTENING OF G-AQ. G-AQ grades the CONTENT of a
# handoff against its predecessor; it cannot fire at all without a document to read. This
# asks whether the document reached its READER, which is exactly the question that has no
# answer when the document is absent. Tightening G-AQ's n/a into a FAIL would also red every
# rail lane on the estate -- case (a) -- which is the G-AI failure (a check that can never
# pass) and trains readers to wave reds through.
#
# THE DISCRIMINATOR IS A DOCUMENT IN GIT, NOT A CLOCK. An mtime window would have to guess
# how long a wrap takes, and the failing specimen's handoff carries a DATE in its name and no
# session number at all (`-hardening-2026-09-19`), so G-AQ's number-matching resolver cannot
# see it either -- which is why this row asks the repos directly rather than reusing $_htc_out.
# No mtime, no ssh: the downloads folder is itself a git repo that G-H already proves committed
# and pushed, so presence HERE plus G-H is the whole guarantee on every box that clones it.
#
# THE BOUNDARY TEST IS G-AQ's, REUSED ON PURPOSE (see _htc_resolve_out above). A ceo-desk
# session calls itself `freshcanary-hardening` and writes HANDOFF-ceoFreshCanary-hardening-*,
# so the slug is a case-insensitive INFIX of the filename, not a prefix of it -- and an infix
# test alone would let a slug `anary` claim the same file. The seam must be a word boundary:
# position 0, a dash just before it, or an upper-case letter at the seam in the name AS
# WRITTEN. Both spellings of the tag are searched (one leading `<word>-` stripped, and the raw
# tag) for the same reason G-AQ searches both -- the tier prefix is not reliably present, and
# hard-coding a tier list is how G-AL grew two matchers.
gate_ran "G-BA"
_dlc_hit() {   # <basename stem AS WRITTEN> <lower-cased key> -> 0 when the key sits at a word boundary
  local _s="$1" _k="$2" _l _pre _i
  _l="$(printf '%s' "$_s" | tr '[:upper:]' '[:lower:]')"
  case "$_l" in *"$_k"*) : ;; *) return 1 ;; esac
  _pre="${_l%%"$_k"*}"; _i=${#_pre}
  [ "$_i" -eq 0 ] && return 0
  case "${_s:$_i:1}" in [A-Z]) return 0 ;; esac
  [ "${_s:$((_i-1)):1}" = "-" ] && return 0
  return 1
}
_dlc_keys=""
if [ -n "${_ch_tag:-}" ]; then
  _dlc_keys="$(printf '%s\n%s\n' "${_ch_tag#*-}" "$_ch_tag" | tr '[:upper:]' '[:lower:]' | sort -u)"
fi
_dlc_down=""; _dlc_gitfile=""
# the downloads repo is excluded from the git sweep below: a copy that IS there is a pass, and
# counting it as "only in git" would make the row accuse the state it is asking for.
_dlc_dl_top="$(cd "$HTC_DIR" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null || true)"
if [ -n "$_dlc_keys" ]; then
  for _dlc_f in "$HTC_DIR"/HANDOFF-*.md; do
    [ -f "$_dlc_f" ] || continue
    _dlc_b="${_dlc_f##*/}"; _dlc_b="${_dlc_b%.md}"; _dlc_b="${_dlc_b#HANDOFF-}"
    while IFS= read -r _dlc_k; do
      [ -n "$_dlc_k" ] || continue
      if _dlc_hit "$_dlc_b" "$_dlc_k"; then _dlc_down="$_dlc_f"; break; fi
    done <<<"$_dlc_keys"
    [ -n "$_dlc_down" ] && break
  done
  if [ -z "$_dlc_down" ]; then
    for repo in "${REPOS[@]}"; do
      [ "$repo" = "$_dlc_dl_top" ] && continue
      while IFS= read -r _dlc_rel; do
        [ -n "$_dlc_rel" ] || continue
        _dlc_b="${_dlc_rel##*/}"; _dlc_b="${_dlc_b%.md}"; _dlc_b="${_dlc_b#HANDOFF-}"
        while IFS= read -r _dlc_k; do
          [ -n "$_dlc_k" ] || continue
          if _dlc_hit "$_dlc_b" "$_dlc_k"; then _dlc_gitfile="$repo/$_dlc_rel"; break; fi
        done <<<"$_dlc_keys"
        [ -n "$_dlc_gitfile" ] && break
      done < <(git -C "$repo" ls-files -- '*HANDOFF-*.md' 2>/dev/null)
      [ -n "$_dlc_gitfile" ] && break
    done
  fi
fi
if [ -z "${_ch_tag:-}" ]; then
  bold "=== G-BA . the wrap Jason can SEE ==="
  gate_na "G-BA" "this session has no slug at all (no CHARTER_SLUG, no GATE_ROSTER_WHO, no session-in), so there is no name to look a handoff up by -- the same reason G-AQ cannot grade one"
elif [ -n "$_dlc_down" ]; then
  :   # the deliverable is in the folder Jason opens. Success is silent.
elif [ -n "$_dlc_gitfile" ]; then
  bold "=== G-BA . the wrap Jason can SEE ==="
  printf '  FAIL   handoff is in git only: %s\n' "${_dlc_gitfile/#$HOME/~}"
  FAILS+=("G-BA: this session's handoff exists ONLY in git -- ${_dlc_gitfile/#$HOME/~} is committed, and no HANDOFF-*.md in ${HTC_DIR/#$HOME/~} carries the slug '${_ch_tag}'. Jason reads that folder in Finder, so a wrap that only lives in a repo reads as a job never done, and the next session gets re-seated onto work that is already finished (SM 1218649246436186, cost ~40 min of a Fable). Copy it where it will be seen, then vault it: cp $_dlc_gitfile $HTC_DIR/ && git -C $HTC_DIR add \"\$(basename $_dlc_gitfile)\" && git -C $HTC_DIR commit -m \"vault: handoff for ${_ch_tag}\" -- \"\$(basename $_dlc_gitfile)\" && git -C $HTC_DIR push")
else
  bold "=== G-BA . the wrap Jason can SEE ==="
  gate_na "G-BA" "this session wrote no HANDOFF-*.md carrying the slug '${_ch_tag}' anywhere the gate can read -- not in ${HTC_DIR/#$HOME/~} and not tracked in any of the ${#REPOS[@]} repos under the roots. Rail lanes and scheduled runs hand off inside their project repo (docs/HANDOFF.md, docs/handoffs/<project>.md) and legitimately land here; there is no copy to grade because there is no document"
fi
# G-BA-END . gate-downloads-copy-drill.sh EXTRACTS the text between the gate_ran marker
#             above and this line, and eval's it against fixtures -- a drill that grades a
#             copy proves the copy (htc-number-drill.sh:16, the same reason stated there).

# -- G-BA#drill . the downloads-copy row can still tell a blocker from a rail lane ----------
# G-BA's FAILING state and its N/A state are the same sentence from outside ("no handoff in
# downloads"), and only one of them is a blocker: the other is every rail lane on the estate.
# So the control that matters is not "does it go red" but "does it still go red for exactly
# one of the two" — a drift in either direction is silent. MUTANT A in the drill is what
# proves the red is driven by the matcher rather than by the fixture.
gate_ran "G-BA#drill"
DLC_DRILL="${DLC_DRILL:-$HOME/code/darwin-mac-ops/gate-downloads-copy-drill.sh}"
if [ -x "$DLC_DRILL" ]; then
  _dlcd_o="$(bash "$DLC_DRILL" </dev/null 2>&1)"; _dlcd_rc=$?
  if [ "$_dlcd_rc" -ne 0 ]; then
    bold "=== G-BA#drill . the downloads-copy row can still go red ==="
    printf '%s\n' "$_dlcd_o" | sed 's/^/         /'
    FAILS+=("G-BA#drill: the downloads-copy row failed its own controls ($_dlcd_rc). A row that can no longer tell a wrap-Jason-cannot-see from a rail lane is either decorative or a permanent red, and both are indistinguishable from passing. Run: bash ~/code/darwin-mac-ops/gate-downloads-copy-drill.sh")
  fi
else
  bold "=== G-BA#drill . the downloads-copy row can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${DLC_DRILL/#$HOME/~}"
  FAILS+=("G-BA#drill CANNOT VERIFY: $DLC_DRILL is missing or not executable, so nothing proved G-BA can still go red. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-downloads-copy-drill.sh")
fi

# -- G-BB . the seam audit at wrap: a contract that moved unrecorded is RED (seam recipe leg 1) --
# SM 1219339796975909, ncFeynman1009wp i3 2026-10-09. The rail half (rail.py 2.32.0) runs
# `seam.py audit` at every inning's release/complete; this is the same instrument at a SESSION's
# wrap, for the project this session is. In the recipe a contract that moved with no hem/recut
# row is drift BY DEFINITION, and the audit has already written the invisible recut row when it
# says so -- this leg only makes it impossible to wrap past. seam.py exits 0 clean, 2 no pattern
# (a no-op: most projects carry no seam, so ONE leg covers every session), 3 board unreachable,
# 4 drift. Anything but 0/2/4 is CANNOT VERIFY, never a pass. The project is the same tag G-AL
# resolved, tried stripped (`opus-foo-12` -> foo) then raw; SEAM_PROJECT overrides.
gate_ran "G-BB"
SEAM_PY="${SEAM_PY:-$HOME/repos/auto-bridge/seam.py}"
_sm_cands=()
if [ -n "${SEAM_PROJECT:-}" ]; then
  _sm_cands=("$SEAM_PROJECT")
elif [ -n "${_ch_tag:-}" ]; then
  for _sm_s in "${_ch_tag#*-}" "$_ch_tag"; do
    _sm_cands+=("$(printf '%s' "$_sm_s" | sed -E 's/-[0-9]+[a-z]?$//')")
  done
fi
if [ "${#_sm_cands[@]}" -eq 0 ]; then
  bold "=== G-BB . the seam audit at wrap ==="
  gate_na "G-BB" "no session tag, so no project whose contracts could have moved (G-AL says why)"
elif [ ! -f "$SEAM_PY" ]; then
  bold "=== G-BB . the seam audit at wrap ==="
  WARNS+=("G-BB CANNOT VERIFY: $SEAM_PY not found, so nothing checked whether this session moved a seam contract without a hem/recut. Not a pass. Restore it: git -C ~/repos/auto-bridge pull")
else
  _sm_done=""
  for _sm_p in "${_sm_cands[@]}"; do
    _sm_o="$(python3 "$SEAM_PY" audit --project "$_sm_p" --by "${GATE_ROSTER_WHO:-gate}" </dev/null 2>&1)"; _sm_rc=$?
    case "$_sm_rc" in
      2) continue ;;
      0) _sm_done=1
         [ "$QUIET" -eq 1 ] || { bold "=== G-BB . the seam audit at wrap ($_sm_p) ==="; printf '%s\n' "$_sm_o" | tail -1 | sed 's/^/         /'; }
         break ;;
      4) _sm_done=1
         bold "=== G-BB . the seam audit at wrap ($_sm_p) ==="
         printf '%s\n' "$_sm_o" | sed 's/^/         /'
         FAILS+=("G-BB: SEAM DRIFT on $_sm_p -- a contract moved with no hem/recut recorded. The audit already wrote the invisible recut row; label it and find who moved it: python3 ~/repos/auto-bridge/seam.py show --project $_sm_p")
         break ;;
      *) _sm_done=1
         bold "=== G-BB . the seam audit at wrap ($_sm_p) ==="
         printf '%s\n' "$_sm_o" | tail -3 | sed 's/^/         /'
         WARNS+=("G-BB CANNOT VERIFY: seam.py audit --project $_sm_p exited $_sm_rc (3 = board unreachable). Nothing proved this session's seam contracts are recorded. Not a pass.")
         break ;;
    esac
  done
  if [ -z "$_sm_done" ]; then
    bold "=== G-BB . the seam audit at wrap ==="
    gate_na "G-BB" "no seam carries a contract_path for ${_sm_cands[*]} -- nothing the audit can see"
  fi
fi
# G-BB-END . gate-seam-audit-drill.sh EXTRACTS the text between the gate_ran marker above and
#            this line and eval's it against a stub seam.py -- a drill that grades a copy proves the copy.

# -- G-BB#drill . the seam leg can still tell drift from clean from blind ----------------------
gate_ran "G-BB#drill"
SEAM_DRILL="${SEAM_DRILL:-$HOME/code/darwin-mac-ops/gate-seam-audit-drill.sh}"
if [ -x "$SEAM_DRILL" ]; then
  _smd2_o="$(bash "$SEAM_DRILL" </dev/null 2>&1)"; _smd2_rc=$?
  if [ "$_smd2_rc" -ne 0 ]; then
    bold "=== G-BB#drill . the seam leg can still go red ==="
    printf '%s\n' "$_smd2_o" | sed 's/^/         /'
    FAILS+=("G-BB#drill: the seam-audit leg failed its own controls ($_smd2_rc). A leg that cannot tell drift from no-pattern is decorative or a permanent red. Run: bash ~/code/darwin-mac-ops/gate-seam-audit-drill.sh")
  fi
else
  bold "=== G-BB#drill . the seam leg can still go red ==="
  FAILS+=("G-BB#drill CANNOT VERIFY: $SEAM_DRILL is missing or not executable, so nothing proved G-BB can still go red. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-seam-audit-drill.sh")
fi

# -- G-AQ#number . the predecessor's filename is derived correctly (offline drill) -------
# The check above can only grade an inbound it can NAME. Getting that name wrong does not
# read as a naming bug -- it reads as "your predecessor's handoff is unreadable", which is
# an accusation pointed at the wrong file. And the octal form of the bug is fatal, not
# merely wrong, from session 08 onward. (feynmanSync-07)
gate_ran "G-AQ#number"
_HND="$HOME/code/darwin-mac-ops/htc-number-drill.sh"
if [ -x "$_HND" ]; then
  _HND_OUT="$(GATE_FILE="$_GATE_SELF" bash "$_HND" 2>&1)"; _HND_RC=$?
  case "$_HND_RC" in
    0) : ;;
    2) bold "=== G-AQ#number . the predecessor filename derivation ==="
       printf '%s\n' "$_HND_OUT" | sed 's/^/  /'
       FAILS+=("G-AQ#number CANNOT VERIFY: the drill could not extract _htc_predecessor from the gate -- it was renamed or inlined again, and nothing proved the derivation still handles 08 or padding") ;;
    *) bold "=== G-AQ#number . the predecessor filename derivation ==="
       printf '%s\n' "$_HND_OUT" | sed 's/^/  /'
       FAILS+=("G-AQ#number: the predecessor-filename derivation failed its own controls -- G-AQ will blame a predecessor's handoff for a defect in how the gate spells its name") ;;
  esac
else
  bold "=== G-AQ#number . the predecessor filename derivation ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${_HND/#$HOME/~}"
  FAILS+=("G-AQ#number CANNOT VERIFY: $_HND is missing or not executable. Restore it: git -C ~/code/darwin-mac-ops checkout -- htc-number-drill.sh")
fi

# -- G-AQ#dod . every handoff DECLARES a definition of done, and ERRAND is a CLAIM
# (born 2026-09-10, opus-floristDeputy-01. ADR: claude-blackbook/docs/
#  ADR-handoff-dod-is-required-and-errand-is-a-claim.md)
#
# "No DoD" and "forgot the DoD" are indistinguishable from outside, so ABSENCE cannot be how
# an errand says it is an errand. Jason, on why this is not paranoia: the estate intermixes
# model tiers, and "it's pretty absolute on an errand, but a lighter model may drift."
#
# SCOPE IS FORWARD BY CONSTRUCTION, and that is deliberate rather than lucky. This grades
# ONLY $_htc_out -- the handoff THIS session just wrote. Measured the day it shipped: 196 of
# the 197 handoffs in the everything folder carry no DoD line in the head window, though 80
# of them discuss one further down. Grading those would open with 196 red lines, and a wall
# of permanent reds trains readers to scroll -- the same G-AP-340 wallpaper trap this file
# has recorded twice. The estate-wide sweep, if anyone builds one, passes --since.
gate_ran "G-AQ#dod"
HDC_CHECK="${HDC_CHECK:-$HOME/code/darwin-mac-ops/handoff-dod-check.sh}"
if [ ! -x "$HDC_CHECK" ]; then
  bold "=== G-AQ#dod . every handoff declares a definition of done ==="
  FAILS+=("G-AQ#dod CANNOT VERIFY: $HDC_CHECK is missing or not executable, so no handoff was checked for a DoD. Restore it: git -C ~/code/darwin-mac-ops checkout -- handoff-dod-check.sh")
elif [ -z "${_htc_out:-}" ] || [ ! -f "${_htc_out:-}" ]; then
  bold "=== G-AQ#dod . every handoff declares a definition of done ==="
  gate_na "G-AQ#dod" "this session has no numbered handoff in ${HTC_DIR/#$HOME/~} to grade${_htc_na_why:-}"
else
  # The errand signal is READ from the predicate that already exists, never typed. The bug
  # fixed at 09:36 on the day this shipped was two spellings of this same assertion failing
  # to match; a third vocabulary would have rebuilt it one layer over.
  if { [ -n "${GATE_UNCHARTERED:-}" ] || [ "${ROSTER_FOUNDING_CHECK:-1}" = "0" ]; }; then
    _hdc_decl=1
  else
    _hdc_decl=0
  fi
  _hdc_o="$(bash "$HDC_CHECK" --handoff "$_htc_out" --errand-declared "$_hdc_decl" </dev/null 2>&1)"
  _hdc_rc=$?
  case "$_hdc_rc" in
    0) : ;;
    1) bold "=== G-AQ#dod . every handoff declares a definition of done ==="
       printf '%s\n' "$_hdc_o" | sed 's/^/         /'
       FAILS+=("$_hdc_o") ;;
    *) bold "=== G-AQ#dod . every handoff declares a definition of done ==="
       FAILS+=("G-AQ#dod CANNOT VERIFY: handoff-dod-check.sh exited $_hdc_rc -- treat as CANNOT VERIFY, never a pass. Re-run: bash $HDC_CHECK --handoff $_htc_out") ;;
  esac
fi

# -- G-AQ#dod-drill . the DoD check can still go red (its controls, not its presence)
# Asserted by BEHAVIOUR rather than by grep, on this file's own precedent: a guard that was
# present and inert shipped twice this month (a BSD-sed no-op, and a mask that lived at one
# print site while a second printer undid it). A presence-grep passes both.
gate_ran "G-AQ#dod-drill"
HDC_DRILL="${HDC_DRILL:-$HOME/code/darwin-mac-ops/handoff-dod-drill.sh}"
if [ -x "$HDC_DRILL" ]; then
  _hdd_o="$(bash "$HDC_DRILL" </dev/null 2>&1)"; _hdd_rc=$?
  if [ "$_hdd_rc" -ne 0 ]; then
    bold "=== G-AQ#dod-drill . the DoD check can still go red ==="
    printf '%s\n' "$_hdd_o" | sed 's/^/         /'
    FAILS+=("G-AQ#dod-drill: the DoD check failed its own controls ($_hdd_rc). Seven of those controls are NEGATIVE -- including the one proving a placeholder cannot buy an errand a pass. Run: bash ~/code/darwin-mac-ops/handoff-dod-drill.sh")
  fi
else
  bold "=== G-AQ#dod-drill . the DoD check can still go red ==="
  FAILS+=("G-AQ#dod-drill CANNOT VERIFY: $HDC_DRILL is missing or not executable, so nothing proved the DoD check can still go red. Restore it: git -C ~/code/darwin-mac-ops checkout -- handoff-dod-drill.sh")
fi

# -- G-AQ#drill . the continuity check can still go red (run its controls, do not trust them)
gate_ran "G-AQ#drill"
HTC_DRILL="${HTC_DRILL:-$HOME/code/darwin-mac-ops/handoff-thread-continuity-drill.sh}"
if [ -x "$HTC_DRILL" ]; then
  _htd_o="$(bash "$HTC_DRILL" </dev/null 2>&1)"; _htd_rc=$?
  if [ "$_htd_rc" -ne 0 ]; then
    bold "=== G-AQ#drill . the continuity check can still go red ==="
    printf '%s\n' "$_htd_o" | sed 's/^/         /'
    FAILS+=("G-AQ#drill: the thread-continuity check failed its own controls ($_htd_rc). A control that can no longer report a dropped thread is decorative, and decorative is indistinguishable from passing. Run: bash ~/code/darwin-mac-ops/handoff-thread-continuity-drill.sh")
  fi
else
  bold "=== G-AQ#drill . the continuity check can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${HTC_DRILL/#$HOME/~}"
  FAILS+=("G-AQ#drill CANNOT VERIFY: $HTC_DRILL is missing or not executable, so nothing proved the continuity check can still go red. Restore it: git -C ~/code/darwin-mac-ops checkout -- handoff-thread-continuity-drill.sh")
fi


# -- G-R . reference integrity: every ID/path you cite must RESOLVE (promoted 2026-09-08)
# Was judgment row G-R, whose own third column named it "the most nearly-mechanical of the
# nineteen -- the likeliest next one to promote to a reach unit". This is that promotion, and
# it moves BOTH halves at once because gate-roll-call-drill check 16 goes red if only one does.
# It grades the OUTBOUND handoff, reusing the filename G-AQ already derived above -- a second
# copy of that resolution is how G-AL grew two matchers.
gate_ran "G-R"
_HRI="$HOME/code/darwin-mac-ops/handoff-reference-integrity.py"
if [ ! -x "$_HRI" ]; then
  bold "=== G-R . reference integrity ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${_HRI/#$HOME/~}"
  FAILS+=("G-R CANNOT VERIFY: $_HRI is missing or not executable, so no gid, path or sha in the outbound handoff was resolved. Restore it: git -C ~/code/darwin-mac-ops checkout -- handoff-reference-integrity.py")
elif [ -z "${_htc_out:-}" ] || [ ! -f "${_htc_out:-}" ]; then
  bold "=== G-R . reference integrity ==="
  gate_na "G-R" "this session has no numbered handoff in ${HTC_DIR/#$HOME/~} whose references could be resolved${_htc_na_why:-}"
else
  _hri_o="$(/usr/bin/python3 "$_HRI" --handoff "$_htc_out" </dev/null 2>&1)"; _hri_rc=$?
  case "$_hri_rc" in
    0) # Silent on clean. But CANNOT-VERIFY lines are not clean, and the tool says so
       # itself rather than letting a 403 pass as a resolved reference.
       if printf '%s\n' "$_hri_o" | grep -q '^CANNOT-VERIFY '; then
         bold "=== G-R . reference integrity ==="
         printf '%s\n' "$_hri_o" | grep -E '^(CANNOT-VERIFY|-- )' | sed 's/^/         /'
         WARNS+=("G-R: some references in $(basename "$_htc_out") could not be verified (403 or transport, not a 404). A blind spot is not a broken reference and is not a clean one either -- say which in the handoff, or exempt it with REF-OK.")
       fi ;;
    1) bold "=== G-R . reference integrity ==="
       printf '%s\n' "$_hri_o" | sed 's/^/         /'
       FAILS+=("G-R: $(basename "$_htc_out") cites a reference that does NOT resolve -- a gid that is nowhere in Asana, a commit no repo on this box holds, or a path that is not there. A successor reads those as gospel, because doubting the document it is orienting from is the one thing it cannot cheaply do. Fix the citation, or declare it with 'REF-OK: <token> -- <reason>'. Re-run: /usr/bin/python3 ~/code/darwin-mac-ops/handoff-reference-integrity.py --handoff $_htc_out") ;;
    *) bold "=== G-R . reference integrity ==="
       printf '%s\n' "$_hri_o" | sed 's/^/         /'
       FAILS+=("G-R CANNOT VERIFY: the reference check exited $_hri_rc -- it could not read the handoff at all, which is precisely the state in which a broken citation is invisible. It is not a pass.") ;;
  esac
fi

# -- G-R#drill . the reference check can still go red (run its controls, do not trust them)
# 27 controls, every negative paired with a positive twin on the same input, and 11 mutants
# against copies of the live code. Three of these controls were green under their own mutant
# on the first cut -- the same three shapes feynmanSync-12 named, one session later.
gate_ran "G-R#drill"
if [ -x "$_HRI" ]; then
  _hrid_o="$(/usr/bin/python3 "$_HRI" --selftest </dev/null 2>&1)"; _hrid_rc=$?
  if [ "$_hrid_rc" -ne 0 ]; then
    bold "=== G-R#drill . the reference check can still go red ==="
    printf '%s\n' "$_hrid_o" | sed 's/^/         /'
    FAILS+=("G-R#drill: the reference check failed its own controls ($_hrid_rc). A check that can no longer tell a 404 from a 403 will report an unreachable API as a corpus full of broken links, or a broken link as clean. Run: /usr/bin/python3 ~/code/darwin-mac-ops/handoff-reference-integrity.py --selftest")
  fi
else
  bold "=== G-R#drill . the reference check can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${_HRI/#$HOME/~}"
  FAILS+=("G-R#drill CANNOT VERIFY: $_HRI is missing, so nothing proved the reference check can still go red.")
fi

# -- G-AR . a handoff that ASSERTS an exit code must have it RE-RUN (promoted 2026-09-08)
# Was a judgment row whose third column said the missing half is "the outbound's asserted
# rcs". This is that promotion, and BOTH halves move together (gate_ran here + the manifest
# row) because gate-roll-call-drill check 16 goes red if only one does -- the rule G-R's own
# promotion recorded one day earlier, and the trap feynmanSync-14 named in its handoff.
#
# It is a PORT of wealth-tensor's G-CLAIMS, not a copy. Two measurements taken before it was
# written (feynmanSync-15): (1) wealth-tensor's prose regexes over a whole global handoff hit
# 46 of 185 in the everything folder, and the recent hits are NARRATIVE ("rc 127 -> CANNOT
# VERIFY"), so a literal port manufactures the false accusation G-AR's own spec forbids;
# (2) 8 of feynmanSync-14's 13 command-shaped `verify:` lines are PIPED, so the estate's own
# verification idiom cannot assert an exit code -- that is G-AR#piped, and it is an ADVISORY
# on the G-AQ#verify precedent, because a floor that reds every session on day one is the
# G-AP-340 wallpaper trap, not a floor.
#
# It EXECUTES commands read out of a document a previous session wrote, so the engine refuses
# every chaining, substituting, redirecting and backgrounding metacharacter FIRST -- which
# reduces a claim to one simple command -- and then checks that command's program and flags
# against a destructive denylist. Refusal is STATIC and provable: --static runs the whole
# refusal path and executes nothing.
gate_ran "G-AR"
_HCL="$HOME/code/darwin-mac-ops/handoff-claims.py"
if [ ! -x "$_HCL" ]; then
  bold "=== G-AR . asserted exit codes are RE-RUN ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${_HCL/#$HOME/~}"
  FAILS+=("G-AR CANNOT VERIFY: $_HCL is missing or not executable, so no exit code this handoff asserts was re-run. Restore it: git -C ~/code/darwin-mac-ops checkout -- handoff-claims.py")
elif [ -z "${_htc_out:-}" ] || [ ! -f "${_htc_out:-}" ]; then
  bold "=== G-AR . asserted exit codes are RE-RUN ==="
  gate_na "G-AR" "this session has no numbered handoff in ${HTC_DIR/#$HOME/~} whose claims could be re-run${_htc_na_why:-}"
else
  _hcl_o="$(/usr/bin/python3 "$_HCL" --handoff "$_htc_out" </dev/null 2>&1)"; _hcl_rc=$?
  # The advisory is read out of the tool's OWN output rather than re-derived here. A second
  # copy of the verify:-line parser is how G-AL grew two matchers that disagreed.
  _hcl_pv="$(printf '%s\n' "$_hcl_o" | grep -c 'PIPED-VERIFY:')"
  case "$_hcl_rc" in
    0) if [ "$_hcl_pv" -gt 0 ]; then
         bold "=== G-AR#piped . a verify: line that cannot verify ==="
         printf '%s\n' "$_hcl_o" | grep -E 'ADVISORY|PIPED-VERIFY:' | sed 's/^/         /'
         WARNS+=("G-AR#piped: $_hcl_pv \`verify:\` line(s) in $(basename "$_htc_out") run a PIPED command, so \$? is the PIPE'"'"'s and the line cannot assert the exit code it looks like it is asserting -- that is the wealthTensor-93 defect, in the estate'"'"'s own verification idiom. They are eyeball instructions; to make one actually verify, declare it un-piped in a \`\`\`claims fence. Advisory, not a blocker (G-AQ#verify precedent).")
       fi ;;
    1) bold "=== G-AR . asserted exit codes are RE-RUN ==="
       printf '%s\n' "$_hcl_o" | sed 's/^/         /'
       FAILS+=("G-AR: $(basename "$_htc_out") declares a claim its own command does not produce, or a claim this leg REFUSED as unparseable or unsafe. An assertion the next session will act on is a measurement or it is a rumour. Re-run: /usr/bin/python3 ~/code/darwin-mac-ops/handoff-claims.py --handoff $_htc_out") ;;
    2) bold "=== G-AR . asserted exit codes are RE-RUN ==="
       printf '%s\n' "$_hcl_o" | sed 's/^/         /'
       FAILS+=("G-AR CANNOT VERIFY: a declared claim was FLAKY, timed out, or was skipped as slow. A flaky check is NOT a caught liar -- do not report the predecessor as wrong; name the flake. An un-run slow claim is not a verified one: /usr/bin/python3 ~/code/darwin-mac-ops/handoff-claims.py --handoff $_htc_out --claims-all") ;;
    *) bold "=== G-AR . asserted exit codes are RE-RUN ==="
       printf '%s\n' "$_hcl_o" | sed 's/^/         /'
       FAILS+=("G-AR CANNOT VERIFY: the claims leg exited $_hcl_rc -- it could not read the handoff at all, which is precisely the state in which a false claim is invisible. It is not a pass.") ;;
  esac
fi

# -- G-AR#drill . the claims leg can still go red (run its controls, do not trust them)
# 28 probes, one per declared verdict, plus a COVERAGE assertion: the drill imports the
# engine's CLAIM_TAGS and goes red if any declared tag has no probe, so a verdict added
# without a control fails BY CONSTRUCTION rather than by somebody remembering. Two negative
# controls guard the direction that would get this leg switched off: `grep -i` must NOT be
# refused, and a prose `verify:` line must NOT be read as a command.
gate_ran "G-AR#drill"
_HCLD="$HOME/code/darwin-mac-ops/handoff-claims-drill.sh"
if [ -x "$_HCLD" ]; then
  _hcld_o="$(bash "$_HCLD" </dev/null 2>&1)"; _hcld_rc=$?
  if [ "$_hcld_rc" -ne 0 ]; then
    bold "=== G-AR#drill . the claims leg can still go red ==="
    printf '%s\n' "$_hcld_o" | sed 's/^/         /'
    FAILS+=("G-AR#drill: the claims leg failed its own controls ($_hcld_rc). A leg that can no longer refuse a destructive command, or can no longer tell a FLAKY check from a caught liar, is worse than none -- it executes strings out of a document while reading as caution. Run: bash ~/code/darwin-mac-ops/handoff-claims-drill.sh")
  fi
else
  bold "=== G-AR#drill . the claims leg can still go red ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable\n' "${_HCLD/#$HOME/~}"
  FAILS+=("G-AR#drill CANNOT VERIFY: $_HCLD is missing or not executable, so nothing proved the claims leg can still refuse a destructive command. Restore it: git -C ~/code/darwin-mac-ops checkout -- handoff-claims-drill.sh")
fi


# -- G-AT . THE MAILBOX LAW: no Jason-work stranded on Claude's board (2026-09-06)
# Batter's Box is JASON'S board; the State Machine is CLAUDE'S; he does NOT read the State
# Machine. A card needing his hand/eye/judgement/credit card, filed there, is invisible to the
# only person who can act on it -- dropped, while looking discharged. Case study: seven Braatz
# Daily editions, Aug 25 -> Sep 2. Law: claude-blackbook/docs/THE-MAILBOX-LAW.md
gate_ran "G-AT"
_MLC="$HOME/repos/claude-blackbook/scripts/mailbox-law-check.py"
if [ -x "$_MLC" ]; then
  bold "=== G-AT . the Mailbox Law (nothing of Jason's left on Claude's board) ==="
  _mlc_out="$(python3 "$_MLC" 2>&1)"; _mlc_rc=$?
  case "$_mlc_rc" in
    0) echo "$_mlc_out" ;;
    1) echo "$_mlc_out"
       WARNS+=("G-AT: State Machine card(s) read like JASON'S work. He does not read that board, so as filed they are invisible to him. Either reword them (it was Claude-work all along) or re-file with ~/Scripts/bb-card.py and close the original citing the new gid. Law: claude-blackbook/docs/THE-MAILBOX-LAW.md") ;;
    *) WARNS+=("G-AT CANNOT VERIFY: mailbox-law-check.py could not read the boards. Not a pass.") ;;
  esac
else
  FAILS+=("G-AT CANNOT VERIFY: $_MLC missing or not executable, so the Mailbox Law is unenforced at wrap. Restore it from claude-blackbook/scripts/mailbox-law-check.py")
fi

# -- G-AU . SHARED-$HOME SCRATCH: a wildcard `rm ~/tmp-*` is never correct on a shared box (2026-09-07)
# Near-miss SM 1218119758158296 (smBacklog-3): a wrap tidy ran `rm -f ~/tmp-*.sh` and swept another
# session's working scripts, from a different machine, with no signal to them. Scratch in $HOME is
# named `tmp-<whatever>` with no owner in the name, so no wildcard means "mine". THE CONVENTION
# (HANDOFF-GATE.md § wrap): session scratch is `~/tmp-<your-session-id>-*`, and the ONLY sanctioned
# cleanup is `rm -f ~/tmp-<your-session-id>-*`. This leg is the leak detector: every `~/tmp-*`
# whose prefix names no LIVE roster session and is older than a day is a WARN (theirs or nobody's:
# either way, not yours to rm by wildcard). Portable: python does the stat, not `stat -f`.
gate_ran "G-AU"
bold "=== G-AU . shared-\$HOME scratch (owner-prefixed, never wildcard-rm'd) ==="
_gau_o="$(python3 - <<'PY' 2>/dev/null
import os, re, subprocess, time, glob
home = os.path.expanduser("~")
live = set()
try:
    out = subprocess.run([os.path.join(home, "Scripts", "roster"), "who"], capture_output=True, text=True, timeout=20).stdout
    for ln in out.splitlines():
        m = re.match(r"\s*[•◦]\s*([A-Za-z0-9_.-]+)", ln)
        if m:
            live.add(m.group(1).lower())
except Exception:
    pass
now = time.time()
stray, fresh, mine = [], [], []
for p in sorted(glob.glob(os.path.join(home, "tmp-*"))):
    name = os.path.basename(p)[4:]
    prefix = name.split("-")[0].lower()
    try:
        age_h = (now - os.stat(p).st_mtime) / 3600.0
    except OSError:
        continue
    owned = any(prefix and prefix in s for s in live)
    if owned:
        mine.append(name)
    elif age_h < 24:
        fresh.append("%s (%.0fh)" % (name, age_h))
    else:
        stray.append("%s (%.0fh, prefix '%s' names no live session)" % (name, age_h, prefix))
print("LIVE=%d OWNED=%d FRESH=%d STRAY=%d" % (len(live), len(mine), len(fresh), len(stray)))
for s in stray:
    print("STRAY " + s)
for f in fresh:
    print("FRESH " + f)
PY
)"
if [ -n "$_gau_o" ]; then
  printf '%s\n' "$_gau_o" | sed 's/^/         /'
  _gau_n="$(printf '%s\n' "$_gau_o" | grep -c '^STRAY ')"
  if [ "${_gau_n:-0}" -gt 0 ]; then
    WARNS+=("G-AU: $_gau_n stray ~/tmp-* item(s) whose prefix names no LIVE session (>24h). Not yours to wildcard away — a sibling's scratch looks identical. Yours: rm -f ~/tmp-<your-session-id>-* ; theirs: leave it, or move to ~/tmp-_orphans-<date>/ and say so in the handoff. SM 1218119758158296")
  fi
else
  WARNS+=("G-AU CANNOT VERIFY: the scratch census did not run (python3?). Not a pass.")
fi

# -- G-AS . the State Machine has a DOOR, and this session used it (born 2026-09-04, fable-smRuleOfOne-1)
# Measured the day it was born: 89 cards filed in one day, 61 of the last two days' cards went
# straight through the MCP with no key, no reason, no dupe check -- most of them fixes a session
# with its hands in the repo could make in minutes. ADR-state-machine-divide.md §7 asked for an
# entry policy; sm-file.py IS it (the Rule of One + reason enum + dupe-guard + known-broken leaf).
# This leg (a) proves the door's own arithmetic still refuses (selftest), (b) prints this session's
# intake tally so cards-per-session is a NUMBER at wrap, and (c) counts door-less session cards
# on the board in the last 24h -- a WARN, not a FAIL, because with N siblings sharing one Asana
# token the board cannot attribute a card to THIS session (roster-brake lesson, 2026-09-03).
gate_ran "G-AS"
SMFILE="${SMFILE:-$HOME/Scripts/sm-file}"
if [ -x "$SMFILE" ]; then
  _smf_o="$("$SMFILE" --selftest </dev/null 2>&1)"; _smf_rc=$?
  if [ "$_smf_rc" -ne 0 ]; then
    bold "=== G-AS . the State Machine has a DOOR ==="
    printf '%s\n' "$_smf_o" | grep -E 'FAIL|failure' | sed 's/^/         /'
    FAILS+=("G-AS: sm-file --selftest failed ($_smf_rc). A door whose refusal arithmetic is broken files everything or nothing; either way the Rule of One is unenforced. Run: ~/Scripts/sm-file --selftest")
  fi
  _smt_o="$("$SMFILE" tally --max 8 </dev/null 2>&1)"; _smt_rc=$?
  if [ "$_smt_rc" -eq 0 ] && [ -n "$_smt_o" ]; then
    bold "=== G-AS . the State Machine has a DOOR (this session's intake) ==="
    printf '%s\n' "$_smt_o" | sed 's/^/         /'
  fi
  # (c) door-less cards: session-shaped (not AUTOFILED, no SMFILE marker) born in the last 24h.
  _smd_o="$(python3 - <<'PY' 2>/dev/null
import sys, os
sys.path.insert(0, os.path.expanduser("~/Scripts"))
from datetime import datetime, timezone, timedelta
try:
    from asana_client import AsanaClient
    c = AsanaClient()
    since = (datetime.now(timezone.utc) - timedelta(hours=24)).isoformat()
    rows = c.get_all("/projects/1215913700958709/tasks", {"opt_fields": "name,notes,created_at", "limit": 100})
    bad = [r for r in rows if r.get("created_at", "") >= since
           and "AUTOFILED" not in (r.get("notes") or "") and "<!--SMFILE" not in (r.get("notes") or "")]
    print(len(bad))
    for r in bad[:6]:
        print("   " + r["name"][:96])
except Exception as e:
    print("ERR " + str(e)[:80])
PY
)"
  _smd_n="$(printf '%s\n' "$_smd_o" | head -1)"
  case "$_smd_n" in
    ''|ERR*) WARNS+=("G-AS#door CANNOT VERIFY: could not read the State Machine board (${_smd_n:-no output}); door-less card count unknown.") ;;
    0) : ;;
    *) bold "=== G-AS#door . cards that walked past the door in the last 24h ==="
       printf '%s\n' "$_smd_o" | tail -n +2 | sed 's/^/      /'
       WARNS+=("G-AS#door: $_smd_n session-filed State Machine card(s) in the last 24h carry no <!--SMFILE--> marker -- filed straight through the MCP with no reason code and no dupe check. If any are yours: sm-file file --repo R --kind K --reason CODE ... (or FIX them, which is the point). Every card is a Rule-of-One question, and the door is the only place it gets asked.") ;;
  esac
else
  bold "=== G-AS . the State Machine has a DOOR ==="
  FAILS+=("G-AS CANNOT VERIFY: $SMFILE is missing or not executable, so the Rule of One is unenforced and card intake is unmeasured. Restore it: ln -sfn ~/repos/claude-blackbook/scripts/sm-file.py ~/Scripts/sm-file")
fi


# -- THE JUDGMENT HALF gets a witness wherever an ARTIFACT exists (feynmanSync-11) -------
# This script's own header has said since 2026-06 that the gate has two kinds of checks and
# "this script does NOT touch" the human-judgment ones. That is still true of ANSWERING them
# -- no script can decide whether what remains is crystal clear. What changed in v1.2 of the
# roll call is narrower and was simply missing: nothing anywhere recorded whether a session
# WALKED them. A session that skipped G-D and a session that ran it and found nothing left
# byte-identical evidence, which is feynmanSync-09's G-AK problem in the half of the gate
# nobody had counted.
#
# So the manifest now declares 19 judgment steps and the sidecar states them as WITNESSED /
# DECLARED / UNWITNESSED -- never `pass`, because nothing here grades an answer.
#
# EXACTLY ONE WITNESS SHIPS TODAY, and it is deliberately the one that needs no guessing.
# G-F's deliverable is a FILE. Its existence is checkable; a heading-shape regex over the
# other eighteen would answer "does this document contain a phrase I imagined", which is
# neither "did the step happen" nor "was it any good" while reading like both. Measured
# before deciding: candidate regexes for G-C and G-G hit 58 and 105 of 168 real handoffs
# in the everything folder -- so a witness built on them would have called two thirds of a
# corpus of genuinely-good handoffs unwitnessed. That is not a measurement, it is noise
# with a state name.
#
# NO VERDICT IS PUSHED HERE IN EITHER DIRECTION. The roll call is an observer, and an
# absent handoff at gate time is the NORMAL case for rail lanes and scheduled runs. What it
# does buy: G-F.1 ("CHECKPOINT THE HANDOFF EARLY -- the gate cannot see its own output") has
# asked sessions to write the handoff before the gate runs since v2.45 and has had no
# instrument at all. Now the sidecar says, per run, whether it was there.
#
# _htc_out is G-AQ's derivation, reused rather than repeated: it already survived the octal
# bug, the zero-padding bug and the tier-prefix bug. A second copy of that resolution is how
# G-AL grew two matchers.
if [ -n "${_htc_out:-}" ] && [ -f "${_htc_out:-}" ]; then
  gate_witness "G-F" "outbound handoff on disk at gate time: ${_htc_out/#$HOME/~} ($(LC_ALL=C awk 'END{print NR}' "$_htc_out" 2>/dev/null || echo '?') lines) -- G-F.1 satisfied"
fi

# -- G-AV . the ROLL CALL can still tell reach from silence (born 2026-09-08, feynmanSync-10) --
# Every census in this file has a #drill sibling the gate RUNS, for the reason G-AK#drill
# states: a control nobody runs is a comment. The roll call needs one more than most,
# because its failure mode is the quietest in the estate -- if gate_ran stopped recording,
# every check would read NOT-REACHED and someone would go hunting a catastrophe that never
# happened; if the NOT-REACHED branch broke the other way, every check would read `pass`
# forever and the sidecar would certify checks that did not run. The second one prints
# nothing and looks like good news.
#
# It also holds the MANIFEST, which is the part that actually rots: add a check, forget the
# row, and that check is invisible to every box-coverage census from then on -- exactly how
# G-AK was invisible, one layer up. Drill checks 15 and 16 close that in both directions.
RC_DRILL="${RC_DRILL:-$HOME/code/darwin-mac-ops/gate-roll-call-drill.sh}"
gate_ran "G-AV"
if [ -x "$RC_DRILL" ]; then
  _rcd_out="$(bash "$RC_DRILL" 2>&1)"; _rcd_rc=$?
  case "$_rcd_rc" in
    0) : ;;  # the roll call still measures reach. Success is silent -- and the sidecar says so.
    1) bold "=== G-AV . the roll call can still tell reach from silence ==="
       printf '%s\n' "$_rcd_out" | grep -E '^  FAIL|^        ' | sed 's/^/       /'
       FAILS+=("G-AV: the roll call failed its own controls. Either it can no longer distinguish a silent pass from a check that never ran -- which is the defect the whole sidecar exists to remove -- or the manifest and the gate_ran markers have drifted apart (drill checks 15/16 name which). Run: bash ~/code/darwin-mac-ops/gate-roll-call-drill.sh") ;;
    2) bold "=== G-AV . the roll call can still tell reach from silence ==="
       printf '%s\n' "$_rcd_out" | sed 's/^/       /'
       FAILS+=("G-AV CANNOT VERIFY: the roll-call drill could not run (gate-rollcall.sh missing?). Exit 2 is NOT a pass -- an unproven roll call is exactly as trustworthy as no roll call, and this run's sidecar should be read as unverified. Run: bash ~/code/darwin-mac-ops/gate-roll-call-drill.sh") ;;
    *) FAILS+=("G-AV: gate-roll-call-drill.sh exited unexpectedly ($_rcd_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  # G-AI requires this else. And a step about instruments that vanish silently, vanishing
  # silently, would be the joke telling itself -- G-AK's comment, still earning its keep.
  bold "=== G-AV . the roll call can still tell reach from silence ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- the roll call ran uncontrolled\n' "${RC_DRILL/#$HOME/~}"
  FAILS+=("G-AV CANNOT VERIFY: $RC_DRILL is missing or not executable, so nothing proved this run's roll call can still tell a silent pass from a check that never ran. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-roll-call-drill.sh")
fi

# -- G-AW . every drill is NAMED BY A RUNNER (born 2026-09-08, smDrainDesk-15; SM 1218230456563529) --
# A drill nobody runs is a comment that rots, and it rots QUIETLY: roster-liveness-drill was
# red for five days, roster-oncommit-drill was CANNOT VERIFY on every box, oauth-keepalive-
# drill wrote the live log -- three separate rots, none noticed, because nothing read their
# exit codes. The DIRECTORY predicted it: drills beside this gate are wired almost without
# exception (each census here has its #drill), drills in ~/Scripts almost never (0 of 33 at
# the card's filing). This is ask 3 of that card, the force function: drill-census.sh lists
# every *drill* under ~/Scripts and this repo, asks whether a RUNNER (this gate, the manifest,
# a board's criteria, launchd/systemd, a hook, bootstrap-box) names it -- another drill does
# NOT count -- and fails on a NEW orphan. It is a RATCHET: the 33 orphans alive at birth are
# on drill-census.baseline with a sentence each; a baselined row that gets wired is reported
# STALE (tighten with --rebaseline); nothing adds a row but a hand with a reason.
DC="${DC:-$HOME/Scripts/drill-census.sh}"
gate_ran "G-AW"
if [ -x "$DC" ]; then
  _dc_out="$(bash "$DC" --check 2>&1)"; _dc_rc=$?
  case "$_dc_rc" in
    0) if printf '%s\n' "$_dc_out" | grep -q '^  STALE'; then
         # INFORMATION, not a WARN -- on purpose. The baseline is estate-wide but a runner can be
         # box-local (darwin holds braatz-mail-server, whose board names two mail-sec drills;
         # feynman does not hold that repo -- G-AK). A --rebaseline on the box that sees the
         # runner paints the other box RED on its next wrap. So the ratchet tightens BY HAND,
         # from the box that holds the fewest repos, and this line is the reminder, not a nag.
         bold "=== G-AW . every drill is named by a runner (a baseline row is wired ON THIS BOX) ==="
         printf '%s\n' "$_dc_out" | grep '^  STALE' | sed 's/^/       /'
         printf '  ok     stale rows are information here: tighten from the box holding the FEWEST repos (drill-census.sh --rebaseline), never from the one that sees the runner\n'
       fi ;;
    1) bold "=== G-AW . every drill is named by a runner (a NEW orphan) ==="
       printf '%s\n' "$_dc_out" | grep -E '^  ORPHAN|^  drill-census:' | sed 's/^/       /'
       FAILS+=("G-AW: a drill exists that NO runner names and that is not on the baseline -- it will be red by Christmas with nobody watching. Wire it (this gate, a board criterion, launchd/systemd, a hook) or add a row to ~/Scripts/drill-census.baseline WITH A SENTENCE. See: bash ~/Scripts/drill-census.sh --list") ;;
    2) bold "=== G-AW . every drill is named by a runner ==="
       printf '%s\n' "$_dc_out" | sed 's/^/       /'
       FAILS+=("G-AW CANNOT VERIFY: drill-census.sh could not enumerate (no drills found, or no runner surface readable). Exit 2 is NOT a clean estate. Run: bash ~/Scripts/drill-census.sh --list") ;;
    *) FAILS+=("G-AW: drill-census.sh exited unexpectedly ($_dc_rc) -- treat as CANNOT VERIFY") ;;
  esac
else
  bold "=== G-AW . every drill is named by a runner ==="
  printf '  FAIL   CANNOT VERIFY: %s missing or not executable -- nothing asked whether a drill was written that nobody runs\n' "$(printf '%s' "$DC" | sed "s|^$HOME|~|")"
  FAILS+=("G-AW CANNOT VERIFY: $DC is missing or not executable. Restore it: git -C ~/Scripts checkout -- drill-census.sh")
fi

# -- G-AX . the fuel gauge can HEAL a 401 (oauth-keepalive drill; born 2026-09-08, smDrainDesk-15) --
# The keepalive (scripts/oauth-keepalive.sh; LaunchAgent on darwin, systemd twin on feynman)
# runs `claude -p ok --max-turns 1` when the fuel probe reads 401 and leaves everything else
# alone -- SM 1218243323095056, ejected from the AAR where feynman's tank read 401 for a day
# because nothing there ever refreshed the token. Its drill is hermetic (stub claude, stub
# gauge, temp state, KEEPALIVE_LOG so the live log is never written) and ran 5/5 by hand on
# both boxes at -14 -- and was the FIRST orphan G-AW found the hour it was born: nothing ran
# it. Now the gate does. It proves the mechanism, not this box's token; the token's state is
# the fuel line on `rail`.
KA_DRILL="${KA_DRILL:-$HOME/code/darwin-mac-ops/scripts/oauth-keepalive-drill.sh}"
gate_ran "G-AX"
if [ -x "$KA_DRILL" ] || [ -r "$KA_DRILL" ]; then
  _ka_out="$(bash "$KA_DRILL" 2>&1)"; _ka_rc=$?
  case "$_ka_rc" in
    0) : ;;  # 5/5: a 401 heals, a 503 is left alone, a healthy gauge is not touched. Silent.
    *) bold "=== G-AX . the fuel gauge can heal a 401 ==="
       printf '%s\n' "$_ka_out" | grep -E 'FAIL|fail|[0-9]/[0-9]' | sed 's/^/       /'
       FAILS+=("G-AX: oauth-keepalive-drill failed (rc $_ka_rc) -- the keepalive can no longer be shown to heal a 401, or it now calls claude when it should not. A tank reading 401 for a day is how the AAR started. Run: bash ~/code/darwin-mac-ops/scripts/oauth-keepalive-drill.sh") ;;
  esac
else
  bold "=== G-AX . the fuel gauge can heal a 401 ==="
  printf '  FAIL   CANNOT VERIFY: %s missing -- the keepalive ran uncontrolled\n' "$(printf '%s' "$KA_DRILL" | sed "s|^$HOME|~|")"
  FAILS+=("G-AX CANNOT VERIFY: $KA_DRILL is missing, so nothing proved the keepalive still heals a 401. Restore: git -C ~/code/darwin-mac-ops checkout -- scripts/oauth-keepalive-drill.sh")
fi

# -- G-AY . the MAILBOX is read at wrap (FF-2; born 2026-09-08, sweeperArch-01) ------------------
# `not-my-lane` was the plurality reason on the State Machine: a sibling finds a defect in a repo
# THIS session live-holds and, forbidden to touch a held repo, files a card where the holder never
# looks. sm-file now DELIVERS that finding to the holder's roster mailbox instead (roster mail;
# hub-backed, crosses boxes like claims). This step is the other half of the door: the holder
# cannot wrap with a finding unread. Each one must be FIXED (sha), CARDED (gid -- it became real
# debt, with a reason) or DECLINED (why) -- `roster mail ack`. Absent is not one of those.
# The store is the HUB: a dark hub is CANNOT VERIFY, reported as a WARN and not a FAIL, because
# on a dark hub sm-file already fell back to filing cards (nothing was mailed that cannot be
# seen elsewhere) and the fleet exchange is dark for the same reason -- one outage, one warning.
gate_ran "G-AY"
_gay_who="${GATE_ROSTER_WHO:-}"
if [ -z "$_gay_who" ]; then
  bold "=== G-AY . the mailbox is read at wrap ==="
  printf '  FAIL   CANNOT VERIFY: no identity (roster whoami empty), so nobody'"'"'s mailbox could be read\n'
  FAILS+=("G-AY CANNOT VERIFY: no identity (\`roster whoami\` empty: did you \`roster leave\` before the gate?). A mailbox belongs to a NAME; re-run as GATE_ROSTER_WHO=<tier>-<project>-<n> or join first.")
else
  _gay_json="$("$HOME/Scripts/roster" mail count --who "$_gay_who" --json 2>/dev/null)"; _gay_rc=$?
  if [ "$_gay_rc" -eq 0 ]; then
    _gay_n="$(printf '%s' "$_gay_json" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("unread", "X"))' 2>/dev/null || echo X)"
    case "$_gay_n" in
      0) : ;;   # the mailbox is empty or every finding is disposed. Silent.
      X|'') bold "=== G-AY . the mailbox is read at wrap ==="
         FAILS+=("G-AY CANNOT VERIFY: roster mail count returned something that is not a count ($_gay_json). The instrument is broken, which is not the same as an empty mailbox.") ;;
      *) bold "=== G-AY . the mailbox is read at wrap ==="
         "$HOME/Scripts/roster" mail read --who "$_gay_who" 2>/dev/null | sed 's/^/       /'
         FAILS+=("G-AY: $_gay_n UNREAD finding(s) in $_gay_who's mailbox -- a sibling found a defect in a repo YOU hold and delivered it to you instead of the board (FF-2). Each needs a disposition before you wrap: ~/Scripts/roster mail ack --id <id> --as fixed --note <sha> | --as carded --gid <sm-card> | --as declined --note <why>. Absent is a decision nobody made.") ;;
    esac
  else
    bold "=== G-AY . the mailbox is read at wrap ==="
    printf '  WARN   CANNOT VERIFY: the mailbox store (hub) is unreachable -- %s\n' "$(printf '%s' "$_gay_json" | head -c 120)"
    WARNS+=("G-AY CANNOT VERIFY: the mailbox store on the hub is unreachable, so $_gay_who's findings could not be counted. On a dark hub sm-file falls back to filing cards, so nothing is lost -- but read your mail when the hub is back: ~/Scripts/roster mail read")
  fi
fi

# -- G-AY#drill . the mailbox can still refuse (send/unread/ack, and a dark store is not 'empty') --
MAIL_DRILL="${MAIL_DRILL:-$HOME/Scripts/roster-mail-drill.py}"
gate_ran "G-AY#drill"
if [ -r "$MAIL_DRILL" ]; then
  _gmd_out="$(python3 "$MAIL_DRILL" 2>&1)"; _gmd_rc=$?
  case "$_gmd_rc" in
    0) : ;;
    *) bold "=== G-AY#drill . the mailbox can still refuse ==="
       printf '%s\n' "$_gmd_out" | grep -E 'FAIL|failure' | sed 's/^/       /'
       FAILS+=("G-AY#drill: roster-mail-drill failed (rc $_gmd_rc) -- G-AY above ran on a mailbox that cannot prove it refuses a shrug or tells a dark store from an empty one. Run: python3 ~/Scripts/roster-mail-drill.py") ;;
  esac
else
  bold "=== G-AY#drill . the mailbox can still refuse ==="
  FAILS+=("G-AY#drill CANNOT VERIFY: $MAIL_DRILL is missing -- G-AY ran uncontrolled this session. Restore: git -C ~/Scripts checkout -- roster-mail-drill.py")
fi

# -- G-AZ . a SHARED path that gained a REFUSAL names its live CALLERS (A3; born 2026-09-27, ------
#    nightCrew-23/24; SM 1218472391453887) --------------------------------------------------------
# Three near-misses in three days had one shape (bbRouting-01/02/03): a change gave a shared path a
# NEW way to say no, and its callers did not all mean the same thing by calling it. bbRouting-03 was
# caught only by a ~20-minute HAND census, which is the encouraging part and the problem: the
# practice works and nothing made a session do it once the AAR faded. This step is that thing.
# THE TRIGGER IS DIFF SHAPE, NOT VOCABULARY: the instrument reads THIS session's own commits and
# asks only when an ADDED, GUARDED refusal (early return / raise / non-zero exit, inside a
# conditional in the same hunk) lands in a code file whose basename >=3 other tracked files name.
# The card weighed and REJECTED prose keywords (a session that does not use the words is never
# asked -- this family's exact failure mode) and a shared-paths registry (nobody maintains it).
# Both rejections were MEASURED before shipping, over 6h/24h/7d/30d windows: the vocabulary rule's
# only three non-code asks in a week were a drill label, a scorecard doc line and `dx --help`; and
# dropping the guard requirement took 6h from 2 asks to 5, including `roster` at 210 callers for an
# ordinary `return None`. The ask it does raise is one LINE, not a ceremony:
#     CALLERS: <N> live callers of <path> enumerated; <what each one means by calling it>
# WARN, NEVER FAIL -- the card was explicit: "a gate that blocks a wrap on day one is a gate
# somebody disables by Friday." A count of 0 callers means "none found in these roots", never "none
# exists" (n8n's live callers are DB rows, not repo JSONs; reflection and other boxes are invisible)
# and the instrument's own refusal text says so.
SPC="${SPC:-$HOME/Scripts/shared-path-callers.py}"
gate_ran "G-AZ"
if [ ! -r "$SPC" ]; then
  bold "=== G-AZ . a shared path that gained a refusal names its callers ==="
  printf '  WARN   CANNOT VERIFY: %s missing -- nothing asked whether a new refusal has callers\n' "$(printf '%s' "$SPC" | sed "s|^$HOME|~|")"
  WARNS+=("G-AZ CANNOT VERIFY: $SPC is missing, so no shared path was censused this session. A broken census is not a clean one. Restore: git -C ~/Scripts checkout -- shared-path-callers.py")
elif [ -z "${_htc_out:-}" ] || [ ! -f "${_htc_out:-}" ]; then
  # The ask is answered BY A LINE IN THE HANDOFF, so with no handoff on disk there is no document
  # that could carry the answer and nothing to know. N/A, not a silent pass (G-AI).
  gate_na "G-AZ" "no outbound handoff on disk, so there is no document whose CALLERS: line could answer the ask${_htc_na_why:-}"
elif [ -z "${GATE_START_REPO:-}" ]; then
  gate_na "G-AZ" "the wrap did not start inside a git repo, so this session has no commits to read for added refusals"
else
  # _htc_out is G-AQ's derivation and GATE_START_REPO is line 45's, both reused rather than
  # repeated. Default window is the instrument's own 6 hours ago -- the same window its 30-day
  # measurement was calibrated on.
  _spc_out="$(python3 "$SPC" --repo "$GATE_START_REPO" --handoff "$_htc_out" </dev/null 2>&1)"; _spc_rc=$?
  case "$_spc_rc" in
    0) : ;;  # no shared path gained a refusal, or every one that did is declared. Silent.
    1) bold "=== G-AZ . a shared path that gained a refusal names its callers ==="
       printf '%s\n' "$_spc_out" | grep -E '^ASK|^ *first added line:' | sed 's/^/       /'
       WARNS+=("G-AZ: this session ADDED a guarded refusal to a SHARED path (named by >=3 other files) and $(basename "$_htc_out") carries no CALLERS: line for it -- so nobody checked that every live caller means the same thing by the new no. That is bbRouting-01/02/03's exact shape, twice caught and once only by hand. Add one line: 'CALLERS: <N> live callers of <path> enumerated; <what each means by calling it>'. Re-run: python3 ~/Scripts/shared-path-callers.py --repo $GATE_START_REPO --handoff $_htc_out") ;;
    2) bold "=== G-AZ . a shared path that gained a refusal names its callers ==="
       printf '%s\n' "$_spc_out" | sed 's/^/       /'
       WARNS+=("G-AZ CANNOT VERIFY: shared-path-callers could not census (git unrunnable, no caller root readable, or an unparseable window) -- $(printf '%s' "$_spc_out" | head -c 160). A broken census is not a clean one; it is also not a blocker, because the ask it raises never was one. Re-run: python3 ~/Scripts/shared-path-callers.py --repo $GATE_START_REPO --handoff $_htc_out") ;;
    *) bold "=== G-AZ . a shared path that gained a refusal names its callers ==="
       WARNS+=("G-AZ: shared-path-callers exited unexpectedly ($_spc_rc) -- treat as CANNOT VERIFY, never a pass. Run: python3 ~/Scripts/shared-path-callers.py --repo $GATE_START_REPO --handoff $_htc_out") ;;
  esac
fi

# -- G-AZ#drill . the caller census can still go red (its own fixture-only selftest) --------------
# WARN like its parent, deliberately and against the G-AW#drill/G-AY#drill precedent: a drill that
# FAILS the wrap is a stricter verdict than the advice it guards, and G-AZ's advice is advisory by
# the card's own instruction. Failing a wrap because an advisory instrument broke is the fastest
# route to somebody deleting both. No new drill FILE exists (the selftest lives inside the
# instrument, G-AW#drill's shape), so drill-census.sh needs no baseline row for it.
gate_ran "G-AZ#drill"
if [ -r "$SPC" ]; then
  _spcd_out="$(python3 "$SPC" --selftest </dev/null 2>&1)"; _spcd_rc=$?
  case "$_spcd_rc" in
    0) : ;;
    *) bold "=== G-AZ#drill . the caller census can still go red ==="
       printf '%s\n' "$_spcd_out" | grep -E 'FAIL|failure' | sed 's/^/       /'
       WARNS+=("G-AZ#drill: shared-path-callers --selftest failed (rc $_spcd_rc) -- G-AZ above ran on a census that can no longer be shown to tell a guarded refusal from an unguarded one, or a sys.exit(0) from a refusal. Run: python3 ~/Scripts/shared-path-callers.py --selftest") ;;
  esac
else
  bold "=== G-AZ#drill . the caller census can still go red ==="
  WARNS+=("G-AZ#drill CANNOT VERIFY: $SPC is missing -- G-AZ above could not run either. Restore: git -C ~/Scripts checkout -- shared-path-callers.py")
fi

# -- G-AW#drill . the census can still go red (its own fixture-only selftest) --------------
gate_ran "G-AW#drill"
if [ -x "$DC" ]; then
  _dcd_out="$(bash "$DC" --selftest 2>&1)"; _dcd_rc=$?
  case "$_dcd_rc" in
    0) : ;;
    *) bold "=== G-AW#drill . the drill census can still go red ==="
       printf '%s\n' "$_dcd_out" | grep -E '^  FAIL|passed' | sed 's/^/       /'
       FAILS+=("G-AW#drill: drill-census.sh failed its own controls (rc $_dcd_rc) -- G-AW above ran on an instrument that cannot prove it would flag an orphan. Run: bash ~/Scripts/drill-census.sh --selftest") ;;
  esac
else
  FAILS+=("G-AW#drill CANNOT VERIFY: $DC missing -- G-AW ran uncontrolled this session")
fi


# The N/A ledger is printed in BOTH verdicts, above them, so a reader can tell "did not apply"
# from "did not run" without reading the whole transcript back.
if [ "${#NA[@]}" -gt 0 ]; then
  printf '\n  -- checks that DID NOT APPLY to this session (subject absent, not unverified) --\n'
  printf '  n/a %s\n' "${NA[@]}"
  printf '\n'
fi

# -- ROLL CALL · emitted before the verdict, so BOTH exits leave one behind -------------
# A sidecar written only on the pass path would be missing from exactly the runs anyone
# would want to read it for.
_GATE_ROLL_TSV="$(gate_rollcall_emit)"
if [ -n "$_GATE_ROLL_TSV" ] && [ -s "$_GATE_ROLL_TSV" ]; then
  # Name the judgment tally on the same line. The whole point of declaring 19 prose steps is
  # that "nothing witnessed them" becomes a NUMBER a reader sees at every wrap instead of a
  # silence nobody can quote. Read straight off the sidecar this run just wrote -- deriving
  # it from anything else would be the rehearsal problem all over again.
  if [ "$QUIET" -ne 1 ]; then
    # `read` into three names, NOT `set --`: this is 3000 lines into a script whose argv was
    # parsed at the top, and silently rewriting $@ to publish a statistic is the kind of
    # convenience that comes back as somebody else's bug three sessions from now.
    _grj_n=0; _grj_w=0; _grj_d=0; _grj_x=0
    LC_ALL=C awk -F'\t' '!/^#/ && ($2=="WITNESSED"||$2=="DECLARED"||$2=="UNWITNESSED"||$2=="UNWITNESSABLE"){n++}
                          !/^#/ && $2=="WITNESSED"{w++}
                          !/^#/ && $2=="DECLARED"{d++}
                          !/^#/ && $2=="UNWITNESSABLE"{x++}
                          END{printf "%d %d %d %d\n", n+0, w+0, d+0, x+0}' "$_GATE_ROLL_TSV" 2>/dev/null \
      | { read -r _grj_n _grj_w _grj_d _grj_x
          echo "  roll call: $_GATE_ROLL_TSV (read it: gate-selfcheck.sh --roll-call)"
          if [ "${_grj_n:-0}" -gt 0 ]; then
            echo "  judgment: $_grj_n prose step(s) declared -- $_grj_w witnessed, $_grj_d self-declared, $(( _grj_n - _grj_w - _grj_d - _grj_x )) with no evidence either way (not a red; it IS the measurement), $_grj_x unwitnessable by construction"
          fi; }
  fi
elif [ "${GATE_ROLLCALL_LOADED:-0}" -eq 0 ]; then
  # THE INSTRUMENT IS ABSENT, not merely unlucky. G-AV's drill passing proves the roll call
  # WORKS; it does not prove THIS RUN RECORDED ANYTHING, and confusing those two is the
  # substitution this whole session is about. A wrap with no roll call must say so out loud,
  # because the sidecar is what the next box-coverage census will read as fact.
  FAILS+=("G-AV CANNOT VERIFY: this run produced NO roll call -- gate-rollcall.sh could not be loaded from $_GATE_ROLLCALL_LIB, so gate_ran was a no-op and nothing recorded which checks ran. The drill passing does not cover this: it proves the library works, not that this run used it. Restore it: git -C ~/code/darwin-mac-ops checkout -- gate-rollcall.sh")
else
  # Loaded but the write did not land -- an ENVIRONMENT problem (unwritable cache dir, full
  # disk), not a missing check. WARN, deliberately: the roll call is an observer, and an
  # observer that fails a wrap over a full disk is a control whose only exits are vandalism
  # or dishonesty. Drill control 14 holds this line, so do not "upgrade" it to a FAIL.
  WARNS+=("G-AV: the roll call loaded but wrote no sidecar this run (is ${GATE_ROLLCALL_DIR:-$HOME/.cache/gate-rollcall} writable?). The checks all ran; nothing recorded WHICH, so this run cannot feed gate-coverage.sh.")
fi

if gate_verdict_is_pass; then
  bold "GATE SELF-CHECK: PASS ✅  (no uncommitted/unpushed work — now the human-judgment half)"
  # The gate RANGE in the triad below was a COPY, and it rotted to "G-A->G-Z" while the gate
  # documented through G-AE — six letters stale, in the one paragraph a wrapping session actually
  # reads. G-L#35b exists to catch exactly this, but it never looked here: gate-selfcheck.sh is
  # not one of the four front doors it scans, and adding it would cry wolf on this file's own
  # historical comments ("G-A..R/P rot..."). So DERIVE it, same as _gate_ver below. Eighth
  # instance of the COPIED-not-DERIVED family, and the second one found inside its own detector.
  if [ -n "${MAXG:-}" ]; then _grange="G-A->G-$MAXG"; else _grange="G-A->? (could not read $CANON_GATE)"; fi

  # --- the definition of done, ABOVE the triad (pitchingMachine-5, 2026-08-15) ---------------
  # The triad asks "did we capture everything / what did we learn / what did we leave better".
  # All three are questions about the session. NONE of them asks the one question that decides
  # whether the session should have happened at all: was any of it on the path to done? So the
  # line goes above them, where it frames the answers instead of competing with them.
  # Silent outside a handoff repo -- handoff_gate.py --dod exits 2 and prints nothing.
  if [ -x "$HOME/Scripts/handoff-kit/handoff_gate.py" ] \
     && [ -n "${GATE_START_REPO:-}" ] \
     && [ -f "$GATE_START_REPO/docs/HANDOFF.md" ]; then
    _dod="$(cd "$GATE_START_REPO" && python3 "$HOME/Scripts/handoff-kit/handoff_gate.py" --dod 2>/dev/null || true)"
    if [ -n "$_dod" ]; then
      printf '\n  ── What this repo says DONE looks like ──\n' >&2
      printf '%s\n' "$_dod" | sed 's/^/  /' >&2
      printf '  Answer the triad against THAT line. Work that is not on the path to it is\n' >&2
      printf '  drift, no matter how well it was done.\n' >&2
    fi
  fi

  cat <<'TRIAD' | sed "s/@@GRANGE@@/$_grange/" >&2

  ── The self-review triad — answer IN WRITING before any handoff (even if Jason never asked) ──
  The trigger is the work winding down, not Jason's reminder. He is human and will forget; you won't.
  1. Did we capture EVERYTHING we did today for a zero-memory future Opus? every change, its real
     path, how to undo it — enough to reconstruct today from the docs alone.            (-> G-A)
  2. What did we learn the hard way that is NOT written down yet? anything that cost >~2 tool calls
     (a trap, a quirk, a confirmed fact) goes into the LUT/lessons corpus NOW.           (-> G-B / G-N)
  3. What ONE thing makes the next Opus's life easier than ours was — and did we ADD it THIS pass?
     a sharper prompt, a script, a cached LUT, a new gate check. "I looked hard and genuinely found
     nothing" is a LEGAL, celebrated answer — but it must be rare, and you must say WHY.  (-> G-G)
  4. EPSILON: how many reversible calls did you make WITHOUT asking Jason? Name them, each
     with its undo. ZERO is not a clean record, it is an UNMEASURED one -- a greedy policy
     never learns, and caution that costs nothing becomes the default. Say what you asked
     permission for, or quietly did not do, that a one-line undo would have answered.
     Log as you go:  ~/Scripts/epsilon log "<what>" --undo "<how>"    (-> ~/Scripts/epsilon)
  Any "not yet" is a BLOCKER: fix the doc gap before handing off. Full gate: ~/Desktop/downloads/HANDOFF-GATE.md (@@GRANGE@@).
  COWORK ONLY (interactive Jason session): if THIS session's milestone is CLEARED, emit NO handoff -- say 'cleared for takeoff' (the ABSENCE is the done-signal; a handoff means real work remains). HANDOFF-GATE §G-F (version printed below). Autonomous DJ sessions: always hand off.
TRIAD

  # braatzMail-119: question 4 asks for a number, so the gate PRODUCES the number rather
  # than trusting the session to remember. An unmeasured exhortation is a decoration --
  # this whole session was about that. Identity resolves the same way the roster does.
  _eps_who="${GATE_ROSTER_WHO:-${DARLISH_SESSION:-}}"
  if [ -x "$HOME/Scripts/epsilon" ]; then
    if [ -n "$_eps_who" ]; then
      _eps_n="$(python3 "$HOME/Scripts/epsilon" count --who "$_eps_who" 2>/dev/null)"
    else
      _eps_n="$(python3 "$HOME/Scripts/epsilon" count 2>/dev/null)"
    fi
    [ -n "$_eps_n" ] || _eps_n="?"
    if [ "$_eps_n" = "0" ]; then
      printf "  EPSILON: %s unasked reversible call(s) logged for %s -- that is UNMEASURED,\n" \
             "$_eps_n" "${_eps_who:-this board}" >&2
      printf "  not clean. Answer question 4 in writing before you hand off.\n" >&2
    else
      printf "  EPSILON: %s unasked reversible call(s) logged for %s. Carry them, with their\n" \
             "$_eps_n" "${_eps_who:-this board}" >&2
      printf "  undos, into the handoff:  ~/Scripts/epsilon report\n" >&2
    fi
  else
    # G-AI caught this block on its first run: no else branch, so if the ledger went missing
    # the whole EPSILON check would VANISH SILENTLY -- an instrument that stops reporting and
    # says nothing, which is the exact defect this session existed to hunt. A watcher has
    # THREE states that must not collapse into two: saw-a-number, could-not-look, did-not-run.
    # An unreadable ledger is UNKNOWN, never zero.
    printf "  EPSILON: CANNOT VERIFY -- ~/Scripts/epsilon is missing or not executable, so\n" >&2
    printf "  the unasked-reversible-call count could not be produced. That is UNKNOWN, not\n" >&2
    printf "  zero. Answer triad question 4 by hand, and say so in the handoff.\n" >&2
  fi
  # Version is DERIVED from the canonical doc header, never hardcoded -- see
  # global lesson "a number copied into prose rots". Fourth instance was this very line.
  _gate_ver="$(grep -m1 -oE 'Version [0-9]+\.[0-9]+' "$CANON_GATE" 2>/dev/null || true)"
  echo "  gate version in force: ${_gate_ver:-UNKNOWN (could not read $CANON_GATE header)}"
  echo ""
  echo "  ── handoff-lint (write-side, report-only — added 2026-07-14) ──"
  "$HOME/Scripts/handoff-lint.sh" 2>/dev/null | sed 's/^/  /'
  echo "  (public-reachability of any cloud-facing endpoint: ~/Scripts/probe-public.sh <url>)"
  exit 0
else
  if [ "${#SKIPPED[@]}" -gt 0 ]; then
    bold "GATE SELF-CHECK: FAIL ❌  (${#FAILS[@]} issue(s), ${#SKIPPED[@]} check(s) NEVER RAN)"
    printf '\n  ── checks that DID NOT RUN, because an upstream step could not verify ──\n'
    printf '  ! %s\n' "${SKIPPED[@]}"
    printf '  A check that never ran is not a check that passed, and the blocker it is hiding is\n'
    printf '  usually one step below the warning. Give the upstream step what it asked for and\n'
    printf '  run the gate again before you believe any of this.\n\n'
  else
    bold "GATE SELF-CHECK: FAIL ❌  (${#FAILS[@]} issue(s) — fix before writing the handoff)"
  fi
  if [ "${#FAILS[@]}" -gt 0 ]; then
    printf '  - %s\n' "${FAILS[@]}"
  fi
  exit 1
fi
