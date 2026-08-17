<h1 align="center">glab-axi</h1>

<h3 align="center">Agent-ergonomic GitLab CLI wrappers following the <a href="https://github.com/kunchenguid/axi">AXI principles</a>.</h3>

Thin bash function wrappers around the official [`glab`](https://gitlab.com/gitlab-org/cli) CLI. They preserve glab's native formatting and add AXI ergonomics: definitive empty states, structured errors, idempotent mutations, unknown-flag rejection, and contextual next-step hints.

## Quick Start

```bash
source /path/to/glab-axi/register_glab_axi.sh
```

Requires [`glab`](https://gitlab.com/gitlab-org/cli) (authenticated) and `jq` on PATH.

link any skill to your `CLAUDE.md` or `AGENTS.md` according to your liking

## Available Functions

| Function | What it does |
| --- | --- |
| `glab-axi` | Home view: project info + recent MRs + recent issues |
| `glab-axi-issue-list` | List issues (default: open) |
| `glab-axi-issue-view` | View a single issue |
| `glab-axi-issue-create` | Create an issue |
| `glab-axi-issue-close` | Close an issue (idempotent) |
| `glab-axi-mr-list` | List merge requests (default: open) |
| `glab-axi-mr-view` | View a single merge request |
| `glab-axi-mr-create` | Create a merge request |
| `glab-axi-mr-merge` | Merge a merge request (idempotent) |
| `glab-axi-ci-list` | List CI/CD pipelines |
| `glab-axi-ci-get` | View a pipeline and its jobs |
| `glab-axi-ci-trace` | Get job log (truncated by default) |
| `glab-axi-release-list` | List releases |

## Usage Examples

### Issues

```bash
glab-axi-issue-list                                    # Open issues (default)
glab-axi-issue-list --state closed --limit 10          # Closed issues
glab-axi-issue-list --label bug --assignee @me         # Filtered
glab-axi-issue-view 42                                 # View issue details
glab-axi-issue-view 42 --full                          # View without truncation
glab-axi-issue-create --title "..." --body "..."       # Create issue
glab-axi-issue-close 42                                # Close (idempotent)
```

### Merge Requests

```bash
glab-axi-mr-list                                       # Open MRs (default)
glab-axi-mr-list --state merged --limit 10             # Merged MRs
glab-axi-mr-list --reviewer @me                        # Assigned for review
glab-axi-mr-view 99                                    # View MR details
glab-axi-mr-view 99 --full                             # View without truncation
glab-axi-mr-create --title "..." --source feature/auth # Create MR
glab-axi-mr-merge 99                                   # Merge (idempotent)
```

### CI/CD Pipelines

```bash
glab-axi-ci-list                                       # Recent pipelines
glab-axi-ci-list --status failed                       # Failed pipelines
glab-axi-ci-get 12345                                  # Pipeline detail + jobs
glab-axi-ci-trace 67890                                # Job log (last 100 lines)
glab-axi-ci-trace 67890 --full                         # Full job log
```

### Releases

```bash
glab-axi-release-list                                  # Recent releases
glab-axi-release-list --limit 5                        # Limit results
```

## Global Flags

All functions accept `--repo OWNER/REPO` (or `GROUP/NAMESPACE/REPO`) to target a project other than the current working directory.

## AXI Ergonomics

These wrappers follow the [AXI design principles](https://github.com/kunchenguid/axi):

- **Token-efficient output** — compact formatting, no wasted tokens
- **Definitive empty states** — explicit "0 results" instead of ambiguous silence
- **Structured errors & exit codes** — unknown flags rejected immediately (exit 2), not-found errors suggest the corresponding list command (exit 1), already-in-desired-state returns exit 0
- **Idempotent mutations** — closing a closed issue or merging a merged MR succeeds silently
- **Content truncation** — large output (e.g. job logs) truncated by default with `--full` escape hatch
- **Contextual disclosure** — next-step hints appended after every output

## Error Handling

| Condition | Exit code | Behavior |
| --- | --- | --- |
| Unknown flag | 2 | Lists valid flags inline |
| Missing required arg | 2 | Shows usage with placeholders |
| Not found | 1 | Suggests the corresponding list command |
| Already in desired state | 0 | Confirms the no-op |

## Links

- [AXI: Agent eXperience Interface](https://github.com/kunchenguid/axi) — the 10 design principles
- [`glab` CLI](https://gitlab.com/gitlab-org/cli) — the official GitLab CLI this wraps
- [AXI Skill](.agents/skills/glab-axi/SKILL.md) — the bundled agent skill
