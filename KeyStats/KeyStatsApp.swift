//
//  KeyStatsApp.swift
//  KeyStats
//
//  Created by Yi-Lin Juang on 2026/1/17.
//

import SwiftUI

@main
struct KeyStatsApp: App {
    @State private var appState = AppState()
    @State private var showOnboardingWindow = false

    init() {
        // Register for termination notification
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task {
                await Services.shared.prepareForTermination()
            }
        }
    }

    var body: some Scene {
        // Onboarding Window (shown when not onboarded)
        Window("Welcome to KeyStats", id: "onboarding") {
            OnboardingView(onComplete: {
                // Close the onboarding window when complete
                dismissOnboardingWindow()
            })
            .environment(appState)
            .frame(width: 480, height: 560)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.center)

        // Menu Bar
        MenuBarExtra {
            MenuBarContentView(showOnboardingWindow: $showOnboardingWindow)
                .environment(appState)
                .onAppear {
                    // Initialize services when the view appears
                    Task { @MainActor in
                        Services.shared.initialize(appState: appState)

                        // Start listening if we have permission
                        if appState.hasInputMonitoringPermission && appState.hasCompletedOnboarding {
                            Services.shared.startListening()
                        }
                    }
                }
        } label: {
            Label("KeyStats", systemImage: "keyboard")
        }
        .menuBarExtraStyle(.window)
    }

    private func dismissOnboardingWindow() {
        // Find and close the onboarding window
        for window in NSApplication.shared.windows {
            if window.identifier?.rawValue == "onboarding" {
                window.close()
                break
            }
        }
    }
}

/// Root view for the menu bar popover
struct MenuBarContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @Binding var showOnboardingWindow: Bool

    var body: some View {
        Group {
            if !appState.hasCompletedOnboarding || !appState.hasInputMonitoringPermission {
                // Show a prompt to open onboarding window
                OnboardingPromptView {
                    openOrFocusOnboardingWindow()
                }
            } else {
                DashboardView()
            }
        }
        .frame(width: 400, height: appState.hasCompletedOnboarding && appState.hasInputMonitoringPermission ? 500 : 200)
        .onChange(of: appState.hasCompletedOnboarding) { _, newValue in
            if newValue && appState.hasInputMonitoringPermission {
                Services.shared.startListening()
            }
        }
    }

    private func openOrFocusOnboardingWindow() {
        // Check if onboarding window already exists
        if let existingWindow = NSApplication.shared.windows.first(where: {
            $0.identifier?.rawValue == "onboarding"
        }) {
            // Window exists - bring it to front
            existingWindow.makeKeyAndOrderFront(nil)
            NSApplication.shared.activate(ignoringOtherApps: true)
        } else {
            // Window doesn't exist - open it
            openWindow(id: "onboarding")
        }
    }
}

/// Simple prompt view shown in menu bar when onboarding is needed
struct OnboardingPromptView: View {
    let onOpenOnboarding: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "keyboard")
                .font(.system(size: 40))
                .foregroundStyle(.tint)

            Text("Welcome to KeyStats")
                .font(.headline)

            Text("Complete setup to start tracking your keyboard usage.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Button {
                onOpenOnboarding()
            } label: {
                Text("Open Setup")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .padding(.horizontal, 32)
        }
        .padding()
    }
}

// MARK: - Shared Services Container

/// Singleton container for shared services
/// This allows proper access from both the App and views
@MainActor
final class Services {
    static let shared = Services()

    private(set) var appState: AppState?
    private var deviceManager: DeviceManager?
    private var statisticsActor: KeyStatisticsActor?
    private var hidListener: HIDListener?
    private var isInitialized = false

    private init() {}

    func initialize(appState: AppState) {
        guard !isInitialized else { return }
        isInitialized = true

        self.appState = appState

        // Initialize the statistics actor
        statisticsActor = KeyStatisticsActor()
        appState.statisticsActor = statisticsActor

        // Initialize device manager
        deviceManager = DeviceManager()

        // Set up device callbacks
        deviceManager?.onDeviceConnected = { [weak appState] device in
            appState?.addDevice(device)
        }

        deviceManager?.onDeviceRemoved = { [weak appState] deviceID in
            appState?.removeDevice(withID: deviceID)
        }

        // Initialize HID listener
        if let deviceManager = deviceManager, let statisticsActor = statisticsActor {
            hidListener = HIDListener(deviceManager: deviceManager, statisticsActor: statisticsActor)

            // Set up count update handler
            Task {
                await statisticsActor.setCountUpdateHandler { [weak appState] count in
                    appState?.updateTodayCount(count)
                }
            }
        }
    }

    func startListening() {
        guard checkHIDPermission() else {
            appState?.isListening = false
            return
        }

        do {
            try hidListener?.start()
            appState?.isListening = true
        } catch {
            print("[KeyStats] Failed to start HID listener: \(error)")
            appState?.isListening = false
        }
    }

    func stopListening() {
        hidListener?.stop()
        appState?.isListening = false
    }

    /// Permission status from IOHIDCheckAccess
    enum PermissionStatus {
        case granted    // Permission granted and active
        case denied     // Denied or granted but needs restart
        case unknown    // Never requested (dialog never shown)
    }

    /// Checks the current Input Monitoring permission status.
    func checkHIDPermissionStatus() -> PermissionStatus {
        let accessStatus = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent)
        print("[KeyStats] IOHIDCheckAccess result: \(accessStatus.rawValue)")

        switch accessStatus {
        case kIOHIDAccessTypeGranted:
            return .granted
        case kIOHIDAccessTypeDenied:
            return .denied
        default:
            // kIOHIDAccessTypeUnknown or any other value
            return .unknown
        }
    }

    /// Checks if we have Input Monitoring permission using IOHIDCheckAccess.
    /// Returns true if permission is granted AND active (app was restarted after granting).
    func checkHIDPermission() -> Bool {
        return checkHIDPermissionStatus() == .granted
    }

    /// Returns true if permission has been requested before (user has seen system dialog).
    func hasEverRequestedPermission() -> Bool {
        return checkHIDPermissionStatus() != .unknown
    }

    /// Triggers the system permission dialog for Input Monitoring.
    /// Uses the proper IOHIDRequestAccess API.
    func triggerPermissionPrompt() {
        let granted = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        print("[KeyStats] IOHIDRequestAccess result: \(granted)")
        if granted {
            appState?.hasInputMonitoringPermission = true
        }
    }

    nonisolated func prepareForTermination() async {
        await statisticsActor?.prepareForTermination()
        await MainActor.run {
            hidListener?.stop()
        }
    }
}
