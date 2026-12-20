import SwiftUI

/// First run: a three-step setup assistant in the same 500 pt window as the main view.
struct SetupView: View {
    @Bindable var model: AppModel
    /// From the Permissions… menu item: show only the access step, then go back.
    var permissionsOnly = false
    let onDone: () -> Void

    enum Step: Int { case welcome = 1, access, choose }
    /// Reopened after macOS quit Disbar during setup: pick up at Allow Access.
    @State private var step = AccessRelauncher.isResuming ? Step.access : Step.welcome

    var body: some View {
        Group {
            switch step {
            case .welcome:
                WelcomeStep { step = .access }
            case .access:
                AccessStep(model: model, permissionsOnly: permissionsOnly,
                           onBack: {
                               AccessRelauncher.disarm()
                               step = .welcome
                           },
                           onContinue: {
                               AccessRelauncher.disarm()
                               if permissionsOnly { onDone() } else { step = .choose }
                           })
            case .choose:
                ChooseStep(model: model, onBack: { step = .access }, onDone: onDone)
            }
        }
        .frame(width: 500)
        .onAppear { if permissionsOnly { step = .access } }
        .onReceive(NotificationCenter.default.publisher(for: .disbarShowPermissions)) { _ in
            step = .access
        }
        .task { await model.monitor() }
    }
}

/// The centered title and subtitle at the top of each setup step.
struct SetupHeader: View {
    let title: String
    let subtitle: String
    var iconSize: CGFloat?

    var body: some View {
        VStack(spacing: 8) {
            if let iconSize {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: iconSize, height: iconSize)
                    .accessibilityHidden(true)
            }
            Text(title)
                .font(.title.bold())
            Text(subtitle)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 10)
    }
}

/// "Step N of 3" (or a waiting message) on the left, Back and the primary button on the right.
struct SetupFooter: View {
    /// nil hides "Step N of 3", as when the Permissions… menu item shows one step on its own.
    let step: SetupView.Step?
    var waiting: String?
    var primary = "Continue"
    var primaryEnabled = true
    var onBack: (() -> Void)?
    let onPrimary: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            if let waiting {
                ProgressView()
                    .controlSize(.small)
                Text(waiting)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if let step {
                Text("Step \(step.rawValue) of 3")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            if let onBack {
                Button("Back", action: onBack)
            }
            Button(primary, action: onPrimary)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!primaryEnabled)
        }
    }
}
