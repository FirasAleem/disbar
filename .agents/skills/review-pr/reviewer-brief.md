# Reviewer brief

Fill in the brackets and send the whole thing to the reviewer. It starts with no context, so everything it needs must be here.

```
You're reviewing a change to Disbar, a small macOS 27.3+ app (Swift 6, SwiftUI with AppKit, no Xcode project). Read AGENTS.md in the repository root first: it describes the code layout, conventions and how to build and test.

## The change
[What it's meant to do, and who wrote it. For a contributor PR: the problem it claims to solve.]

## What to review
[PR number, or base and head commits: `git diff --stat <base>..<head>`, `git diff <base>..<head>`. For uncommitted work, the patch is pasted below.]

## Context the main reviewer already has
[Notes from reading it first: unrelated changes, risky files, what the regression check found, decisions the maintainer has already made.]

## How to review
- Read-only. Don't edit files, commit, move HEAD or switch branches. If you need another revision, use a separate worktree. Don't touch /Applications/Disbar.app, its permissions or any system preferences, and don't kill MenuBarAgent.
- Review it yourself; don't start other reviewers or subagents.
- Run `scripts/test-pacing.sh` and `./build.sh` [contributor PR: only if the main reviewer cleared the build scripts], and report the actual result.
- Rank by risk, not by diff size: a two-line change to the menu bar pacing or the allowlist writes can matter more than a large UI change.
- For removed or rewritten logic, check its history (`git log -S '<removed line>'`, `git blame`) and say whether the change brings back a bug that was fixed before.
- Say which changed code no test covers.

## Report
- **Strengths:** what's done well, specifically. The maintainer uses this when thanking contributors.
- **Issues**, grouped as Critical (broken behavior, data loss, security), Important (should fix before merging) and Minor. For each: file:line, what's wrong, a concrete failure scenario (the inputs or state, then the wrong result), and how to fix it if it's not obvious. Leave out anything you can't tie to a concrete scenario.
- **Set aside:** every behavior you considered and decided not to report, one line each with the reason. The maintainer rules on each line, so don't drop anything silently. Write "none" if there's nothing.
- **Verdict:** ready to merge: yes, no, or with fixes, and one or two sentences on why.
```
