// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import AppKit
import SwiftUI

/// Draws the app's windows to PNG files, for looking at a design change without clicking through.
@MainActor
enum WindowSnapshots {
    static func run(into folder: URL) {
        Task { @MainActor in
            for dark in [false, true] {
                NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
                let suffix = dark ? "dark" : "light"
                for page in SettingsNavigation.Page.allCases {
                    let navigation = SettingsNavigation()
                    navigation.page = page
                    await shoot(SettingsView(navigation: navigation), SettingsView.size, folder, "settings-\(page)-\(suffix)")
                }
                for step in OnboardingView.Step.allCases {
                    await shoot(OnboardingView(step: step) {}, OnboardingView.size, folder, "onboarding-\(step)-\(suffix)")
                }
            }
            await shoot(UpdateView {}, nil, folder, "update")
            // The capsule in every state, in every colour.
            let settings = AppEnvironment.shared.settings
            let chosen = settings.theme
            for theme in AppTheme.allCases {
                settings.theme = theme
                await shoot(CapsuleSamples(), CGSize(width: 520, height: 320), folder, "capsule-\(theme)")
            }
            settings.theme = chosen
            exit(0)
        }
    }

    private static func shoot(_ view: some View, _ size: CGSize?, _ folder: URL, _ name: String) async {
        let window = WindowCoordinator.framedWindow(view, size: size, title: "")
        window.orderFrontRegardless()
        try? await Task.sleep(for: .milliseconds(250))
        defer { window.close() }
        // The window server's own picture, blur and scroll views included. An app may take one of
        // its own windows without the screen recording permission; the SDK only hides the call.
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return }
        let capture = unsafeBitCast(symbol, to: Capture.self)
        // Only this window (1 << 3), without its shadow (1 << 0).
        guard let image = capture(.null, 1 << 3, UInt32(window.windowNumber), 1)?.takeRetainedValue() else { return }
        try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
            .write(to: folder.appendingPathComponent(name + ".png"))
    }
}
private struct CapsuleSamples: View {
    private let models: [CapsuleModel] = [.listening, .processing, .done, .noSpeech, .cancelled, .error("Model yuklanmagan")]
        .map { (stage: CapsuleModel.Stage) in
            let model = CapsuleModel(meter: LevelMeter())
            model.stage = stage
            if stage == .listening || stage == .processing { model.setTranscript("Bugun team meeting bor") }
            if stage == .processing { model.waveform.setMode(.processing) }
            return model
        }

    var body: some View {
        LazyVGrid(columns: [GridItem(), GridItem()], spacing: 28) {
            ForEach(models.indices, id: \.self) { CapsuleView(model: models[$0]) }
        }
        .padding(20)
        .frame(width: 520, height: 320)
        .background(.white)
    }
}
#endif
