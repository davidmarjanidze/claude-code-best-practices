# Changelog

All notable changes to this project are documented here.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versioning: [SemVer](https://semver.org/) (or date-only if unversioned).

<!--
- Record every item under "Unreleased" when it is completed, and reference its ID: "- Login form (T-012)".
- Use only the sections you need: Added, Changed, Deprecated, Removed, Fixed, Security.
- Prefix breaking changes with **BREAKING:** and DB/data migrations with **MIGRATION:**.
- On release, rename "Unreleased" to "[x.y.z] - YYYY-MM-DD" and add a new empty "Unreleased" above it.
- Append-only: never edit or delete released entries.
-->

## [Unreleased]

### Added

- Cost per task: the status line logs session cost by task ID, `cost-by-task.sh` reports it, and specs record `type` and `size` (T-002)
- Generated codebase map, checked in pre-commit and CI (T-003)
- `retro` finds repeated command sequences and proposes a script, skill or hook (T-004)
- `ui-verify` skill, and a CI check for before/after screenshots on UI changes (T-006)

### Changed

### Fixed

### Security

- Hook that blocks force pushes and destructive production database commands, and asks before `git reset --hard` and `git clean` (T-005)
