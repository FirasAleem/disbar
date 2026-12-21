---
name: review-pr
description: Review a Disbar pull request or branch. Use for a contributor's PR ("what do you think of this PR?", "is this a good fix?") and for the user's own branches before merging or releasing ("review this", "one more code review", "have someone review the changes").
---

# Review a PR or branch

Find real problems and check every one before reporting it. Then fix them (own work) or recommend what to do (contributor work). Read `AGENTS.md` first.

## 1. Target

- **A PR number or link:** `gh pr view <n> --comments` and `gh pr diff <n>`. Note who wrote it. A PR not opened by @stuible is a contributor PR.
- **No target:** the current branch against `main`, uncommitted changes included.
- **Check out a contributor's code locally** with `git fetch origin pull/<n>/head:pr-<n>` (a worktree is fine). Don't push to their branch.

## 2. Read it yourself first

- **Contributor PRs:** is the problem real, and is this a good way to solve it? Is there a simpler or more native way? Check the claim the way `triage-issues` checks an issue.
- **Anything a reviewer would miss without context:**
  - Changes unrelated to the stated purpose: deleted doc comments, reformatting, renames, rewritten English text.
  - Breaks with `AGENTS.md` structure: one type per file, feature folders, view pieces as `View` structs, and the file list in `scripts/test-pacing.sh`.
  - Whether it's the current Apple-recommended way. Use the `swiftui-pro` and `swift-concurrency` skills.
  - Risk. Could this change behavior or bring back an old bug? The menu bar pacing, the allowlist writes, the Live Activity hidden-clients list, onboarding gating and file access are the sensitive areas.
- **Security, for contributor PRs:** read every change to `build.sh`, `scripts/`, `Info.plist`, entitlements, the Sparkle setup and `Vendor/` *before* building. `build.sh` signs with the Developer ID certificate, and `scripts/release.sh` uses the notary and Sparkle keys. If any of those files changed, stop and show the user the diff before running anything.

## 3. One independent reviewer

Delegate to **one** reviewer: Neon (medium), Astra (low) or Opus (medium). Any of them is fine. If the one you pick is unavailable or fails, use another. In T3 Code use `delegate_task` (check `orchestrator_capabilities` first); elsewhere use whatever subagent tool exists.

Give the reviewer:
- the target (PR number, or base and head commits; for unpushed work, paste the patch);
- what the change is meant to do, and your own notes from step 2;
- these rules:
  - Read `AGENTS.md`.
  - Report only problems you can tie to a concrete failure scenario: inputs or state, then the wrong result.
  - Rank them by impact.
  - Run `scripts/test-pacing.sh` and `./build.sh` (for a contributor PR, only after step 2's security check).
  - Don't edit files, commit, or touch the installed app, its permissions or system preferences.

## 4. Check the findings yourself

Check each finding against the code. Classify it as **fix** or **skip**, and give a one-line reason for every skip, because the user will ask why. Drop findings you can't confirm, and say you dropped them.

## 5. Then

**The user's own branch:**
1. Fix everything classified as fix, plus anything you found in step 2.
2. Re-review the fixes with a **different reviewer from the first**, giving it the original brief, the earlier findings and the fixes. Repeat until nothing new comes up.
3. Run `scripts/test-pacing.sh` and `./build.sh`.
4. **Hand over a build to test:** quit every running Disbar, install with `ditto build/Disbar.app /Applications/Disbar.app`, open it, and confirm only that copy runs (`pgrep -fl Disbar`). Add a short manual checklist covering what changed. If the change is about missing permissions, also offer a separate test copy, as in `AGENTS.md`.
5. Don't commit unless asked.

**A contributor's PR:** give a verdict.
- **Adopt** (use the `adopt-pr` skill): the idea is right, but it needs work you'd rather do yourself, or it overlaps other work in progress.
- **Ask for changes:** self-contained work the contributor can reasonably finish, such as a localization or a docs PR. Draft a review comment listing each requested change and why, in the voice from **GitHub replies**. Show it to the user before posting.
- **Merge as is:** rare. Still needs a test build on this Mac.
- **Decline:** draft a kind explanation.

Finish with: the verdict, the checked findings (fix or skip, with reasons), the risk assessment, and the reply to post.
