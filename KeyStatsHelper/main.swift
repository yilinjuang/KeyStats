//
//  main.swift
//  KeyStatsHelper
//
//  Created by Yi-Lin Juang on 2026/1/19.
//

import Foundation
import AppKit

// KeyStatsHelper - Waits for parent app to terminate, then relaunches it
// Usage: KeyStatsHelper <parent_pid> <bundle_path>

let args = CommandLine.arguments

guard args.count >= 3 else {
    fputs("Usage: KeyStatsHelper <pid> <bundle_path>\n", stderr)
    exit(EXIT_FAILURE)
}

guard let parentPID = Int32(args[1]) else {
    fputs("Invalid PID: \(args[1])\n", stderr)
    exit(EXIT_FAILURE)
}

let bundlePath = args[2]
let bundleURL = URL(fileURLWithPath: bundlePath)

// Wait for parent app to terminate using polling (more reliable than KVO in CLI tools)
let startTime = Date()
let timeout: TimeInterval = 10

while true {
    // Check if process is still running using kill(pid, 0)
    // This doesn't actually send a signal, just checks if process exists
    let result = kill(parentPID, 0)
    if result != 0 {
        // Process no longer exists (errno would be ESRCH)
        break
    }

    // Check timeout
    if Date().timeIntervalSince(startTime) > timeout {
        fputs("Timeout waiting for app to terminate\n", stderr)
        exit(EXIT_FAILURE)
    }

    // Small sleep to avoid busy waiting
    usleep(50_000) // 50ms
}

// Small delay to ensure cleanup
usleep(200_000) // 200ms

// Relaunch the app using NSWorkspace
let configuration = NSWorkspace.OpenConfiguration()
var launchError: Error?
let group = DispatchGroup()

group.enter()
NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration) { _, error in
    launchError = error
    group.leave()
}

// Wait for the async callback with timeout
let waitResult = group.wait(timeout: .now() + 5)

if waitResult == .timedOut {
    fputs("Timeout launching app\n", stderr)
    exit(EXIT_FAILURE)
}

if let error = launchError {
    fputs("Failed to relaunch: \(error.localizedDescription)\n", stderr)
    exit(EXIT_FAILURE)
}

exit(EXIT_SUCCESS)
