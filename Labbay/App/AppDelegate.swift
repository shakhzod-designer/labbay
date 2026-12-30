// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Observation
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBar: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let environment = AppEnvironment.shared
        Log.app.info("launched; interface language \(Bundle.main.preferredLocalizations.first ?? "?", privacy: .public)")

        #if DEBUG
        if DebugOptions.demoCapsule {
            // Only the capsule: no hotkey, no model, no windows.
            CapsuleDemo.run(environment: environment)
            return
        }
        if let path = DebugOptions.verifyUpdate {
            // Would the app at this path be accepted as an update of this copy?
            let team = CodeSignature.teamOfRunningApp(requiringDeveloperID: false)
            let requirement = team.flatMap { CodeSignature.requirement(team: $0, identifier: Bundle.main.bundleIdentifier ?? "") }
            do {
                guard let requirement else { throw CodeSignature.Failure(description: "this copy has no team") }
                try CodeSignature.check(URL(fileURLWithPath: path), satisfies: requirement)
                print("[Labbay update] accepted: \(path)")
            } catch {
                print("[Labbay update] refused: \(path): \(error)")
            }
            exit(0)
        }
        if DebugOptions.checkUpdate {
            // Asks GitHub once and prints the answer: no hotkey, no model, no windows.
            Task { @MainActor in
                await environment.updates.checkNow()
                print("[Labbay update] running \(UpdateChecker.currentVersion?.description ?? "?"), "
                    + "repository \(UpdateChecker.repository ?? "none"): \(environment.updates.status)")
                exit(0)
            }
            return
        }
        if let audio = SelfTest.audioPath {
            // The real pipeline on an audio file: no hotkey, no microphone, nothing typed.
            SelfTest.run(environment: environment, audioPath: audio)
            return
        }
        #endif

        menuBar = MenuBarController(environment: environment)

        var listensForHotkey = true
        #if DEBUG
        // A trial of the updater runs next to the copy in daily use: only one may dictate.
        if DebugOptions.selfUpdate { listensForHotkey = false }
        #endif
        if listensForHotkey {
            // A permission granted while the app runs takes effect at once.
            environment.permissions.onChange = { [weak environment] in
                environment?.dictation.ensureHotkey()
            }
            environment.dictation.ensureHotkey()
        }
        environment.models.loadSelectedModel()
        observeHotkeyChoice(environment)
        environment.updates.installer.onReady = { [weak environment] in
            #if DEBUG
            if DebugOptions.installUpdate {
                environment?.updates.installer.install()
                return
            }
            #endif
            environment?.windows.showUpdateWhenIdle()
        }
        environment.updates.start()
        #if DEBUG
        if DebugOptions.selfUpdate { Task { await environment.updates.checkNow() } }
        #endif

        var showsOnboarding = !environment.settings.onboardingCompleted
        #if DEBUG
        if DebugOptions.noOnboarding { showsOnboarding = false }
        #endif
        if showsOnboarding {
            environment.windows.showOnboarding()
        } else if environment.settings.onboardingCompleted, !environment.permissions.requiredGranted {
            // Set up once, but macOS has dropped the grants (another build was installed).
            environment.windows.showSettings(.permissions)
        }
        #if DEBUG
        if let folder = DebugOptions.snapshots {
            WindowSnapshots.run(into: URL(fileURLWithPath: folder))
            return
        }
        if DebugOptions.showSettings || DebugOptions.settingsTab != nil {
            environment.windows.showSettings(DebugOptions.settingsTab.flatMap(SettingsNavigation.Page.init))
        }
        if DebugOptions.onboardingStep != nil { environment.windows.showOnboarding() }
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        // Opening the app again (Finder, Spotlight) is the way to reach it without the menu bar.
        if !flag { AppEnvironment.shared.windows.showSettings() }
        return true
    }

    /// Re-arms the hotkey monitor whenever the user picks another key in Settings.
    private func observeHotkeyChoice(_ environment: AppEnvironment) {
        withObservationTracking {
            _ = environment.settings.hotkey
        } onChange: { [weak self] in
            Task { @MainActor in
                environment.dictation.ensureHotkey()
                self?.observeHotkeyChoice(environment)
            }
        }
    }
}

/// Opens the app's windows. As a menu bar app Labbay is never active on its own, so each window
/// has to bring the app forward itself.
@MainActor
final class WindowCoordinator {
    private var onboardingWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var updateWindow: NSWindow?
    let navigation = SettingsNavigation()

