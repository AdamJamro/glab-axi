#!/usr/bin/env bash
# register_glab_axi.sh — Source this file to register glab-axi bash functions.
# Thin wrappers that preserve glab's native formatting and add AXI ergonomics:
# definitive empty states, structured errors, idempotent mutations, contextual
# help hints, and unknown-flag rejection.  Requires: glab, jq.
#
# Usage:
#   source /path/to/register_glab_axi.sh
#
# After sourcing, the following functions are available:
#   glab-axi                  — Home view: project context + open MRs + open issues
#   glab-axi-issue-list       — List issues (default: open)
#   glab-axi-issue-view       — View a single issue
#   glab-axi-issue-create     — Create an issue
#   glab-axi-issue-close      — Close an issue (idempotent)
#   glab-axi-mr-list          — List merge requests (default: open)
#   glab-axi-mr-view          — View a single merge request
#   glab-axi-mr-create        — Create a merge request
#   glab-axi-mr-merge         — Merge a merge request (idempotent)
#   glab-axi-mr-note-unresolved — List all unresolved notes on the infered merge request
#   glab-axi-mr-awards        — Summarise award emoji on a merge request
#   glab-axi-ci-list          — List pipelines
#   glab-axi-ci-get           — View a single pipeline and its jobs
#   glab-axi-ci-trace         — Get job log (truncated by default)
#   glab-axi-ci-summary       — Show coverage/test jobs for a pipeline
#   glab-axi-ci-coverage      — Flag MR-introduced lines missed by test coverage
#   glab-axi-release-list     — List releases

# NOTE: no `set -euo pipefail` — this file is sourced into the user's shell.

_glab_axi_bin() {
  local p
  p="$(readlink -f "${BASH_SOURCE[0]}" 2>/dev/null || realpath "${BASH_SOURCE[0]}" 2>/dev/null || echo "${BASH_SOURCE[0]}")"
  p="${p/#$HOME/\~}"
  echo "$p"
}

_glab_axi_check_deps() {
  local missing=()
  command -v glab >/dev/null 2>&1 || missing+=(glab)
  command -v jq   >/dev/null 2>&1 || missing+=(jq)
  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "error: missing dependencies: ${missing[*]}"
    echo "help: install ${missing[*]} and re-source this file"
    return 1
  fi
}

# ---------------------------------------------------------------------------
# Home view (compact TOON dashboard for ambient context)
# ---------------------------------------------------------------------------
glab-axi() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi — Agent-ergonomic GitLab CLI wrappers

Available functions:
  glab-axi              Home view: project info + recent MRs + recent issues
  glab-axi-issue-list   List issues          [--state open|closed|all] [--label <l>] [--limit <n>]
  glab-axi-issue-view   View issue           <iid> [--full]
  glab-axi-issue-create Create issue          --title "..." [--body "..."] [--label "..."]
  glab-axi-issue-close  Close issue           <iid>
  glab-axi-mr-list      List merge requests  [--state open|closed|merged|all] [--label <l>] [--limit <n>]
  glab-axi-mr-note-unresolved   List unresolved issues
  glab-axi-mr-view      View merge request   <iid> [--full]
  glab-axi-mr-create    Create merge request  --title "..." [--source <branch>] [--target <branch>]
  glab-axi-mr-merge     Merge MR              <iid>
  glab-axi-mr-awards    Summarise award emoji [<iid>]
  glab-axi-ci-list      List pipelines       [--status <s>] [--limit <n>]
  glab-axi-ci-get       View pipeline         <id>
  glab-axi-ci-trace     Job log               <job-id> [--full]
  glab-axi-ci-summary   Coverage/test jobs    [<pipeline-id>]
  glab-axi-ci-coverage  MR coverage gaps      [<pipeline-id>]
  glab-axi-release-list List releases        [--limit <n>]

Global: --repo OWNER/REPO to target a different project.
HELP
    return 0
  fi

  local repo_flag=""
  if [[ "${1:-}" == "--repo" ]]; then repo_flag="--repo $2"; fi

  local bin
  bin="$(_glab_axi_bin)"
  echo "bin: $bin"
  echo "description: Agent-ergonomic GitLab CLI wrappers around glab"

  local project_json
  project_json="$(glab api projects/:id $repo_flag 2>/dev/null)" || {
    echo "error: not in a GitLab project directory, or not authenticated"
    echo "help: run \`glab auth login\` then retry from a GitLab repo"
    return 1
  }

  local name path_ns default_branch
  name="$(echo "$project_json" | jq -r '.name')"
  path_ns="$(echo "$project_json" | jq -r '.path_with_namespace')"
  default_branch="$(echo "$project_json" | jq -r '.default_branch')"

  echo ""
  echo "project:"
  echo "  name: $name"
  echo "  path: $path_ns"
  echo "  default_branch: $default_branch"

  echo ""
  echo "--- open merge requests ---"
  glab mr list --per-page 5 $repo_flag 2>/dev/null || echo "open_mrs: 0 open merge requests"

  echo ""
  echo "--- open issues ---"
  glab issue list --per-page 5 $repo_flag 2>/dev/null || echo "open_issues: 0 open issues"

  echo ""
  echo "help[3]:"
  echo "  Run \`glab-axi-mr-list\` for all open merge requests"
  echo "  Run \`glab-axi-issue-list\` for all open issues"
  echo "  Run \`glab-axi-ci-list\` for recent pipelines"
}

