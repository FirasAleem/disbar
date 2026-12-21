# AGENTS.md: working on Disbar

Disbar is a small macOS 27.3+ (Apple Silicon) app that hides the **System & App Protection Override** Live Activity and its fallback menu bar icon without disabling SIP. It has no Dock or menu bar icon of its own: it runs invisibly and shows one window (onboarding, then settings) when it is opened.

This file and `CLAUDE.md` (a symlink to it) are tracked. `Design/` is gitignored and local. Release steps live in `docs/releasing.md`, design reference and the FigCraft workflow in `Design/README.md`.

## Codebase

| Path | What it is |
|---|---|
| `Sources/App/` | `DisbarMain` (`@main`) and `AppDelegate` (the single 500 pt `NSWindow`, `.titled, .closable, .miniaturizable`, title "Disbar", hosting `RootView`; menus including **Permissions…**; launch flow). `RootView` switches between `SetupView` and `MainView`. `AppModel` is the `@Observable` window state, polled while it's open; it tracks Control Center and Preferences access separately (`missingAccess`, `allowAccess()`). `Indicator`, `IndicatorAudience`, `TrustStore`: the indicator choice and the Trusted Apps list. `MenuBarHidingManager` starts and stops the background work. `FileAccess` (+ `OnlyTarget`): the two protected locations, access checks, and `request(_:)` Open panels that save security-scoped bookmarks (`restoreBookmarks()` at launch). `AppMover`, `LoginItemManager`, `UpdaterManager` (Sparkle), `Uninstaller`, `SystemSettingsLinks`, `AccessRelauncher` (reopens Disbar if macOS quits it while Full Disk Access is turned on, #19). `Notification.Name+Disbar`. |
| `Sources/Setup/` | The three-step setup assistant: `SetupView` (+ `SetupHeader`, `SetupFooter`), `WelcomeStep` (+ `WelcomeFeature`), `AccessStep` (an **Allow…** row per settings file via `AccessAllowControl`, the Protection Override steps in `NumberedSteps`, and Full Disk Access as a fallback in a disclosure), `ChooseStep`. |
| `Sources/MainWindow/` | The main grouped `Form` window. `MainView` composes `MainStatusHeader` (picks the `StatusHeader` from the model; titles are only "Disbar enabled/disabled"), `IndicatorSection` (`IndicatorPicker`, `IndicatorChoice`, `IndicatorThumbnail`), `GeneralSection`, `SelectedAppsSection` (Trusted Apps, with `AddRemoveBar`), and `MainFooter`. |
| `Sources/Components/` | Shared SwiftUI pieces: `FormRowLabel`, `IconTile`, `StatusDetail`, `FileAccessStatus`, `FitToContent`, `MenuBarGlyph`. |
| `Sources/MenuBarIcon/` | Hiding the fallback icon: `ControlCenterMenuBarHider` (when and how to flip, restart pacing, the log-based fallback without Protection Override), `ControlCenterAllowlist` (stateless reads and writes of Control Center's allowlist and AXVisualSupportAgent's visibility key, with backups for restore), `MenuBarPacing`, `RestartMonitor`. |
| `Sources/LiveActivity/` | Hiding Live Activities through the private `libAccessibility` API (`ProtectionOverrideManager`, `DetectedClient`; needs access to `com.apple.universalaccess`), the unified log (`LiveActivityLogWatcher`, `LogEvent`, `WakeSignals`), clients in use (`LiveActivityClientWatcher`, `DisplayInUseStateObserver`), `LiveActivityMode`. |
| `Tests/MenuBarPacing.swift` | Tests, run with `scripts/test-pacing.sh`. |
| `build.sh` | `swiftc` build (no Xcode project) of `Sources/*/*.swift` into `build/Disbar.app`. A new source folder must sit directly under `Sources/`. Fetches Sparkle into `Vendor/`. Signs with Developer ID, then Apple Development, then ad hoc. |
| `scripts/release.sh` | Notarize, DMG and zip, GitHub release, `appcast.xml`, Homebrew cask. Notes go in `scripts/notes/<version>.md`. |
| `scripts/install-test-build.sh`, `coauthor.sh`, `check-notes.sh` | Hand a build over for testing; print a contributor's `Co-authored-by` trailer; check release notes (and a PR body, with `--pr`) before publishing. |

