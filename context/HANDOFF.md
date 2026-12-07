# Agents and handoffs

## Roles

- Manager (main session): owns the task board, splits work, decides merges, talks to the owner.
- Feature agents (max 3 at once, `MAX_AGENTS` below): one task, one branch, one worktree, levels 1–2 only.
- Integration owner (one): merges reviewed branches into the integration ref, runs level 3, reports results. Only role allowed to dispatch level 3.
- Reviewer: reads the diff of a branch before integration (on demand, not always).

MAX_AGENTS = 3

## Rules

- Worktree per agent: `git -C /home/user/ledger worktree add /home/user/wt-<task> origin/claude/sleepy-albattani-bibb6n -b night/<task>`. Never edit `/home/user/ledger`.
- No two agents own the same files. The manager lists the files a task may touch in its brief.
- Migrations: the manager assigns the number.
- Never wait on CI in a loop. Dispatch, run one background watcher (`run_in_background`), end the turn. One watcher per agent.
- After the work is pushed and levels 1–2 pass, write the handoff and stop. Do not stay alive waiting for level 3.
- Briefs point to files; they never paste file contents or the history of the conversation.

## Brief template (manager to agent)

```
Task: <one sentence>
Branch/worktree: night/<task>, /home/user/wt-<task>
Read: CLAUDE.md, context/PROJECT_CONTEXT.md, <the 2–5 files that matter>
May touch: <files or folders>
Must not touch: <files owned by other agents>
Done when: <observable result>, level 1 clean, <engine suites> pass, which=build green
```

## Handoff template (agent to manager), under 30 lines

```
Branch / head:
What changed (files):
Level 1: ok/fail   Level 2: <suites, counts>   Mac build run: <id> <result>
Not verified:
Decisions the owner should know:
Next step:
```