# ---------------------------------------------------------------------------
# Issues
# ---------------------------------------------------------------------------
glab-axi-issue-list() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-issue-list — List project issues

Flags:
  --state <open|closed|all>   Filter by state (default: open)
  --label <name>              Filter by label (repeatable)
  --assignee <user>           Filter by assignee
  --limit <n>                 Max results (default: 50)
  --repo OWNER/REPO           Target a different project

Examples:
  glab-axi-issue-list
  glab-axi-issue-list --state closed --limit 10
  glab-axi-issue-list --label bug --assignee @me
HELP
    return 0
  fi

  local state="" label="" assignee="" limit=50 repo_flag=""
  local -a passthrough=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --state)    shift; state="$1";;
      --label)    shift; label="$1";;
      --assignee) shift; assignee="$1";;
      --limit)    shift; limit="$1";;
      --repo)     shift; repo_flag="--repo $1";;
      *) echo "error: unknown flag $1 for \`issue-list\`"; echo "help: valid flags: --state, --label, --assignee, --limit, --repo (--help always allowed)"; return 2;;
    esac
    shift
  done

  local -a glab_args=(--per-page "$limit")
  case "${state:-open}" in
    open)   ;;
    closed) glab_args+=(--closed);;
    all)    glab_args+=(--all);;
    *)      glab_args+=(--closed);; # unknown states fall back to closed
  esac
  [[ -n "$label" ]]    && glab_args+=(--label "$label")
  [[ -n "$assignee" ]] && glab_args+=(--assignee "$assignee")

  local output
  output="$(glab issue list "${glab_args[@]}" $repo_flag 2>&1)"
  local rc=$?

  if [[ $rc -ne 0 ]] || [[ -z "$output" ]] || echo "$output" | grep -qi "no open issues"; then
    echo "issues: 0 ${state:-open} issues found"
    echo ""
    echo "help[1]: Run \`glab-axi-issue-create --title \"...\" --body \"...\"\` to create one"
    return 0
  fi

  echo "$output"

  echo ""
  echo "help[2]:"
  echo "  Run \`glab-axi-issue-view <iid>\` to see full details"
  echo "  Run \`glab-axi-issue-close <iid>\` to close an issue"
}

glab-axi-issue-view() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-issue-view — View a single issue

Usage: glab-axi-issue-view <iid> [--full] [--repo OWNER/REPO]

Flags:
  --full          Show complete body without truncation
  --repo          Target a different project

Examples:
  glab-axi-issue-view 42
  glab-axi-issue-view 42 --full
HELP
    return 0
  fi

  local iid="" full=false repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --full) full=true;;
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) iid="$1";;
      *) echo "error: unknown flag $1 for \`issue-view\`"; echo "help: valid flags: --full, --repo (--help always allowed)"; return 2;;
    esac
    shift
  done

  if [[ -z "$iid" ]]; then
    echo "error: <iid> is required"
    echo "help: glab-axi-issue-view <iid> [--full]"
    return 2
  fi

  local output
  output="$(glab issue view "$iid" $repo_flag 2>&1)" || {
    echo "error: issue #$iid not found"
    echo "help: run \`glab-axi-issue-list\` to see available issues"
    return 1
  }

  echo "$output"

  echo ""
  local -a hints=()
  if echo "$output" | grep -qi "open"; then
    hints+=("Run \`glab-axi-issue-close $iid\` to close this issue")
  fi
  if [[ "$full" != true ]]; then
    hints+=("Run \`glab-axi-issue-view $iid --full\` to see complete body (untruncated)")
  fi
  if [[ ${#hints[@]} -gt 0 ]]; then
    echo "help[${#hints[@]}]:"
    for h in "${hints[@]}"; do echo "  $h"; done
  fi
}

glab-axi-issue-create() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-issue-create — Create a new issue

Flags:
  --title <string>   (required) Issue title
  --body <string>    Issue description
  --label <name>     Label (repeatable, comma-separated)
  --assignee <user>  Assignee username
  --repo OWNER/REPO  Target a different project

Examples:
  glab-axi-issue-create --title "Fix login bug" --body "Steps to reproduce..." --label bug
HELP
    return 0
  fi

  local title="" body="" label="" assignee="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --title)    shift; title="$1";;
      --body)     shift; body="$1";;
      --label)    shift; label="$1";;
      --assignee) shift; assignee="$1";;
      --repo)     shift; repo_flag="--repo $1";;
      *) echo "error: unknown flag $1 for \`issue-create\`"; echo "help: valid flags: --title, --body, --label, --assignee, --repo"; return 2;;
    esac
    shift
  done

  if [[ -z "$title" ]]; then
    echo "error: --title is required"
    echo "help: glab-axi-issue-create --title \"...\" [--body \"...\"] [--label \"...\"]"
    return 2
  fi

  local -a glab_args=(--title "$title" --no-editor)
  [[ -n "$body" ]]     && glab_args+=(--description "$body")
  [[ -n "$label" ]]    && glab_args+=(--label "$label")
  [[ -n "$assignee" ]] && glab_args+=(--assignee "$assignee")

  local output
  output="$(glab issue create "${glab_args[@]}" $repo_flag 2>&1)" || {
    echo "error: failed to create issue"
    echo "detail: $output"
    return 1
  }

  echo "$output"

  local url iid_num
  url="$(echo "$output" | grep -oP 'https://[^ ]+' | head -1)"
  iid_num="$(echo "$url" | grep -oP '\d+$')"

  echo ""
  echo "help[1]: Run \`glab-axi-issue-view ${iid_num:-<iid>}\` to see full details"
}

