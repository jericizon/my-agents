# Repository Guidelines

## Project Structure & Module Organization
This repository manages the agent skills catalog: upstream mirrors, local overrides, and one generated runtime tree.

- `forks/`: upstream mirror clones, gitignored and managed by `sync-agents.sh`.
  - `forks/superpowers-fork/`: mirror of `obra/superpowers` (primary skill source, 15 skills).
  - `forks/ui-ux-fork/`: mirror of `nextlevelbuilder/ui-ux-pro-max-skill`; only names in `UI_UX_SKILL_ALLOWLIST` (currently `ui-ux-pro-max`) are imported from `.claude/skills/`.
- `custom/skills/`: editable local skills and overrides copied into the generated tree last (wins all name conflicts). `using-my-skills`, the single meta-skill entry point, lives here. Project-specific skills may be grouped one level down (e.g. `custom/skills/<project>/<skill>/`); sync flattens every directory holding a `SKILL.md` into the generated tree by basename, so group dirs never reach the runtime and duplicate basenames fail the sync. Private or client-specific skills must NOT live here — use a private mirror instead, declared in `private-mirrors.conf` (gitignored; see `private-mirrors.conf.example`). Remote URLs are cloned into `forks/`, refreshed best-effort (an unreachable mirror only warns), and copied into the tree. Local paths whose skills subdir exists are live sources: their skills are symlinked, so edits apply to every runtime instantly with no sync run — only adding a brand-new skill directory requires one sync. Never commit private client content to this public repository.
- `superpowers-agents/skills/`: generated merge target, gitignored — never edit by hand.
- `shared/rules/global_rules.md`, `shared/policy/TASK_CONTINUITY.md`: canonical global rules and the Universal AI Coding Agent Policy, symlinked into each harness config on sync.
- `sync-agents.sh`: the only maintenance entrypoint (clone/refresh mirrors → rebuild generated tree → relink runtime paths, rules, policy → install git hooks).
- `lib/reliability.sh`: shared bash helpers sourced by `sync-agents.sh` and `quota-recovery-controller.sh` (structured events, jittered backoff, locks, alerts, abort boundary). Source only; no side effects.
- `hooks/`: tracked git hook sources (`post-merge` re-runs `./sync-agents.sh` after `git pull`; `post-rewrite` covers `git pull --rebase`). Sync links them into `.git/hooks` — they activate after the first sync on a clone.
- `quota-recovery-controller.sh`, `tests/`, `docs/`, `tasks/`, `.superpowers/`.
- `~/Workspace/_shared/<project>` (or `~/workspace/_shared/<project>`): central root for generated artifacts (specs, plans, QA reports, `.superpowers/` state). Created by `sync-agents.sh`; new generated content goes there — not into this repo — resolved per the Shared Workspace Artifacts contract in `shared/rules/global_rules.md`.

Keep new skills in `custom/skills/<skill-name>/SKILL.md` — or `custom/skills/<group>/<skill-name>/SKILL.md` for project-specific ones — and mirror the existing folder pattern.

## Build, Test, and Development Commands
Run from repository root unless noted.

- `./sync-agents.sh`: refreshes upstream mirrors, rebuilds `superpowers-agents/skills`, refreshes `~/.agents`, `~/.claude/skills`, per-skill links into `~/.codex/skills` + `~/.gemini/skills`, global rules links, and the policy link.
- `bash tests/test-reliability-lib.sh`: shared reliability helpers (backoff, locks, alerts, abort boundary).
- `bash tests/test-sync-agents-reliability.sh`: sync retries, timeouts, lock, atomic rebuild, idempotent re-run (offline, fake git).
- `bash tests/test-quota-recovery-controller.sh`: recovery controller state transitions, retry accounting, duplicate guard, alerts.
- `bash forks/superpowers-fork/tests/claude-code/run-skill-tests.sh`: upstream core skill tests (`--integration` for slower coverage).

## Coding Style & Naming Conventions
- Shell: use `#!/usr/bin/env bash` and strict mode (`set -e` or `set -euo pipefail`).
- Indentation: 2 spaces for Markdown lists, 4 spaces for shell continuation blocks.
- Skill folders: kebab-case names (example: `systematic-debugging`).
- Required entrypoint: `SKILL.md` in each skill directory.
- Script names: verb-first kebab-case (`sync-agents.sh`, `run-skill-tests.sh`).

## Implementation Rules
- Before changing code, scan the relevant codebase paths and confirm the target code exists.
- When creating or modifying code, make it reusable by default.
- Prefer the smallest reusable change that matches current patterns.
- Avoid new abstractions unless existing repetition proves they are needed.
- Choose simple code over clever code; no overengineering.
- Make persistent skill edits under `custom/skills`, never under `superpowers-agents/skills` (regenerated) or inside the upstream mirror dirs (reset `--hard` on every sync).

## Testing Guidelines
- Prefer targeted tests first, then integration tests before PR.
- Keep test filenames explicit: `test-<behavior>.sh` or `<component>.test.js`.
- For shell test changes, run the matching script under `tests/` and capture pass/fail output in PR notes.

## Commit & Pull Request Guidelines
Use Conventional Commits.

- Commit format: `type(scope): summary` (example: `feat(skills): add qa-testing override`).
- Keep commits focused by concern (setup scripts, skills, tests, docs).
- PRs should include: purpose, changed paths, test commands run, and rollback notes for symlink-affecting changes.
- Include screenshots only when UI/docs rendering behavior changed.
