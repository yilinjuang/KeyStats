//
//  AppState.swift
//  KeyStats
//
//  Created by Yi-Lin Juang on 2026/1/17.
//

import Foundation
import SwiftUI

// MARK: - UserDefaults Keys

private enum AppStateKeys {
    static let hasCompletedOnboarding = "hasCompletedOnboarding"
}

// MARK: - Keyboard Device

/// Represents a connected keyboard device
struct KeyboardDevice: Identifiable, Hashable, Sendable {
    let id: String  // device_hash
    let name: String
    let vendorID: Int
    let productID: Int
    let serialNumber: String?

    var displayName: String {
        if name.isEmpty {
            return "Unknown Keyboard (\(String(format: "%04X:%04X", vendorID, productID)))"
        }
        return name
    }
}

// MARK: - App State

/// Main application state using the Observation framework
@Observable
@MainActor
final class AppState {
    // MARK: - Device State

    var connectedDevices: [KeyboardDevice] = []
    var selectedDeviceID: String?

    var selectedDevice: KeyboardDevice? {
        guard let id = selectedDeviceID else {
            return connectedDevices.first
        }
        return connectedDevices.first { $0.id == id }
    }

    // MARK: - Permission State

    var hasInputMonitoringPermission: Bool = false

    var hasCompletedOnboarding: Bool {
        get { UserDefaults.standard.bool(forKey: AppStateKeys.hasCompletedOnboarding) }
        set { UserDefaults.standard.set(newValue, forKey: AppStateKeys.hasCompletedOnboarding) }
    }

    // MARK: - Statistics State

    var todayKeyPressCount: Int = 0
    var isListening: Bool = false

    // MARK: - Services (injected)

    var statisticsActor: KeyStatisticsActor?

    // MARK: - Initialization

    init() {
        // If user completed onboarding, verify they still have permission
        // Permission could be revoked via System Settings
        if hasCompletedOnboarding {
            let stillHasPermission = Services.shared.checkHIDPermission()
            hasInputMonitoringPermission = stillHasPermission

            // If permission was revoked, reset onboarding so user goes through it again
            if !stillHasPermission {
                hasCompletedOnboarding = false
            }
        } else {
            hasInputMonitoringPermission = false
        }
    }

    // MARK: - Permission

    /// Checks current Input Monitoring permission status.
    /// Only call when user explicitly navigates to permission step.
    func checkInputMonitoringPermission() {
        hasInputMonitoringPermission = Services.shared.checkHIDPermission()

        if hasInputMonitoringPermission && hasCompletedOnboarding {
            Services.shared.startListening()
        }
    }

    // MARK: - Device Management

    func addDevice(_ device: KeyboardDevice) {
        guard !connectedDevices.contains(where: { $0.id == device.id }) else { return }

        connectedDevices.append(device)
        if selectedDeviceID == nil {
            selectedDeviceID = device.id
        }
    }

    func removeDevice(withID id: String) {
        connectedDevices.removeAll { $0.id == id }
        if selectedDeviceID == id {
            selectedDeviceID = connectedDevices.first?.id
        }
    }

    // MARK: - Statistics

    func updateTodayCount(_ count: Int) {
        todayKeyPressCount = count
    }
}