glab-axi-issue-close() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-issue-close — Close an issue (idempotent)

Usage: glab-axi-issue-close <iid> [--repo OWNER/REPO]

Examples:
  glab-axi-issue-close 42
HELP
    return 0
  fi

  local iid="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) iid="$1";;
      *) echo "error: unknown flag $1 for \`issue-close\`"; echo "help: valid flags: --repo"; return 2;;
    esac
    shift
  done

  if [[ -z "$iid" ]]; then
    echo "error: <iid> is required"
    echo "help: glab-axi-issue-close <iid>"
    return 2
  fi

  local current_state
  current_state="$(glab api "projects/:id/issues/$iid" $repo_flag 2>/dev/null | jq -r '.state')" || {
    echo "error: issue #$iid not found"
    return 1
  }

  if [[ "$current_state" == "closed" ]]; then
    echo "issue: #$iid already closed (no-op)"
    return 0
  fi

  glab issue close "$iid" $repo_flag 2>&1 || {
    echo "error: failed to close issue #$iid"
    return 1
  }

  echo ""
  echo "help[1]: Run \`glab-axi-issue-list\` to see remaining open issues"
}

# ---------------------------------------------------------------------------
# Merge Requests
# ---------------------------------------------------------------------------
glab-axi-mr-list() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-mr-list — List merge requests

Flags:
  --state <open|closed|merged|all>  Filter by state (default: open)
  --label <name>                    Filter by label
  --assignee <user>                 Filter by assignee
  --reviewer <user>                 Filter by reviewer
  --draft                           Show only draft MRs
  --limit <n>                       Max results (default: 50)
  --repo OWNER/REPO                 Target a different project

Examples:
  glab-axi-mr-list
  glab-axi-mr-list --state merged --limit 10
  glab-axi-mr-list --reviewer @me
HELP
    return 0
  fi

  local state="" label="" assignee="" reviewer="" draft="" limit=50 repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --state)    shift; state="$1";;
      --label)    shift; label="$1";;
      --assignee) shift; assignee="$1";;
      --reviewer) shift; reviewer="$1";;
      --draft)    draft="yes";;
      --limit)    shift; limit="$1";;
      --repo)     shift; repo_flag="--repo $1";;
      *) echo "error: unknown flag $1 for \`mr-list\`"; echo "help: valid flags: --state, --label, --assignee, --reviewer, --draft, --limit, --repo"; return 2;;
    esac
    shift
  done

  local -a glab_args=(--per-page "$limit")
  case "${state:-open}" in
    open)   ;;
    closed) glab_args+=(--closed);;
    merged) glab_args+=(--merged);;
    all)    glab_args+=(--all);;
  esac
  [[ -n "$label" ]]    && glab_args+=(--label "$label")
  [[ -n "$assignee" ]] && glab_args+=(--assignee "$assignee")
  [[ -n "$reviewer" ]] && glab_args+=(--reviewer "$reviewer")
  [[ -n "$draft" ]]    && glab_args+=(--draft)

  local output
  output="$(glab mr list "${glab_args[@]}" $repo_flag 2>&1)"
  local rc=$?

  if [[ $rc -ne 0 ]] || [[ -z "$output" ]] || echo "$output" | grep -qi "no open merge requests"; then
    echo "mrs: 0 ${state:-open} merge requests found"
    echo ""
    echo "help[1]: Run \`glab-axi-mr-create --title \"...\" --source <branch>\` to create one"
    return 0
  fi

  echo "$output"

  echo ""
  echo "help[2]:"
  echo "  Run \`glab-axi-mr-view <iid>\` for full details"
  echo "  Run \`glab-axi-mr-merge <iid>\` to merge a merge request"
}

glab-axi-mr-view() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-mr-view — View a single merge request

Usage: glab-axi-mr-view <iid> [--full] [--repo OWNER/REPO]

Flags:
  --full          Show complete description without truncation
  --repo          Target a different project

Examples:
  glab-axi-mr-view 99
  glab-axi-mr-view 99 --full
