---
name: parallel-implement
description: Implement work with parallel subagents, either several specs or backlog items at once (one git worktree each) or one item split into independent parts, then report the result for the user to review. Never commits, merges or pushes. Use when implementing a single spec whose tasks fall into groups that touch different files, or when the user says "implement all of these in parallel", "use subagents", "N agents at a time", "implement the next N specs", or hands over a list of approved items to build together.
---

# Parallel implement

You coordinate; subagents build. Keep your own context small: no file dumps,
only each agent's short report.

**Never commit, merge or push in this skill**, neither you nor the agents. An
approved spec, or the call to this skill, is not a request to commit. Finished
work stays uncommitted in its worktree until the user asks.

For several items, follow steps 1-5. For one item, follow
[Splitting one item](#splitting-one-item). In a batch, an item's agent does not
split it further.

## 1. Plan the batch

- List the items (ID, one-line goal). Every item needs an Approved spec or a
  quick-track backlog item (see the `implement-spec` skill). Add missing backlog
  items now, in the main checkout, with IDs from `Next ID` in `specs/backlog.md`.
  Only you assign IDs: agents in separate worktrees would pick the same one.
- Give items that touch the same files to one agent, or run them one after
  another. Parallel agents must not edit the same file, except the shared files
  in `specs/`.
- Give an item that needs another item's code to the same agent, after it.
  Nothing reaches the main branch during the batch, so a separate worktree would
  not have that code.
- Never run two items in parallel that change the same database schema or
  infrastructure. Agents only prepare such changes; the user approves applying
  them.
- Concurrency: the number the user gave, otherwise 3 at a time. Start the next
  item when one finishes.
- Show the plan (items, grouping, concurrency) in a few lines. Wait for a yes
  only if grouping changed what the user asked for or an item isn't approved yet.

## 2. Create the worktrees

One per agent, from the main checkout:

```bash
git worktree add .claude/worktrees/T-<id>-<slug> -b <type>/T-<id>-<slug>
```

A worktree starts from the last commit. If a spec is uncommitted, copy it into
the worktree.

## 3. Start the agents

Start one `general-purpose` agent per worktree, in the background, all in the
same message up to the concurrency limit. Don't set `isolation: "worktree"`: the
worktree already exists. Every prompt includes this block, filled in:

```
Task: T-<id> <title>. Spec: <path> (Approved) | backlog item: <full text>.
Worktree: <absolute path>, branch <branch>.
Rules:
- Work only in that worktree and use absolute paths. Don't create another one.
- Follow CLAUDE.md and the implement-spec skill. If the spec is ambiguous or has
  to change, stop and report; don't guess.
- Install dependencies in the worktree first if the checks need them.
- Run only the tests, lint and format checks for the files you touched. Don't run
  end-to-end tests, or anything that needs a shared port, database or device.
- Don't edit files outside your task; other agents work in parallel.
- When the checks pass, finish the item per implement-spec (changelog entry,
  archive the spec or remove the backlog item). Don't edit the Handoff section of
  progress.md, assign new IDs, or regenerate claude/docs/codebase-map.md.
- Leave every change uncommitted. Don't commit, merge, push or remove the worktree.
- Report in at most 10 lines: what was built, checks run and their results,
  anything not done, proposed follow-ups (without IDs), and wider tests to run.
```

## 4. Check each report

- Confirm the work exists: `git -C <worktree> status --short`.
- Failed checks or unfinished work: send it back with SendMessage. If it fails
  twice, report it as not finished.
- If an agent has a question about its spec, ask the user; the others carry on.

## 5. Finish the batch

- Add accepted follow-ups to `specs/backlog.md` in the main checkout with new
  IDs, and update the Handoff section of `specs/progress.md`.
- Report a table: ID · status (ready / failed / not finished) · branch ·
  worktree path · checks run · notes. Say that nothing is committed or merged,
  and list the wider tests still to run.
- Then stop. When the user asks to merge, do one branch at a time. Conflicts in
  `specs/` are expected: keep the entries from both sides. After the last merge,
  run `claude/scripts/codebase-map.sh`, then the full test suite once.

## Splitting one item

Split whenever the item has at least two parts that touch different files and
don't need each other's unfinished code, such as API, UI and docs. Don't ask
first; show the split in a few lines and start. Otherwise implement it without
splitting: small or tightly coupled work is slower and costs more when split.

1. **Plan.** Group the spec's tasks (or the backlog item's acceptance criteria)
   into parts. For each part list its tasks, the files it owns and how to verify
   it. No file belongs to two parts. Manifests, lockfiles, shared config and
   `specs/` belong to you.
2. **Worktree.** Use one worktree for the whole item, created as in step 2 unless
   you already work in one. All parts share it, so nothing needs merging.
3. **Groundwork first.** Do what several parts need (types, interfaces, schema,
   dependencies) yourself, and verify it before starting any agent.
4. **Run the parts in parallel**, at most 3 at a time unless the user gave a
   number. Use the prompt block from step 3 with these changes:
   - `Task:` names the part, its tasks and its acceptance criteria.
   - Add: "You own only these files: <list>. Other agents are editing other files
     in this same worktree. If you need a change elsewhere, stop and report it.
     Don't run git commands that change the worktree or index (stash, checkout,
     reset, add), or formatters on the whole repo."
   - Replace the "finish the item" rule with: "Don't edit `specs/`; report which
     tasks you verified and how."
5. **Integrate.** Check that `git status --short` shows only the expected files,
   connect the parts, then run the full checks once, alone. Send failures back to
   the agent that owns the file.
6. **Finish.** Tick the tasks you saw pass, complete the item per
   `implement-spec`, and report the parts, the checks and the worktree path.
   Leave everything uncommitted.
