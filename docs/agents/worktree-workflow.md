# Worktree workflow

Substantial work is built in its own git worktree, so parallel agents don't step on each other.

## Enter

- Agent: the `EnterWorktree` tool, or a subagent with `isolation: "worktree"`.
- Human: `claude --worktree <feature-slug>`.

The branch is `worktree-<feature-slug>`.

## Bootstrap

`just setup` (`cd service && uv sync` + `lefthook install`). The `SessionStart` hook in `.claude/settings.json` runs it for `claude --worktree`; after `EnterWorktree` run `cd service && uv sync` yourself.

Parallel agents share `.git/hooks`: don't run `lefthook install` from inside an agent worktree.

## Ship

Build, verify ([quality-gate.md](quality-gate.md)), open a PR ([pull-requests.md](pull-requests.md)).

## Retire

Once the PR is open and pushed, remove the worktree:

- `EnterWorktree` agent: `ExitWorktree` with `action: "remove"`, `discard_changes: true` (the work is on the remote).
- `claude --worktree`: you're prompted on session exit.

Never retire an unpushed branch.

## Re-enter

```bash
git worktree list   # already there? reuse it
git worktree add ".claude/worktrees/<feature-slug>" "worktree-<feature-slug>"   # only when absent
```