HELP
    return 0
  fi

  local iid="" full=false repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --full) full=true;;
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) iid="$1";;
      *) echo "error: unknown flag $1 for \`mr-view\`"; echo "help: valid flags: --full, --repo"; return 2;;
    esac
    shift
  done

  if [[ -z "$iid" ]]; then
    echo "error: <iid> is required"
    echo "help: glab-axi-mr-view <iid> [--full]"
    return 2
  fi

  local output
  output="$(glab mr view "$iid" $repo_flag 2>&1)" || {
    echo "error: merge request !$iid not found"
    echo "help: run \`glab-axi-mr-list\` to see available merge requests"
    return 1
  }

  echo "$output"

  echo ""
  local -a hints=()
  if echo "$output" | grep -qi "open"; then
    hints+=("Run \`glab-axi-mr-merge $iid\` to merge")
  fi
  if [[ "$full" != true ]]; then
    hints+=("Run \`glab-axi-mr-view $iid --full\` to see complete description")
  fi
  if [[ ${#hints[@]} -gt 0 ]]; then
    echo "help[${#hints[@]}]:"
    for h in "${hints[@]}"; do echo "  $h"; done
  fi
}

glab-axi-mr-create() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-mr-create — Create a merge request

Flags:
  --title <string>    (required) MR title
  --body <string>     MR description
  --source <branch>   Source branch (default: current branch)
  --target <branch>   Target branch (default: project default)
  --label <name>      Label (comma-separated)
  --assignee <user>   Assignee username
  --repo OWNER/REPO   Target a different project

Examples:
  glab-axi-mr-create --title "Add auth flow" --source feature/auth
  glab-axi-mr-create --title "Fix bug" --body "Closes #42" --label bugfix
HELP
    return 0
  fi

  local title="" body="" source_br="" target="" label="" assignee="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --title)    shift; title="$1";;
      --body)     shift; body="$1";;
      --source)   shift; source_br="$1";;
      --target)   shift; target="$1";;
      --label)    shift; label="$1";;
      --assignee) shift; assignee="$1";;
      --repo)     shift; repo_flag="--repo $1";;
      *) echo "error: unknown flag $1 for \`mr-create\`"; echo "help: valid flags: --title, --body, --source, --target, --label, --assignee, --repo"; return 2;;
    esac
    shift
  done

  if [[ -z "$title" ]]; then
    echo "error: --title is required"
    echo "help: glab-axi-mr-create --title \"...\" [--source <branch>] [--target <branch>]"
    return 2
  fi

  local -a glab_args=(--title "$title" --no-editor --yes)
  [[ -n "$body" ]]      && glab_args+=(--description "$body")
  [[ -n "$source_br" ]] && glab_args+=(--source-branch "$source_br")
  [[ -n "$target" ]]    && glab_args+=(--target-branch "$target")
  [[ -n "$label" ]]     && glab_args+=(--label "$label")
  [[ -n "$assignee" ]]  && glab_args+=(--assignee "$assignee")

  local output
  output="$(glab mr create "${glab_args[@]}" $repo_flag 2>&1)" || {
    echo "error: failed to create merge request"
    echo "detail: $output"
    return 1
  }

  echo "$output"

  local url iid_num
  url="$(echo "$output" | grep -oP 'https://[^ ]+' | head -1)"
  iid_num="$(echo "$url" | grep -oP '\d+$')"

  echo ""
  echo "help[1]: Run \`glab-axi-mr-view ${iid_num:-<iid>}\` to see full details"
}

glab-axi-mr-merge() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-mr-merge — Merge a merge request (idempotent)

Usage: glab-axi-mr-merge <iid> [--repo OWNER/REPO]

Examples:
  glab-axi-mr-merge 99
HELP
    return 0
  fi

  local iid="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) iid="$1";;
      *) echo "error: unknown flag $1 for \`mr-merge\`"; echo "help: valid flags: --repo"; return 2;;
    esac
    shift
  done

  if [[ -z "$iid" ]]; then
    echo "error: <iid> is required"
    echo "help: glab-axi-mr-merge <iid>"
    return 2
  fi

  local current_state
  current_state="$(glab api "projects/:id/merge_requests/$iid" $repo_flag 2>/dev/null | jq -r '.state')" || {
    echo "error: merge request !$iid not found"
    return 1
  }

  if [[ "$current_state" == "merged" ]]; then
    echo "mr: !$iid already merged (no-op)"
    return 0
  fi

  if [[ "$current_state" != "opened" ]]; then
    echo "error: merge request !$iid is $current_state, cannot merge"
    echo "help: only open merge requests can be merged"
    return 1
  fi

  glab mr merge "$iid" --yes $repo_flag 2>&1 || {
    echo "error: failed to merge !$iid"
    return 1
  }

  echo ""
  echo "help[1]: Run \`glab-axi-mr-list\` to see remaining open merge requests"
}