- Swift 6 language mode, SwiftUI with AppKit, target `arm64-apple-macosx27.3`.
- Build: `./build.sh`. Run: `ditto build/Disbar.app /Applications/Disbar.app && open /Applications/Disbar.app`.
- Tests: `scripts/test-pacing.sh`.
- Testing setup without touching the installed app's permissions: copy the build to a path that contains `/build/` (AppMover skips only those; anything else moves itself into /Applications and trashes the real app), set a new `CFBundleIdentifier`, and re-sign ad hoc. macOS keeps a granted identity's file access even across re-signs, so each clean run needs a new bundle ID. Copies like this toggle the menu bar icon much more slowly than the Developer ID build in /Applications, so judge speed only with that build.
- The installed skills `swiftui-pro` and `swift-concurrency` (in `.agents/skills/`, from twostraws/SwiftUI-Agent-Skill and AvdLee/Swift-Concurrency-Agent-Skill, MIT, pinned in `skills-lock.json`) apply to Swift work.
- Structure: folders by feature directly under `Sources/`; one type per file, named after the type (extensions as `Type+Purpose.swift`); view pieces are their own `View` structs, not computed `some View` properties. `scripts/test-pacing.sh` lists the files it compiles, so add any new type those files use there too.

Conventions:
- Release notes never say the update "arrives automatically" or similar.
- No AI or Claude attribution in commits, PRs, or code.
- Commit only when asked. If on `main`, branch first.
- Changing this Mac's state (`killall MenuBarAgent`, writing Control Center or `com.apple.universalaccess` preferences, toggling permissions) needs the user's approval first. If you can't run the command yourself, give the user the exact command.
- To hand over a build for testing, run `scripts/install-test-build.sh`. It quits every running Disbar, installs the build to `/Applications`, opens it, and confirms only that copy runs. Pass another `.app` path to install that instead, such as the previous release.
- Evidence before claims: don't say something is fixed, passing, built or done without fresh output that shows it. Check a delegated agent's actual diff and output rather than its summary. A bug counts as fixed when its original symptom is gone, not when the code has changed.

## Skills for issues, PRs and releases

In `.agents/skills/`, where Codex and Gemini CLI find them. `.claude/skills/` holds a symlink to each one for Claude Code. Add a new skill to `.agents/skills/` and link it the same way. Agents that load neither folder can read the `SKILL.md` as instructions.

| Skill | Use it for |
|---|---|
| `triage-issues` | Checking issues: is it real, does it reproduce, is it already fixed. Priority table, labels, replies. |
| `review-pr` | Reviewing a contributor PR or your own branch, with one independent reviewer, checked findings, fixes, and a re-review by a different reviewer. |
| `adopt-pr` | Taking a contributor's PR or another project's idea onto its own branch, with `Co-authored-by` credit and the `adopted` label. |
| `release` | Preparing (stops for testing), then publishing, then replying to and closing issues and PRs. |

## GitHub replies

Replies on issues and PRs go out under the maintainer's account, so write them in the maintainer's voice:
- First person ("I've fixed…"), warm and brief. Open with thanks and the person's handle: "Thanks @name for…". An occasional ":)" is fine in a short reply.
- Plain language about what changed for them. Go technical only when the reporter did (for example, a contributor who wrote code).
- Link the release (`[Disbar 1.5.0](https://github.com/stuible/disbar/releases/tag/v1.5.0)`). Write steps as a numbered list with UI names in **bold**. Say what to do, not what macOS doesn't allow.
- Be honest about confidence. When a fix isn't confirmed, say what was tested, ask them to try it, and keep the issue open ("I'll keep this open until we have confirmation").
- End by inviting a follow-up ("If it happens again, please share your macOS build and Disbar version here").
- Don't promise dates. Never say an update "arrives automatically".


## Releases

The release process (preparing the branch, notes and credits, publishing and verifying) is in [`docs/releasing.md`](docs/releasing.md). Read it before any release work.

## Design mockups

`Design/` (gitignored, local only) holds the FigCraft design file `Design/Disbar.figcraft`, Apple's macOS 27 UI Kit as a linked library, and generator scripts. **Read `Design/README.md` before any mockup work**, including its FigCraft MCP workflow. It lists the pages, frames and components, the SwiftUI ↔ kit mapping table, the kit's variable ids, and upkeep (kit refresh, import gaps, the generator scripts).

Rules:
- Every element of a mockup must map to something SwiftUI renders natively (the mapping table in `Design/README.md`). If a design needs anything else, flag it rather than inventing custom chrome.
- Keep a Light and a Dark version of anything new. Name frames `<Screen> — <State> — <Mode>`.
- New mockups use instances of the Disbar components (Components page) and the kit's components, not copied layers.
