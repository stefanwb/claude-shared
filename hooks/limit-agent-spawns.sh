#!/usr/bin/env bash
# limit-agent-spawns.sh — Claude Code PreToolUse hook.
#
# Caps the number of subagents Claude may spawn per session (default 2) and
# requires explicit approval before any Workflow run (a single Workflow can
# spawn a dozen agents). Denies past the cap with a reason that tells Claude to
# stop and ask. A hook "ask" decision is silently downgraded to "allow" in auto
# and bypassPermissions modes, so "deny" is the only decision that holds there.
#
# The claude-shared plugin registers it via hooks/hooks.json (matcher
# "Agent|Workflow"). Without the plugin, register it in settings.json with
# the same matcher.
# Requires: bash 3.2+ (macOS /bin/bash works), jq. Uses flock (util-linux)
# when present; falls back to a mkdir spin lock on hosts without it (macOS).
#
# Spawns of the claude-shared:tech-lead reviewer do not count toward that cap:
# a PR/MR review the user asked for is already approved. The hook cannot tell a
# requested review from another use, so it gives every tech-lead spawn its own,
# separate cap (default 3) to stop a reviewer fan-out.
#
# Override the cap globally:      CLAUDE_AGENT_SPAWN_LIMIT=4
# Raise the cap for one session:  echo 4 > <state-dir>/agent-spawns.allow
# Reviewer cap: CLAUDE_REVIEW_SPAWN_LIMIT=5 globally, or
#   echo 5 > <state-dir>/agent-reviews.allow for one session.
#   The denial message prints the exact path. Run it via `! echo ...` in the
#   prompt, or let Claude run it only after you approved in the conversation.
set -euo pipefail

limit="${CLAUDE_AGENT_SPAWN_LIMIT:-2}"
review_limit="${CLAUDE_REVIEW_SPAWN_LIMIT:-3}"
input="$(cat)"

tool="$(printf '%s' "$input" | jq -r '.tool_name // empty')"
session="$(printf '%s' "$input" | jq -r '.session_id // "unknown"')"
# scratchpad_dir is per session (Claude Code >= 2.1.257); fall back to a
# session-keyed temp dir on older versions.
state_dir="$(printf '%s' "$input" | jq -r '.scratchpad_dir // empty')"
[ -n "$state_dir" ] || state_dir="${TMPDIR:-/tmp}/claude-agent-cap/${session}"
mkdir -p "$state_dir"

count_file="$state_dir/agent-spawns.count"
allow_file="$state_dir/agent-spawns.allow"
lock_path="$state_dir/agent-spawns.lock"
review_count_file="$state_dir/agent-reviews.count"
review_allow_file="$state_dir/agent-reviews.allow"

deny() {
  jq -n --arg reason "$1" '{
    hookSpecificOutput: {
      hookEventName: "PreToolUse",
      permissionDecision: "deny",
      permissionDecisionReason: $reason
    }
  }'
  exit 0
}

# Print the first line of a file, or nothing if the file is missing.
first_line() {
  [ -f "$1" ] || return 0
  head -n 1 "$1"
}

# Parallel Agent calls fire this hook concurrently; serialise the counter update.
# flock is released automatically when the process exits. Note: `mkdir` is not
# atomic on Docker overlay filesystems, so the mkdir fallback is only for hosts
# without flock.
if command -v flock >/dev/null 2>&1; then
  exec 9>"$lock_path"
  flock -w 5 9 || true
else
  i=0
  while [ "$i" -lt 50 ]; do
    if mkdir "$lock_path" 2>/dev/null; then break; fi
    sleep 0.1
    i=$((i + 1))
  done
  trap 'rmdir "$lock_path" 2>/dev/null || true' EXIT
fi

count="$(first_line "$count_file")"
count="${count:-0}"
cap="$(first_line "$allow_file")"
cap="${cap:-$limit}"

approve_hint="If the user approves in this conversation, raise the session cap with: echo <new-cap> > $allow_file — then retry. Do not run that command without the user's approval."

case "$tool" in
  Workflow)
    # A Workflow is a multi-agent fan-out; it is never covered by the default cap.
    if [ ! -f "$allow_file" ]; then
      deny "Workflow runs spawn many agents and need the user's explicit approval first. Stop and ask. $approve_hint"
    fi
    ;;
  Agent)
    subagent="$(printf '%s' "$input" | jq -r '.tool_input.subagent_type // empty')"
    if [ "$subagent" = "claude-shared:tech-lead" ]; then
      reviews="$(first_line "$review_count_file")"
      reviews="${reviews:-0}"
      review_cap="$(first_line "$review_allow_file")"
      review_cap="${review_cap:-$review_limit}"
      if [ $((reviews + 1)) -gt "$review_cap" ]; then
        deny "Reviewer spawn limit reached: $reviews of $review_cap tech-lead reviewers already spawned this session. A review is one reviewer; do not fan out. Stop and ask the user for explicit approval before spawning more. If the user approves in this conversation, raise the reviewer cap with: echo <new-cap> > $review_allow_file — then retry. Do not run that command without the user's approval."
      fi
      printf '%s\n' "$((reviews + 1))" > "$review_count_file"
      exit 0
    fi
    next=$((count + 1))
    if [ "$next" -gt "$cap" ]; then
      deny "Agent spawn limit reached: $count of $cap subagents already spawned this session. Stop and ask the user for explicit approval before spawning more. $approve_hint"
    fi
    printf '%s\n' "$next" > "$count_file"
    ;;
esac

# No decision printed: fall through to the normal permission flow.
exit 0