glab-axi-mr-note-unresolved() {
  glab mr note list --state unresolved -F json "$@" | jq -r '
    def nz: if . == 0 or . == null then null else . end;
    def loc:
      if .position == null then "general"
      else
        .position as $p
        | ($p.line_range.start // {}) as $st
        | ($p.line_range.end // {}) as $en
        | (($st.new_line | nz) // ($p.new_line | nz)) as $ns
        | (($st.old_line | nz) // ($p.old_line | nz)) as $os
        | (if $ns then [$p.new_path, $ns, ($en.new_line | nz)]
                  else [$p.old_path, $os, ($en.old_line | nz)] end) as [$f, $s, $e]
        | ($f // "?") + ":" + (($s // 0) | tostring)
          + (if $e and $e != $s then "-" + ($e | tostring) else "" end)
          + (if $ns then "" else " (old side)" end)
      end;
    "# " + (length | tostring) + " unresolved thread(s). Reply: glab mr note create --reply <id> -m \"...\"\n",
    (.[]
     | (.notes | map(select(.system | not))) as $n
     | "## " + .id[0:8] + "  " + ($n[0] | loc) + "\n"
       + ($n | map("- @" + .author.username + ": " + (.body | gsub("\n"; "\n  "))) | join("\n"))
       + "\n")
  '
}

glab-axi-mr-awards() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-mr-awards — Summarise award emoji on a merge request

Usage: glab-axi-mr-awards [<iid>] [--repo OWNER/REPO]

When <iid> is omitted, infers it from the current branch's open merge request.

Output: grouped emoji counts with usernames who awarded each.

Examples:
  glab-axi-mr-awards            # infer from current branch
  glab-axi-mr-awards 99
  glab-axi-mr-awards 99 --repo group/project
HELP
    return 0
  fi

  local iid="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) iid="$1";;
      *) echo "error: unknown flag $1 for \`mr-awards\`"; echo "help: valid flags: --repo (--help always allowed)"; return 2;;
    esac
    shift
  done

  if [[ -z "$iid" ]]; then
    local branch mr_json
    branch="$(git branch --show-current 2>/dev/null)" || {
      echo "error: not in a git repository (cannot infer MR)"
      echo "help: pass an MR iid explicitly: glab-axi-mr-awards <iid>"
      return 2
    }
    mr_json="$(glab api "projects/:id/merge_requests?source_branch=$branch&state=opened&per_page=1" $repo_flag 2>/dev/null)" || mr_json="[]"
    iid="$(echo "$mr_json" | jq -r '.[0].iid // empty')"
    if [[ -z "$iid" ]]; then
      echo "error: no open MR found for branch '$branch'"
      echo "help: pass an MR iid explicitly: glab-axi-mr-awards <iid>"
      return 1
    fi
    echo "inferred: MR !$iid from branch '$branch'"
    echo ""
  fi

  local awards_json
  awards_json="$(glab api "projects/:id/merge_requests/$iid/award_emoji" --paginate $repo_flag 2>/dev/null)" || {
    echo "error: could not fetch awards for MR !$iid"
    echo "help: run \`glab-axi-mr-view $iid\` to verify the MR exists"
    return 1
  }

  local total
  total="$(echo "$awards_json" | jq 'length')"

  if [[ "$total" -eq 0 ]]; then
    echo "awards: 0 award emoji on MR !$iid"
    echo ""
    echo "help[1]: Run \`glab-axi-mr-view $iid\` to see MR details"
    return 0
  fi

  echo "$awards_json" | jq -r --arg iid "$iid" '
    group_by(.name)
    | sort_by(-(length))
    | "awards[\(map(length) | add)] on MR !\($iid):\n"
      + (map(
          "  :\(.[0].name): x\(length)  \u2190 "
          + ([.[] | .user.username] | unique | map("@" + .) | join(", "))
        ) | join("\n"))
  '

  echo ""
  echo "help[2]:"
  echo "  Run \`glab-axi-mr-view $iid\` to see MR details"
  echo "  Run \`glab-axi-mr-note-unresolved\` to see unresolved discussions"
}


# ---------------------------------------------------------------------------
# CI/CD Pipelines
# ---------------------------------------------------------------------------
glab-axi-ci-list() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-ci-list — List CI/CD pipelines

Flags:
  --status <running|pending|success|failed|canceled>  Filter by status
  --ref <branch|tag>                                  Filter by ref
  --limit <n>                                         Max results (default: 20)
  --repo OWNER/REPO                                   Target a different project

Examples:
  glab-axi-ci-list
  glab-axi-ci-list --status failed
  glab-axi-ci-list --ref main --limit 5
HELP
    return 0
  fi

  local status="" ref="" limit=20 repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --status) shift; status="$1";;
      --ref)    shift; ref="$1";;
      --limit)  shift; limit="$1";;
      --repo)   shift; repo_flag="--repo $1";;
      *) echo "error: unknown flag $1 for \`ci-list\`"; echo "help: valid flags: --status, --ref, --limit, --repo"; return 2;;
    esac
    shift
  done

  local -a glab_args=(--per-page "$limit")
  [[ -n "$status" ]] && glab_args+=(--status "$status")
  [[ -n "$ref" ]]    && glab_args+=(--ref "$ref")

  local output
  output="$(glab ci list "${glab_args[@]}" $repo_flag 2>&1)"
  local rc=$?

  if [[ $rc -ne 0 ]] || [[ -z "$output" ]]; then
    echo "pipelines: 0 pipelines found${status:+ with status=$status}"
    return 0
  fi

  echo "$output"

  echo ""
  echo "help[1]: Run \`glab-axi-ci-get <pipeline-id>\` to see pipeline jobs"
}

glab-axi-ci-get() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-ci-get — View a pipeline and its jobs

Usage: glab-axi-ci-get <pipeline-id> [--repo OWNER/REPO]

Examples:
  glab-axi-ci-get 12345
