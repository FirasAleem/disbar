---
name: triage-issues
description: Triage Disbar's GitHub issues. Use when asked to check the latest issue, look at open issues, say whether a report is real or worth fixing, whether something is already fixed, or to draft a reply to an issue.
---

# Triage issues

Check each issue independently, say whether it's worth fixing, and get the reply and labels right. Run only when asked. Read `AGENTS.md` first, especially **GitHub replies**.

## 1. Scope

- "The latest issue": the newest open issue. "Open issues" / "anything worth fixing": every open issue. A number or link: that issue.
- Read each one in full, comments included: `gh issue view <n> --comments`. Open screenshots and attached logs.

## 2. Check it yourself

- **Don't take the reporter's diagnosis or proposed fix at face value.** Work out what is actually happening from the code, logs and system state, then compare it with their explanation.
- When the cause is unclear, or the fix would change the menu bar or Live Activity logic, get a blind second opinion. Give one reviewer (see `review-pr` for which) **only the issue text**, with no hints from your analysis. Report where its conclusions match yours and where they differ.
- **Is it already fixed?** Check `main` since the last tag (`git log $(git describe --tags --abbrev=0)..origin/main`), open branches, and open PRs, contributor PRs included. If a branch fixes it, name the branch and commit.
- **Reproduce** when it matters:
  - Read-only checks need no permission: code, `log show`/`log stream`, `defaults read`, `sw_vers`, `ps`.
  - **Anything that changes this Mac's state needs approval first.** That includes `killall MenuBarAgent`, writing Control Center or `com.apple.universalaccess` preferences, and toggling permissions or Disbar's installed copy. If you can run the command yourself, ask and wait for approval or denial. If you can't run it (it needs sudo or clicks), give the exact command or steps and wait for the result.
  - For isolated runs, use the test copy described in `AGENTS.md` (a path containing `/build/`, a new bundle ID, re-signed ad hoc).

## 3. Report

Start with a table, then a short section per issue:

| Issue | Real? | Already fixed? | Priority | Effort | Recommendation |
|---|---|---|---|---|---|
| [#25](https://github.com/stuible/disbar/issues/25) title | Yes, reproduced | No | High | Small | Fix |

Each section covers what is actually going on, the evidence, how you'd fix it, and what still isn't proven. Separate what you verified from what you inferred.

## 4. Labels (apply without asking)

Keep issues labelled by this scheme. Create any missing label with `gh label create`. Remove labels that no longer apply, such as `needs info` once the info arrives.

| Group | Labels |
|---|---|
| Type | `bug`, `enhancement`, `question`, `documentation`, `localization` |
| Area | `menu bar icon`, `live activity`, `setup & permissions`, `install & updates` |
| Status | `needs info`, `confirmed`, `fixed in branch`, `awaiting confirmation` (fix shipped, reporter still needs to confirm), `duplicate`, `out of scope` |
| macOS | `macos-27.4` and similar, only for issues specific to one version |

When a label from this scheme turns out not to fit the project, say so and propose a change rather than inventing one-off labels. GitHub's defaults that aren't in the scheme (`good first issue`, `help wanted`, `invalid`, `wontfix`, `accessibility`) can be deleted once no issue uses them. Ask before deleting a label that's still in use.

## 5. Replies

Follow **GitHub replies** in `AGENTS.md`.

- **Post without asking:**
  - Acknowledging the report with a thank-you.
  - Asking for missing details: macOS build (`sw_vers`), Disbar version, whether Protection Override is allowed, how it was installed (DMG or Homebrew), and logs from `log show --last 15m --style compact --predicate 'subsystem == "com.stuible.Disbar"'`. Add `needs info`.
  - Asking a reporter to confirm a fix in a shipped release.
- **Draft for approval:** anything that states a diagnosis, commits to a fix or plan, gives a workaround, declines a request, or marks an issue as a duplicate.
- Never close an issue here. Issues close when the fix ships, through the `release` skill, or when the user says so.
- A request that's out of scope: thank them, say it's out of scope for now, and say whether it could become an option later. Draft it first.
