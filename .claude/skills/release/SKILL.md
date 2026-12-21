---
name: release
description: Prepare, publish and follow up a Disbar release. Use when asked about cutting a release, what a branch still doesn't address, whether it's ready to release, writing release notes, or replying to and closing issues and PRs after a release.
---

# Release

Read `AGENTS.md` and `docs/releasing.md` first. `docs/releasing.md` is the source of truth for the steps and the notes format. This skill adds when to stop and the follow-up after release.

The skill runs in three phases and **stops after phase 1**. The user tests the build, then says to merge and release.

## Phase 1: Prepare (stop at the end)

1. **What's in it, what's missing.**
   - List the changes since the last tag: `git log $(git describe --tags --abbrev=0)..HEAD`.
   - Map each change to the issue or PR it addresses.
   - List every open issue and PR, including PRs labelled `adopted` and adopt branches already merged.
   - Report what this branch addresses, what it partly addresses, and what it doesn't address. Ask which of the missing ones belong in this release.
2. **Version.** Update `CFBundleShortVersionString` in `Info.plist` and increment `CFBundleVersion`. If the release has grown beyond its name, say so; a `release/<version>` branch is renamed to match.
3. **Final review.** Run the `review-pr` skill on the branch: one reviewer, fixes, then a re-review by a different reviewer.
4. **Notes.** Write `scripts/notes/<version>.md` following `docs/releasing.md`:
   - Changes for users, with an issue link beside each.
   - Verified fixes kept separate from experimental ones.
   - Never say the update "arrives automatically".
   - A **Thank you** section built from the issue and PR discussions and the `Co-authored-by` trailers on this release's commits. Check each handle and say exactly how each person helped.

   Preview it with `python3 scripts/notes_to_html.py`.
5. **README.** Check it still describes the app accurately: compatibility, setup, permissions, behavior. Update it if not.
6. **Build to test.**
   - Run `scripts/test-pacing.sh` and `./build.sh`.
   - Quit every running Disbar, install to `/Applications`, open it, and confirm only that copy runs.
   - Give a manual checklist covering this release's changes.
   - Offer to install the previous release instead, so the user can test the Sparkle update to this one.
7. **Commit and open the PR** into `main`. The PR body links the issues and lists test results. Use no closing keywords.
8. **Go/no-go.** Say whether anything argues against releasing now. Then **stop**. Merging and publishing need the user's explicit go-ahead after they've tested.

## Phase 2: Merge and publish (only after the user says to)

Follow **Publish and verify** in `docs/releasing.md`:
- Merge the PR.
- Make `main` up to date and clean.
- Run `./scripts/release.sh`.
- Verify the tag, asset hashes, appcast and cask.

The signing, notary and Sparkle credentials are in the keychain, so don't ask for them. If notarytool says the `disbar-notary` profile is missing, the Mac is probably locked: ask the user to unlock it, then retry. If publishing stops partway, check what is already live before resuming.

## Phase 3: Follow up (without asking)

Write in the voice from **GitHub replies** in `AGENTS.md`, and link the release.

- **Issues the release fixes:** thank the reporter by handle and anyone who helped. Explain the fix in a sentence or two, link the release, and invite them to say if it's still happening. Then close the issue.
- **Experimental fixes:** say what was tested and what wasn't, ask the reporter to try it and confirm, label the issue `awaiting confirmation`, and leave it open.
- **PRs labelled `adopted` that shipped:** thank the author, say what was used and how it changed, mention the co-author credit, link the release, and close the PR.
- **Update labels:** remove `fixed in branch`, and add `awaiting confirmation` where needed.
- Report every comment posted and every issue or PR closed, with links.