HELP
    return 0
  fi

  local pipeline_id="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) pipeline_id="$1";;
      *) echo "error: unknown flag $1 for \`ci-get\`"; echo "help: valid flags: --repo"; return 2;;
    esac
    shift
  done

  if [[ -z "$pipeline_id" ]]; then
    echo "error: <pipeline-id> is required"
    echo "help: glab-axi-ci-get <pipeline-id>"
    return 2
  fi

  local output
  output="$(glab ci get --pipeline-id "$pipeline_id" $repo_flag 2>&1)" || {
    echo "error: pipeline $pipeline_id not found"
    echo "help: run \`glab-axi-ci-list\` to see available pipelines"
    return 1
  }

  echo "$output"

  # Also show jobs for this pipeline via the API
  local jobs_json jobs_count
  jobs_json="$(glab api "projects/:id/pipelines/$pipeline_id/jobs?per_page=50" $repo_flag 2>/dev/null)" || jobs_json="[]"
  jobs_count="$(echo "$jobs_json" | jq 'length')"

  if [[ "$jobs_count" -gt 0 ]]; then
    echo ""
    echo "jobs[$jobs_count]{id,name,stage,status,duration}:"
    echo "$jobs_json" | jq -r '.[] | "  \(.id),\(.name),\(.stage),\(.status),\(.duration // 0)s"'

    local failed
    failed="$(echo "$jobs_json" | jq '[.[] | select(.status == "failed")] | length')"
    if [[ "$failed" -gt 0 ]]; then
      echo ""
      echo "help[1]: Run \`glab-axi-ci-trace <job-id>\` to see failed job logs"
    fi
  fi
}

glab-axi-ci-trace() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-ci-trace — Get a CI/CD job log

Usage: glab-axi-ci-trace <job-id> [--full] [--repo OWNER/REPO]

Flags:
  --full          Show complete log (default: last 100 lines)
  --repo          Target a different project

Examples:
  glab-axi-ci-trace 67890
  glab-axi-ci-trace 67890 --full
HELP
    return 0
  fi

  local job_id="" full=false repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --full) full=true;;
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) job_id="$1";;
      *) echo "error: unknown flag $1 for \`ci-trace\`"; echo "help: valid flags: --full, --repo"; return 2;;
    esac
    shift
  done

  if [[ -z "$job_id" ]]; then
    echo "error: <job-id> is required"
    echo "help: glab-axi-ci-trace <job-id> [--full]"
    return 2
  fi

  local log
  log="$(glab api "projects/:id/jobs/$job_id/trace" $repo_flag 2>/dev/null)" || {
    echo "error: job $job_id log not found"
    echo "help: run \`glab-axi-ci-get <pipeline-id>\` to see available jobs"
    return 1
  }

  local total_lines
  total_lines="$(echo "$log" | wc -l)"

  if [[ "$full" == true || "$total_lines" -le 100 ]]; then
    echo "$log"
  else
    echo "$log" | tail -100
    echo ""
    echo "... (showing last 100 of $total_lines lines)"
    echo ""
    echo "help[1]: Run \`glab-axi-ci-trace $job_id --full\` to see complete log"
  fi
}

glab-axi-ci-summary() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-ci-summary — Show coverage/test jobs for a pipeline

Usage: glab-axi-ci-summary [<pipeline-id>] [--repo OWNER/REPO]

When <pipeline-id> is omitted, infers it from the current branch's open
merge request (uses the MR's head pipeline).

Lists jobs whose name contains "coverage" or "test", or that report a
coverage percentage.  Output: job name, status, and coverage value.

Examples:
  glab-axi-ci-summary                                 # infer from current MR
  glab-axi-ci-summary 1611405
  glab-axi-ci-summary 1611405 --repo group/project
HELP
    return 0
  fi

  local pipeline_id="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) pipeline_id="$1";;
      *) echo "error: unknown flag $1 for \`ci-summary\`"; echo "help: valid flags: --repo (--help always allowed)"; return 2;;
    esac
    shift
  done

  if [[ -z "$pipeline_id" ]]; then
    local branch mr_json mr_iid
    branch="$(git branch --show-current 2>/dev/null)" || {
      echo "error: not in a git repository (cannot infer pipeline)"
      echo "help: pass a pipeline id explicitly: glab-axi-ci-summary <pipeline-id>"
      return 2
    }
    mr_json="$(glab api "projects/:id/merge_requests?source_branch=$branch&state=opened&per_page=1" $repo_flag 2>/dev/null)" || mr_json="[]"
    mr_iid="$(echo "$mr_json" | jq -r '.[0].iid // empty')"
    if [[ -z "$mr_iid" ]]; then
      echo "error: no open MR found for branch '$branch'"
      echo "help: pass a pipeline id explicitly: glab-axi-ci-summary <pipeline-id>"
      return 1
    fi
    # the list endpoint omits head_pipeline; only the single-MR endpoint returns it
    mr_json="$(glab api "projects/:id/merge_requests/$mr_iid" $repo_flag 2>/dev/null)" || mr_json="{}"
    pipeline_id="$(echo "$mr_json" | jq -r '.head_pipeline.id // empty')"
    if [[ -z "$pipeline_id" ]]; then
      echo "error: MR !$mr_iid has no pipeline yet"
      echo "help: pass a pipeline id explicitly: glab-axi-ci-summary <pipeline-id>"
      return 1
    fi
    echo "inferred: pipeline $pipeline_id from MR !$mr_iid on branch '$branch'"
    echo ""
  fi

  local jobs_json
  jobs_json="$(glab api "projects/:id/pipelines/$pipeline_id/jobs" --paginate $repo_flag 2>/dev/null)" || {
    echo "error: could not fetch jobs for pipeline $pipeline_id"
    echo "help: run \`glab-axi-ci-list\` to see available pipelines"
    return 1
  }

  local output
  output="$(echo "$jobs_json" | jq -r '
    def pad(w): . + " " * ([0, w - length] | max);
    [ .[] | select(
        (.name | ascii_downcase | test("coverage|test"))
        or .coverage != null
    ) ]
    | if length == 0 then
        "coverage_jobs: 0 coverage/test jobs found"
      else
        "coverage_jobs[\(length)]:\n"
        + ( [ .[] | "\(.name | pad(40))  status=\(.status | pad(10))  coverage=\(.coverage // "n/a")" ] | join("\n") )
      end
  ')"

  echo "$output"

  local count
  count="$(echo "$jobs_json" | jq '[ .[] | select((.name | ascii_downcase | test("coverage|test")) or .coverage != null) ] | length')"

  echo ""
  if [[ "$count" -eq 0 ]]; then
    echo "help[1]: Run \`glab-axi-ci-get $pipeline_id\` to see all jobs in this pipeline"
  else
    echo "help[3]:"
    echo "  Run \`glab-axi-ci-trace <job-id>\` to see a job's log"
    echo "  Run \`glab-axi-ci-get $pipeline_id\` to see all jobs in this pipeline"
    echo "  Run \`glab-axi-ci-coverage\` to check coverage gaps introduced by this MR"
  fi
}

