//
//  OnboardingView.swift
//  KeyStats
//
//  Created by Yi-Lin Juang on 2026/1/17.
//

import SwiftUI

// MARK: - UserDefaults Keys

private enum OnboardingKeys {
    static let pendingRestart = "pendingRestart"
    static let restartStep = "restartStep"
}

// MARK: - Onboarding View

/// Onboarding view that explains why input monitoring permission is needed
struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @State private var currentStep: Int
    @State private var hasTriggeredPermissionRequest: Bool

    /// Optional callback when onboarding is complete (used to close window)
    var onComplete: (() -> Void)?

    init(onComplete: (() -> Void)? = nil) {
        self.onComplete = onComplete

        // Check if we're resuming from an intentional restart
        let isPendingRestart = UserDefaults.standard.bool(forKey: OnboardingKeys.pendingRestart)
        if isPendingRestart {
            let savedStep = UserDefaults.standard.integer(forKey: OnboardingKeys.restartStep)
            _currentStep = State(initialValue: savedStep)
            // Clear the flags
            UserDefaults.standard.set(false, forKey: OnboardingKeys.pendingRestart)
            UserDefaults.standard.set(0, forKey: OnboardingKeys.restartStep)
        } else {
            _currentStep = State(initialValue: 0)
        }

        // Initialize permission request state from system
        _hasTriggeredPermissionRequest = State(initialValue: Services.shared.hasEverRequestedPermission())
    }

    var body: some View {
        VStack(spacing: 0) {
            progressIndicator
            stepContent
            navigationButtons
                .padding()
        }
    }

    // MARK: - Progress Indicator

    private var progressIndicator: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(index <= currentStep ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(height: 4)
            }
        }
        .padding()
    }

    // MARK: - Step Content

    @ViewBuilder
    private var stepContent: some View {
        Group {
            switch currentStep {
            case 0: welcomeStep
            case 1: privacyStep
            case 2: permissionStep
            default: welcomeStep
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Step 1: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "keyboard")
                .font(.system(size: 64))
                .foregroundStyle(.tint)

            VStack(spacing: 12) {
                Text("Welcome to KeyStats")
                    .font(.title.weight(.semibold))

                Text("Track your keyboard usage to monitor switch health and visualize typing patterns.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            VStack(alignment: .leading, spacing: 12) {
                FeatureRow(icon: "keyboard.badge.eye", title: "Multi-Keyboard Support", description: "Track multiple keyboards separately")
                FeatureRow(icon: "chart.bar.fill", title: "Visual Analytics", description: "Heatmaps and usage charts")
                FeatureRow(icon: "lock.shield", title: "Privacy First", description: "All data stays on your Mac")
            }
            .padding(.horizontal, 32)

            Spacer()
        }
        .padding()
    }

    // MARK: - Step 2: Privacy

    private var privacyStep: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "lock.shield.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)

            VStack(spacing: 12) {
                Text("Your Privacy Matters")
                    .font(.title.weight(.semibold))

                Text("KeyStats is designed with privacy as the core principle.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 16) {
                PrivacyPoint(
                    icon: "clock",
                    title: "Hourly Buckets Only",
                    description: "We only count keypresses per hour. No timestamps, no sequences, no way to reconstruct what you typed."
                )
                PrivacyPoint(
                    icon: "key.slash",
                    title: "Secure Input Detection",
                    description: "Recording automatically pauses when you type passwords or sensitive information."
                )
                PrivacyPoint(
                    icon: "internaldrive",
                    title: "Local Storage Only",
                    description: "All data is stored locally on your Mac. Nothing is ever sent to the cloud."
                )
            }
            .padding(.horizontal, 24)

            Spacer()
        }
        .padding()
    }

    // MARK: - Step 3: Permission

    private var permissionStep: some View {
        VStack(spacing: 24) {
            Spacer()

            permissionIcon
            permissionText

            if !appState.hasInputMonitoringPermission {
                permissionActions
            }

            Spacer()
        }
        .padding()
        .onAppear {
            appState.checkInputMonitoringPermission()
        }
    }

    private var permissionIcon: some View {
        Image(systemName: appState.hasInputMonitoringPermission ? "checkmark.circle.fill" : "hand.raised.fill")
            .font(.system(size: 64))
            .foregroundStyle(appState.hasInputMonitoringPermission ? .green : .orange)
    }

    private var permissionText: some View {
        VStack(spacing: 12) {
            Text(appState.hasInputMonitoringPermission ? "Permission Granted!" : "Input Monitoring Required")
                .font(.title.weight(.semibold))

            Text(appState.hasInputMonitoringPermission
                 ? "You're all set! KeyStats can now track your keyboard usage."
                 : "KeyStats needs Input Monitoring permission to detect key presses from your keyboards.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
        }
    }

    private var permissionActions: some View {
        VStack(spacing: 20) {
            permissionSteps
            permissionButtons
        }
    }

    private var permissionSteps: some View {
        VStack(alignment: .leading, spacing: 12) {
            PermissionStepRow(
                number: 1,
                text: hasTriggeredPermissionRequest ? "Request Permission" : "Click \"Request Permission\" below",
                isCompleted: hasTriggeredPermissionRequest
            )
            PermissionStepRow(
                number: 2,
                text: "Enable KeyStats in System Settings",
                isCompleted: false
            )
            PermissionStepRow(
                number: 3,
                text: "Restart the app (required by macOS)",
                isCompleted: false
            )
        }
        .padding(.horizontal, 40)
    }

    @ViewBuilder
    private var permissionButtons: some View {
        VStack(spacing: 12) {
            if hasTriggeredPermissionRequest {
                Button(action: restartApp) {
                    Label("Restart KeyStats", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Open System Settings", action: openInputMonitoringSettings)
                    .buttonStyle(.link)
                    .font(.subheadline)
            } else {
                Button(action: requestPermission) {
                    Label("Request Permission", systemImage: "hand.raised")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Button("Open System Settings Directly") {
                    hasTriggeredPermissionRequest = true
                    openInputMonitoringSettings()
                }
                .buttonStyle(.link)
                .font(.subheadline)
            }
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Navigation

    private var navigationButtons: some View {
        HStack {
            if currentStep > 0 {
                Button("Back") {
                    withAnimation {
                        currentStep -= 1
                    }
                }
                .buttonStyle(.plain)
            }

            Spacer()

            if currentStep < 2 {
                Button("Next") {
                    withAnimation {
                        currentStep += 1
                    }
                }
                .buttonStyle(.borderedProminent)
            } else if appState.hasInputMonitoringPermission {
                Button("Get Started") {
                    appState.hasCompletedOnboarding = true
                    onComplete?()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .id(currentStep) // Force recreation to clear lingering focus
    }

    // MARK: - Actions

    private func requestPermission() {
        hasTriggeredPermissionRequest = true
        Services.shared.triggerPermissionPrompt()
    }

    private func openInputMonitoringSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
    }

    private func restartApp() {
        guard let helperURL = Bundle.main.url(forResource: "KeyStatsHelper", withExtension: nil) else {
            print("[KeyStats] KeyStatsHelper not found in bundle")
            NSApplication.shared.terminate(nil)
            return
        }

        // Save state for resuming after restart
        UserDefaults.standard.set(true, forKey: OnboardingKeys.pendingRestart)
        UserDefaults.standard.set(currentStep, forKey: OnboardingKeys.restartStep)

        let task = Process()
        task.executableURL = helperURL
        task.arguments = [
            String(ProcessInfo.processInfo.processIdentifier),
            Bundle.main.bundlePath
        ]

        do {
            try task.run()
        } catch {
            print("[KeyStats] Failed to launch KeyStatsHelper: \(error)")
            UserDefaults.standard.set(false, forKey: OnboardingKeys.pendingRestart)
            UserDefaults.standard.set(0, forKey: OnboardingKeys.restartStep)
            NSApplication.shared.terminate(nil)
            return
        }

        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Supporting Views

struct FeatureRow: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct PrivacyPoint: View {
    let icon: String
    let title: String
    let description: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.green)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.medium))
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct PermissionStepRow: View {
    let number: Int
    let text: String
    var isCompleted: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            stepIndicator
            Text(text)
                .font(.subheadline)
                .foregroundStyle(isCompleted ? .primary : .secondary)
                .strikethrough(isCompleted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var stepIndicator: some View {
        if isCompleted {
            Image(systemName: "checkmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.green)
                .clipShape(Circle())
        } else {
            Text("\(number)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.orange)
                .clipShape(Circle())
        }
    }
}

// MARK: - Preview

#Preview("Onboarding - Step 1") {
    OnboardingView()
        .environment(AppState())
        .frame(width: 480, height: 560)
}
