import AppKit
import ApplicationServices
import SwiftUI

/// Starts and stops Disbar's background work: hiding the fallback menu bar icon, and watching for
/// apps that start a Protection Override Live Activity.
@MainActor
final class MenuBarHidingManager {
    static let shared = MenuBarHidingManager()

    private static let enabledKey = "coverMenuBarIconEnabled"
    private static let setupCompleteKey = "onboardingCompletedV1"

    private init() {}

    /// Disbar hides the fallback menu bar icon. In the window this is the inverse: the "Menu bar icon"
    /// switch means "shown in the menu bar", like System Settings › Menu Bar.
    var hidesMenuBarIcon: Bool {
        get { UserDefaults.standard.bool(forKey: Self.enabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.enabledKey)
            let hider = ControlCenterMenuBarHider.shared
            hider.hidesIcon = newValue
            if newValue {
                hider.expectIcon()
                start()
            } else {
                // Restoring stops the watchers; restart them if Live Activities still need hiding.
                hider.disableAndRestore { [weak self] in self?.startIfActive() }
            }
        }
    }

    /// Whether Disbar is configured to hide at least one supported indicator.
    var wantsAnyHiding: Bool {
        hidesMenuBarIcon || (ProtectionOverrideManager.mode.hides && ProtectionOverrideManager.isPrivateAPIAvailable)
    }

    /// Disbar has something to keep hidden, so it keeps running after its window closes.
    /// Nothing runs before setup is done, so a fresh install doesn't start hiding before the user
    /// has chosen what to hide.
    var isActive: Bool {
        hasCompletedOnboarding && wantsAnyHiding
    }

    var hasCompletedOnboarding: Bool {
        get {
            if UserDefaults.standard.bool(forKey: Self.setupCompleteKey) {
                return true
            }
            // Existing users who already enabled hiding and granted access skip setup automatically.
            return hidesMenuBarIcon && FileAccess.controlCenterReadable()
        }
        set {
            UserDefaults.standard.set(newValue, forKey: Self.setupCompleteKey)
        }
    }

    var statusError: String? {
        ControlCenterMenuBarHider.shared.statusError
    }

    /// The user just hid a Live Activity, so macOS is about to show the menu bar icon in its place.
    func startExpectingIcon() {
        ControlCenterMenuBarHider.shared.expectIcon()
        startIfActive()
    }

    func startIfActive(forceReapply: Bool = false) {
        ControlCenterMenuBarHider.shared.hidesIcon = hidesMenuBarIcon
        guard isActive else {
            ControlCenterMenuBarHider.shared.stopWatchers()
            return
        }
        start(forceRestart: forceReapply)
    }

    func handleApplicationWillTerminate() {
        // Keep Control Center preference intact across quits/reboots; only stop watchers.
        ControlCenterMenuBarHider.shared.stopWatchers()
    }

    private func start(forceRestart: Bool = false) {
        ProtectionOverrideManager.applyInBackground()
        ControlCenterMenuBarHider.shared.start(forceRestart: forceRestart)
        // Already running (for Live Activities): apply the icon change now.
        ControlCenterMenuBarHider.shared.ensureHidden()
    }
}