    /// A window without a visible title bar: its content reaches the top edge.
    static func framedWindow(_ content: some View, size: CGSize? = nil, title: String) -> NSWindow {
        let controller = NSHostingController(rootView: content.appEnvironment(.shared))
        // The views leave room for the window's buttons themselves.
        controller.safeAreaRegions = []
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = title
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.isRestorable = false
        if let size { window.setContentSize(size) }
        window.center()
        return window
    }

    // MARK: Settings

    func showSettings(_ page: SettingsNavigation.Page? = nil) {
        if let page { navigation.page = page }
        let window = settingsWindow ?? Self.framedWindow(
            SettingsView(navigation: navigation), size: SettingsView.size, title: String(localized: "Sozlamalar"))
        settingsWindow = window
        bringForward(window)
    }

    // MARK: Onboarding

    func showOnboarding() {
        if onboardingWindow == nil {
            let window = Self.framedWindow(
                OnboardingView { [weak self] in self?.closeOnboarding() }, size: OnboardingView.size, title: "Labbay")
            onboardingWindow = window
        }
        if let onboardingWindow { bringForward(onboardingWindow) }
    }

    private func closeOnboarding() {
        onboardingWindow?.close()
        onboardingWindow = nil
    }

    // MARK: Update

    /// The window that asks about a downloaded update.
    ///
    /// Opened by the user it comes forward like any window. When it comes up on its own it is
    /// only put in front: whatever the user is typing into keeps the keyboard.
    func showUpdate(byUser: Bool) {
        if updateWindow == nil {
            let window = Self.framedWindow(
                UpdateView { [weak self] in self?.closeUpdate() }, title: String(localized: "Labbay yangilanişi"))
            // Stays visible until it is answered, like a dialog.
            window.level = .floating
            updateWindow = window
        }
        guard let updateWindow else { return }
        if byUser {
            bringForward(updateWindow)
        } else {
            updateWindow.orderFrontRegardless()
        }
    }

    /// Shows the update window as soon as no dictation is going on.
    func showUpdateWhenIdle() {
        let state = AppEnvironment.shared.state
        guard state.phase != .idle else {
            showUpdate(byUser: false)
            return
        }
        withObservationTracking {
            _ = state.phase
        } onChange: { [weak self] in
            Task { @MainActor in self?.showUpdateWhenIdle() }
        }
    }

    private func closeUpdate() {
        updateWindow?.close()
    }

    private func activate() {
        NSApp.activate()
    }

    /// Shows a window in front. Activation is cooperative since macOS 14 and the app in front
    /// may not yield, so the window is also ordered front on its own: it must never open
    /// behind what the user is looking at.
    private func bringForward(_ window: NSWindow) {
        activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }
}

#if DEBUG
/// Launch arguments for checking the app by hand.
enum DebugOptions {
    /// `--demo-capsule`: plays every capsule state with a synthetic voice, no permissions needed.
    static let demoCapsule = CommandLine.arguments.contains("--demo-capsule")
    /// `--no-onboarding`: do not open onboarding at launch even if it was never finished.
    static let noOnboarding = CommandLine.arguments.contains("--no-onboarding")
    /// `--snapshots <folder>`: draw every window to PNG files, light and dark, and quit.
    static let snapshots = string(after: "--snapshots")
    /// `--show-settings`: open that window at launch.
    static let showSettings = CommandLine.arguments.contains("--show-settings")
    /// `--onboarding-step <0...5>`: open onboarding on that page.
    static let onboardingStep = integer(after: "--onboarding-step")
    /// `--settings-tab <0...4>`: with `--show-settings`, the tab to open.
    static let settingsTab = integer(after: "--settings-tab")
    /// `--check-update`: ask GitHub for the latest release once, print the result and quit.
    static let checkUpdate = CommandLine.arguments.contains("--check-update")
    /// `--pretend-version <x.y.z>`: the version the update check compares against.
    static let pretendedVersion = string(after: "--pretend-version")
    /// `--self-update`: let this development build replace itself, and check at launch.
    static let selfUpdate = CommandLine.arguments.contains("--self-update")
    /// `--install-update`: install a prepared update at once instead of asking.
    static let installUpdate = CommandLine.arguments.contains("--install-update")
    /// `--update-from <file.dmg>`: take the update from this disk image instead of GitHub.
    static let updateSource = string(after: "--update-from")
    /// `--verify-update <Some.app>`: say whether that app would be accepted as an update, and quit.
    static let verifyUpdate = string(after: "--verify-update")

    private static func string(after flag: String) -> String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    private static func integer(after flag: String) -> Int? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        return Int(arguments[index + 1])
    }
}
#endif
