---
name: ui-verify
description: Verify a visual change with before/after screenshots. Use before editing components, styles, layouts or templates, or when the user asks to check how the UI looks.
---

# UI Verification Procedure

Capture **before** first: once the code is edited, that state is gone.

## 1. Before editing

1. List the pages and states the change affects. Capture only those; images
   cost tokens.
2. Start the app with the dev command in `specs/principles.md`.
3. Run `node .claude/skills/ui-verify/screenshot.mjs before <base-url> /path ...`.
   It saves mobile (390px) and desktop (1440px) images to
   `.claude/ui-verify/before/` (gitignored).

If Playwright is missing, ask before installing it, or use a browser tool you
already have. For pages behind a login or states that need clicks, use a browser
tool too. If the edit was already made, capture "before" from a worktree of the
base branch. A new page has no "before"; say so.

## 2. After editing

1. Run the same command with `after`, using the same pages and data.
2. Read each before/after pair and check:
   - the requested change is there, at both widths;
   - nothing overflows, overlaps, is cut off or lost contrast;
   - nothing else on the page changed.
3. Fix problems and capture `after` again.

## 3. Report

- List the pages, widths and states compared, and what changed.
- State what was not checked. Screenshots do not prove interactions, animation,
  keyboard use or screen reader support.
- In the PR, fill in the `## Screenshots` section with both sets of images. `gh`
  cannot upload images, so give the user the file paths to drag in. CI fails a
  UI change without them (`claude/scripts/check-ui-evidence.sh`).