glab-axi-ci-coverage() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-ci-coverage — Flag MR-introduced lines missed by test coverage

Usage: glab-axi-ci-coverage [<pipeline-id>] [--repo OWNER/REPO]

Infers the current branch's open merge request. For every pipeline job that
reports a coverage percentage (i.e. not n/a), downloads its Cobertura
coverage report artifact (published via artifacts:reports:coverage_report)
and cross-references its missed (hits=0) lines against the lines the MR
itself added or changed.

When <pipeline-id> is omitted, uses the MR's head pipeline. The merge
request itself is always inferred from the current branch (needed to
compute the diff), even if a pipeline id is given explicitly.

Per coverage job, reports:
  - total missed lines in the coverage report
  - how many of those fall on lines this MR introduced/changed
  - the file:line list of MR-introduced misses (if any)

Note: GitLab only allows downloading report-only artifacts (coverage_report)
if the job also publishes them under artifacts:paths. If a job's report
can't be downloaded, this is reported per job instead of failing outright.

Examples:
  glab-axi-ci-coverage                                # infer MR + pipeline from current branch
  glab-axi-ci-coverage 1611405
  glab-axi-ci-coverage 1611405 --repo group/project
HELP
    return 0
  fi

  local pipeline_id="" repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --repo) shift; repo_flag="--repo $1";;
      [0-9]*) pipeline_id="$1";;
      *) echo "error: unknown flag $1 for \`ci-coverage\`"; echo "help: valid flags: --repo (--help always allowed)"; return 2;;
    esac
    shift
  done

  local branch mr_json mr_iid
  branch="$(git branch --show-current 2>/dev/null)" || {
    echo "error: not in a git repository (cannot infer merge request)"
    echo "help: run this from the MR's branch, or use \`glab-axi-ci-summary\` for a plain job list"
    return 2
  }
  mr_json="$(glab api "projects/:id/merge_requests?source_branch=$branch&state=opened&per_page=1" $repo_flag 2>/dev/null)" || mr_json="[]"
  mr_iid="$(echo "$mr_json" | jq -r '.[0].iid // empty')"
  if [[ -z "$mr_iid" ]]; then
    echo "error: no open MR found for branch '$branch'"
    echo "help: open an MR for this branch, or use \`glab-axi-ci-summary <pipeline-id>\` for a plain job list"
    return 1
  fi

  if [[ -z "$pipeline_id" ]]; then
    # the list endpoint used above omits head_pipeline; only the single-MR endpoint returns it
    local mr_detail_json
    mr_detail_json="$(glab api "projects/:id/merge_requests/$mr_iid" $repo_flag 2>/dev/null)" || mr_detail_json="{}"
    pipeline_id="$(echo "$mr_detail_json" | jq -r '.head_pipeline.id // empty')"
    if [[ -z "$pipeline_id" ]]; then
      echo "error: MR !$mr_iid has no pipeline yet"
      echo "help: pass a pipeline id explicitly: glab-axi-ci-coverage <pipeline-id>"
      return 1
    fi
  fi

  echo "inferred: MR !$mr_iid (branch '$branch'), pipeline $pipeline_id"
  echo ""

  local jobs_json coverage_jobs n_cov
  jobs_json="$(glab api "projects/:id/pipelines/$pipeline_id/jobs" --paginate $repo_flag 2>/dev/null)" || {
    echo "error: could not fetch jobs for pipeline $pipeline_id"
    echo "help: run \`glab-axi-ci-list\` to see available pipelines"
    return 1
  }
  coverage_jobs="$(echo "$jobs_json" | jq -c '[.[] | select(.coverage != null)]')"
  n_cov="$(echo "$coverage_jobs" | jq 'length')"

  if [[ "$n_cov" -eq 0 ]]; then
    echo "coverage_jobs: 0 jobs reported a coverage percentage"
    echo ""
    echo "help[1]: Run \`glab-axi-ci-summary $pipeline_id\` to see all coverage/test jobs"
    return 0
  fi

  # file -> [new-file line numbers this MR added/changed]
  local diffs_json added_lines_json
  diffs_json="$(glab api "projects/:id/merge_requests/$mr_iid/diffs" --paginate $repo_flag 2>/dev/null)" || diffs_json="[]"
  added_lines_json="$(echo "$diffs_json" | jq -c '
    def diff_added_lines:
      (.diff // "") as $d
      | ($d | split("\n")) as $lines
      | reduce $lines[] as $line ({nl: 0, added: []};
          if ($line | test("^@@ -[0-9]+(,[0-9]+)? \\+[0-9]+(,[0-9]+)? @@")) then
            .nl = ($line | capture("\\+(?<start>[0-9]+)").start | tonumber)
          elif ($line | startswith("+++ ")) or ($line | startswith("--- ")) or ($line | startswith("\\")) then
            .
          elif ($line | startswith("+")) then
            (.added += [.nl]) | (.nl += 1)
          elif ($line | startswith("-")) then
            .
          else
            .nl += 1
          end
        )
      | .added;
    [ .[] | select(.new_path != null and (.deleted_file // false) == false)
      | { (.new_path): diff_added_lines } ]
    | add // {}
  ')"

  local job_id job_name flagged_total=0 checked=0 skipped=0
  while IFS=$'\t' read -r job_id job_name; do
    echo "job: $job_name (id=$job_id)"

    local job_detail cobertura_filename
    job_detail="$(glab api "projects/:id/jobs/$job_id" $repo_flag 2>/dev/null)"
    cobertura_filename="$(echo "$job_detail" | jq -r '[(.artifacts // [])[] | select(.file_type == "cobertura") | .filename][0] // empty')"

    if [[ -z "$cobertura_filename" ]]; then
      echo "  coverage report: not available (no cobertura artifact published)"
      echo ""
      skipped=$((skipped + 1))
      continue
    fi

    local xml
    xml="$(glab api "projects/:id/jobs/$job_id/artifacts/$cobertura_filename" $repo_flag 2>/dev/null)"
    if [[ -z "$xml" || "$xml" != *"<"* ]]; then
      echo "  coverage report: could not download '$cobertura_filename'"
      echo "  help: publish it under artifacts:paths too (GitLab hides report-only artifacts)"
      echo ""
      skipped=$((skipped + 1))
      continue
    fi

    checked=$((checked + 1))
    local current_file="" current_added="" missed_count=0 flagged_count=0
    local -a flagged_lines=()
    while IFS= read -r xline; do
      if [[ "$xline" == *'<class '* ]]; then
        current_file="$(sed -n 's/.*filename="\([^"]*\)".*/\1/p' <<<"$xline")"
        current_added=" $(jq -r --arg f "$current_file" '
          to_entries[] | select(.key == $f or ($f | endswith(.key)) or (.key | endswith($f))) | .value[]?
        ' <<<"$added_lines_json" | tr '\n' ' ') "
      elif [[ "$xline" == *'<line '* && "$xline" == *'hits="0"'* ]]; then
        local lnum
        lnum="$(sed -n 's/.*number="\([0-9]*\)".*/\1/p' <<<"$xline")"
        [[ -z "$lnum" ]] && continue
        missed_count=$((missed_count + 1))
        if [[ "$current_added" == *" $lnum "* ]]; then
          flagged_count=$((flagged_count + 1))
          flagged_lines+=("$current_file:$lnum")
        fi
      fi
    done <<<"$xml"

    echo "  missed lines: $missed_count total, $flagged_count introduced by MR !$mr_iid"
    if [[ "$flagged_count" -gt 0 ]]; then
      echo "  flagged:"
      for fl in "${flagged_lines[@]}"; do echo "    $fl"; done
      flagged_total=$((flagged_total + flagged_count))
    fi
    echo ""
  done < <(echo "$coverage_jobs" | jq -r '.[] | "\(.id)\t\(.name)"')

  echo "summary: $n_cov coverage job(s), $checked report(s) analyzed, $skipped skipped, $flagged_total MR-introduced uncovered line(s)"

  echo ""
  if [[ "$flagged_total" -gt 0 ]]; then
    echo "help[1]: Run \`glab-axi-ci-trace <job-id>\` to inspect the failing job's log"
  else
    echo "help[1]: Run \`glab-axi-ci-summary $pipeline_id\` to see the raw coverage percentages"
  fi
}

# ---------------------------------------------------------------------------
# Releases
# ---------------------------------------------------------------------------
glab-axi-release-list() {
  _glab_axi_check_deps || return 1

  if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
    cat <<'HELP'
glab-axi-release-list — List releases

Flags:
  --limit <n>       Max results (default: 20)
  --repo OWNER/REPO Target a different project

Examples:
  glab-axi-release-list
  glab-axi-release-list --limit 5
HELP
    return 0
  fi

  local limit=20 repo_flag=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --limit) shift; limit="$1";;
      --repo)  shift; repo_flag="--repo $1";;
      *) echo "error: unknown flag $1 for \`release-list\`"; echo "help: valid flags: --limit, --repo"; return 2;;
    esac
    shift
  done

  local output
  output="$(glab release list --per-page "$limit" $repo_flag 2>&1)"
  local rc=$?

  if [[ $rc -ne 0 ]] || [[ -z "$output" ]]; then
    echo "releases: 0 releases found"
    return 0
  fi

  echo "$output"
}
