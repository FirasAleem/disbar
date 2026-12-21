---
name: adopt-pr
description: Take a contributor's PR, or an idea from another project such as NoLive, into Disbar on its own branch. Improve it, credit the author on every commit that uses their work, and track it for the release. Use when asked to adopt, fold in, integrate or take over a PR, or to borrow a feature from another project.
---

# Adopt a contributor's work

Keep the best of someone's PR, make it better, and make sure they get the credit. Read `AGENTS.md` first, especially **GitHub replies**.

## 1. Before starting

- Run the `review-pr` skill on the PR first, unless that was just done in this conversation. Its security step comes first: never build a contributor's branch without first reading their changes to `build.sh`, `scripts/` or `Vendor/`.
- **For a PR, note:**
  - the author's GitHub login, and the name and noreply address for the trailer: `gh api users/<login> --jq '"\(.name // .login) <\(.id)+\(.login)@users.noreply.github.com>"'`;
  - the issues it relates to;
  - anyone else in the discussion who helped, such as testers or people who pointed to the idea.
- **For another project's idea** (NoLive, Protectionless and similar): check its license before reusing any code. Prefer writing the idea yourself over copying code. If code is copied, keep its license notice. Note the project's URL and the contributors whose work informed the change.

## 2. Branch

- Create a new branch from an up-to-date `main`, named `adopt/<pr-number>-<short-slug>` (or `adopt/<project>-<slug>`). Each adoption gets its own branch.
- If a release branch is open, also check that the work merges cleanly with it and still behaves correctly there. Report any conflicts instead of resolving them in the release branch.

## 3. Bring it in and improve it

- Keep what the review found good. Change what it found wrong. Leave out what isn't worth keeping, such as unrelated reformatting or deleted doc comments.
- Follow `AGENTS.md` conventions, and the `swiftui-pro` and `swift-concurrency` skills.
- Run `scripts/test-pacing.sh` and `./build.sh`. Add tests where the change touches logic that is already tested.

## 4. Credit

- **Every commit that uses their code or their idea** ends with a trailer:
  `Co-authored-by: Name <id+login@users.noreply.github.com>`
  This applies even when you rewrote the code from their idea. For another project's idea, name the project and link it in the commit body. Add a `Co-authored-by` trailer only for people whose code you used.
- No AI or Claude attribution anywhere.
- **Open a PR from the adopt branch into `main`.** The body says what was adopted from whom (`Adopts #<n> by @login`), what changed from their version and why, which issues it relates to, and the test results. **Don't** use closing keywords (`Fixes #`, `Closes #`). The original PR and its issues close when the release ships.
- **Add the `adopted` label to the original PR** (create the label if it doesn't exist). The `release` skill uses it to find PRs to close with a thank-you. Leave the original PR open.

## 5. Test handoff

Quit every running Disbar, install the build to `/Applications`, open it, and confirm only that copy is running. Give the user a short manual checklist for this change. Merging is the user's decision: stop here with the PR link, the credit you recorded, and what still needs checking by hand.
