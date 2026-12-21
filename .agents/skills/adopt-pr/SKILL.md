---
name: adopt-pr
description: Take a contributor's PR, or an idea from another project such as NoLive, into Disbar on its own branch. Improve it, credit the author on every commit that uses their work, and track it for the release. Use whenever the user wants to adopt, fold in, integrate, take over or "use the good parts of" a PR, or to borrow a feature or approach from another project.
---

# Adopt a contributor's work

Keep the best of someone's work, make it better, and make sure they get the credit. Read `AGENTS.md` first, especially **GitHub replies**.

Credit matters a great deal here: the user once rewrote history after a release so a contributor would show on the commit that used their idea. Get it right the first time.

## 1. Before starting

- **Review first.** Run the `review-pr` skill on the PR, unless that was just done in this conversation. Its security step comes first: never build a contributor's branch without first reading their changes to `build.sh`, `scripts/` or `Vendor/`.
- **For a PR, note:**
  - the author's trailer, from `scripts/coauthor.sh <login>`;
  - the related issues;
  - anyone else who helped, such as testers or people who pointed to the idea. They go in the release notes.
- **For another project's idea** (NoLive, Protectionless and similar):
  - Check the license before reusing any code. Prefer writing the idea yourself over copying.
  - If code is copied, keep its license notice.
  - Note the project's URL and the contributors whose work informed the change.

## 2. Branch

- Create a new branch from an up-to-date `main`, named `adopt/<pr-number>-<short-slug>` (or `adopt/<project>-<slug>`). Each adoption gets its own branch, so it can be reviewed and shipped on its own.
- If a release branch is open, also check that the work merges cleanly with it and still behaves correctly there. Report any conflicts instead of resolving them in the release branch.

## 3. Bring it in and improve it

- Keep what the review found good. Change what it found wrong. Leave out what isn't worth keeping, such as unrelated reformatting or deleted doc comments.
- Follow `AGENTS.md` conventions and the `swiftui-pro` and `swift-concurrency` skills. Add tests where the change touches logic that is already tested.
- Run `scripts/test-pacing.sh` and `./build.sh`, and quote the results.

## 4. Credit

- **Every commit that uses their code or their idea** ends with the trailer from `scripts/coauthor.sh`. This applies even when you rewrote the code from their idea. For another project's idea, name and link the project in the commit body. Add a trailer only for people whose code you used.
- **No AI or Claude attribution** anywhere.
- **Open a PR from the adopt branch into `main`.** The body covers:
  - what was adopted from whom (`Adopts #<n> by @login`);
  - what changed from their version and why;
  - the related issues;
  - the test results.

  **Don't use closing keywords** (`Fixes #`, `Closes #`). The original PR and its issues close when the release ships, with a thank-you.
- **Add the `adopted` label to the original PR** (create it if needed) and leave the PR open. The `release` skill uses the label to find PRs to close.

## 5. Test handoff

Hand over the build with `scripts/install-test-build.sh` and write a short manual checklist for this change. Keep a note of how it was tested: the release's closing comment on their PR says so.

Merging is the user's decision. Stop with:
- the PR link;
- the trailer and credit you recorded;
- the test results;
- what still needs checking by hand.

When the branch is merged or dropped, delete the `pr-<n>` ref and any worktree you created for it.
