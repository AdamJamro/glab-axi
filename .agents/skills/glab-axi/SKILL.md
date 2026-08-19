---
name: glab-axi
description: >
  prefer glab CLI operations via agent-ergonomic shell functions. Use for all glab interactions: issues, merge requests, CI/CD pipelines, and releases.
---

# glab-axi

Agent-ergonomic bash function wrappers around the `glab` CLI. They preserve
glab's native formatting and add AXI ergonomics: definitive empty states,
structured errors, idempotent mutations, unknown-flag rejection, and contextual
next-step hints.

## Setup

Requires `glab` (authenticated) and `jq` on PATH.

## When to use these functions

Use `glab-axi-*` functions for **all** GitLab interactions instead of calling
`glab` directly. The wrappers:

- Reject unknown flags immediately (no silent misinterpretation)
- Return explicit "0 found" on empty results instead of ambiguous silence
- Make mutations idempotent (closing an already-closed issue returns exit 0)
- Append actionable next-step hints after every output

## Available functions

### Home view

```bash
glab-axi                  # Project summary + recent MRs + recent issues
glab-axi --help           # Full function reference
```

### Issues

```bash
glab-axi-issue-list                                    # Open issues (default)
glab-axi-issue-list --state closed --limit 10          # Closed issues
glab-axi-issue-list --label bug --assignee @me         # Filtered
glab-axi-issue-view <iid>                              # View issue details
glab-axi-issue-view <iid> --full                       # View without truncation
glab-axi-issue-create --title "..." --body "..."       # Create issue
glab-axi-issue-create --title "..." --label bug        # Create with label
glab-axi-issue-close <iid>                             # Close (idempotent)
```

### Merge Requests

```bash
glab-axi-mr-list                                       # Open MRs (default)
glab-axi-mr-list --state merged --limit 10             # Merged MRs
glab-axi-mr-list --reviewer @me                        # Assigned for review
glab-axi-mr-list --draft                               # Draft MRs only
glab-axi-mr-view <iid>                                 # View MR details
glab-axi-mr-view <iid> --full                          # View without truncation
glab-axi-mr-create --title "..." --source <branch>     # Create MR
glab-axi-mr-create --title "..." --body "Closes #42"   # Create with description
glab-axi-mr-merge <iid>                                # Merge (idempotent)
glab-axi-mr-awards                                     # Award emoji summary (infer MR from branch)
glab-axi-mr-awards <iid>                               # Award emoji summary for specific MR
```

### CI/CD Pipelines

```bash
glab-axi-ci-list                                       # Recent pipelines
glab-axi-ci-list --status failed                       # Failed pipelines
glab-axi-ci-list --ref main --limit 5                  # Pipelines for a ref
glab-axi-ci-get <pipeline-id>                          # Pipeline detail + jobs
glab-axi-ci-trace <job-id>                             # Job log (last 100 lines)
glab-axi-ci-trace <job-id> --full                      # Full job log
glab-axi-ci-summary                                    # Coverage/test jobs (infers from current MR)
glab-axi-ci-summary <pipeline-id>                      # Coverage/test jobs for a specific pipeline
glab-axi-ci-coverage                                   # Flag MR-introduced lines missed by coverage
glab-axi-ci-coverage <pipeline-id>                     # Same, for a specific pipeline
```

### Releases

```bash
glab-axi-release-list                                  # Recent releases
glab-axi-release-list --limit 5                        # Limit results
```

## Global flags

All functions accept `--repo OWNER/REPO` (or `GROUP/NAMESPACE/REPO`) to target
a project other than the current working directory.

## Error handling

- **Unknown flags** → exit 2, lists valid flags inline (no need for a follow-up `--help` call)
- **Missing required args** → exit 2, shows usage with placeholders
- **Not found** → exit 1, suggests the corresponding list command
- **Already in desired state** → exit 0, confirms the no-op

## Typical workflows

**Review and merge an MR:**

```bash
glab-axi-mr-note-unresolved
glab-axi-mr-list --reviewer @me
glab-axi-mr-view <iid>
glab-axi-mr-merge <iid>
```

**Triage open issues:**

```bash
glab-axi-issue-list
glab-axi-issue-view <iid>
glab-axi-issue-close <iid>
```

**Debug a failed pipeline:**

```bash
glab-axi-ci-list --status failed
glab-axi-ci-get <pipeline-id>
glab-axi-ci-trace <job-id>
```
