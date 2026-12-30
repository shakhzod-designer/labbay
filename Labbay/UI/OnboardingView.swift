// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// First-run walk-through: permissions, the model, and a place to try dictation.
struct OnboardingView: View {
    enum Step: Int, CaseIterable, Identifiable {
        case welcome
        case microphone
        case accessibility
        case inputMonitoring
        case model
        case ready

        var id: Int { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .welcome: "Tanişuv"
            case .microphone: "Mikrofon"
            case .accessibility: "Accessibility"
            case .inputMonitoring: "Input Monitoring"
            case .model: "Nutq modeli"
            case .ready: "Sinab köriş"
            }
        }
    }

    static let size = CGSize(width: 720, height: 480)

    /// Closes the window.
    let onFinish: () -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(AppState.self) private var state
    @Environment(PermissionsManager.self) private var permissions
    @Environment(ModelManager.self) private var models
    @Environment(DictationController.self) private var dictation

    @State private var step: Step
    @State private var trial = ""
    @FocusState private var trialFocused: Bool

    init(step: Step? = nil, onFinish: @escaping () -> Void) {
        var first = step ?? .welcome
        #if DEBUG
        if step == nil, let raw = DebugOptions.onboardingStep, let asked = Step(rawValue: raw) { first = asked }
        #endif
        _step = State(initialValue: first)
        self.onFinish = onFinish
    }

    /// Input Monitoring is only a step when the hotkey still does not work with Accessibility.
    private var steps: [Step] {
        Step.allCases.filter { $0 != .inputMonitoring || needsInputMonitoring }
    }

    private var needsInputMonitoring: Bool {
        permissions.accessibility == .granted && !dictation.isHotkeyActive
    }

    var body: some View {
        FramedWindow {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(steps) { StepLabel(title: $0.title, isCurrent: $0 == step, isDone: $0.rawValue < step.rawValue) }
                Spacer()
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                page
                    .id(step)
                    .transition(.opacity)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                footer
            }
            .padding(32)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .onAppear { permissions.beginWatching() }
        .onDisappear { permissions.endWatching() }
        // Move on by itself once the thing a step asks for is done.
        .onChange(of: isCurrentStepSatisfied) { _, satisfied in
            guard satisfied, step != .welcome, step != .ready else { return }
            advance(after: .milliseconds(700))
        }
    }

    // MARK: Pages

    @ViewBuilder
    private var page: some View {
        switch step {
        case .welcome:
            OnboardingPage(
                title: "Yozmang, gapiring",
                subtitle: "Tugmani bosib turing, gapiring, qöyib yuboring: aytganingiz faol oynaga yoziladi. Hammasi şu kompyuterning özida, internetsiz işlaydi."
            ) {
                HStack(spacing: 24) {
                    KeyCap(choice: settings.hotkey, size: 104)
                    SampleCapsule()
                }
                .padding(.top, 20)
            }
        case .microphone:
            permissionPage(.microphone, permissions.microphone) {
                Text("Yozuv faqat tugma bosib turilganda boşlanadi va heç qayerga yuborilmaydi.")
            }
        case .accessibility:
            permissionPage(.accessibility, permissions.accessibility) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("1. “Ruxsat beriş” ni bosing: System Settings oçiladi.")
                    Text("2. Privacy & Security › Accessibility röyxatida Labbay’ni yoqing.")
                    Text("3. Şu oynaga qayting: Labbay özi payqaydi.")
                }
            }
        case .inputMonitoring:
            permissionPage(.inputMonitoring, dictation.isHotkeyActive ? .granted : permissions.inputMonitoring) {
                Text("Bu Mac’da tezkor tugmani eşitiş uçun yana şu ruxsat kerak ekan. System Settings Labbay’ni qayta oçişni sörasa, rozi böling.")
            }
        case .model:
            OnboardingPage(
                title: "Nutq modeli",
                subtitle: "Labbay nutqni tinyasr modeli bilan taniydi. U bir marta yuklab olinadi va keyin internetsiz işlaydi."
            ) { ModelStep() }
        case .ready:
            OnboardingPage(
                title: "Sinab köring",
                subtitle: "Gapiriş uçun \(String(localized: settings.hotkey.shortTitle)) tugmasini bosib turing."
            ) {
                HStack(alignment: .top, spacing: 16) {
                    KeyCap(choice: settings.hotkey, size: 72, isDown: state.phase == .arming || state.phase == .listening)
                    TextEditor(text: $trial)
                        .font(.system(size: 15))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(height: 120)
                        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .focused($trialFocused)
                }
                Text("Labbay menyu satrida turadi: mikrofon belgisi.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .onAppear { trialFocused = true }
        }
    }

    private func permissionPage(
        _ kind: PermissionKind, _ status: PermissionStatus, @ViewBuilder detail: () -> some View
    ) -> some View {
        OnboardingPage(title: Text(kind.title), subtitle: Text(kind.explanation)) {
            detail()
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
            if status == .granted {
                Label("Ruxsat berilgan", systemImage: "checkmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(height: 28)
            } else {
                Button("Ruxsat beriş") { permissions.request(kind) }
                    .buttonStyle(PillButtonStyle(prominent: true))
            }
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: 8) {
            if step != .welcome {
                Button("Orqaga") { go(to: previousStep) }
            }
            Spacer()
            if !isCurrentStepSatisfied {
                Button("Keyinroq") { go(to: nextStep) }
            } else {
                Button(step == .ready ? "Tayyor" : step == .welcome ? "Boşlaş" : "Davom etiş") {
                    if step == .ready {
                        settings.onboardingCompleted = true
                        onFinish()
                    } else {
                        go(to: nextStep)
                    }
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
        .buttonStyle(PillButtonStyle())
    }

    // MARK: Navigation

    private var isCurrentStepSatisfied: Bool {
        switch step {
        case .welcome, .ready: true
        case .microphone: permissions.microphone == .granted
        case .accessibility: permissions.accessibility == .granted
        case .inputMonitoring: dictation.isHotkeyActive
        case .model: models.isReady
        }
    }

    private var nextStep: Step {
        let all = steps
        guard let index = all.firstIndex(of: step), index + 1 < all.count else { return .ready }
        return all[index + 1]
    }

    private var previousStep: Step {
        let all = steps
        guard let index = all.firstIndex(of: step), index > 0 else { return .welcome }
        return all[index - 1]
    }

    private func go(to target: Step) {
        withAnimation(.easeOut(duration: 0.2)) {
            step = target
        }
    }

    private func advance(after delay: Duration) {
        let from = step
        Task {
            try? await Task.sleep(for: delay)
            // Only if the user has not moved on meanwhile.
            guard step == from, isCurrentStepSatisfied else { return }
            go(to: nextStep)
        }
    }
}

// MARK: - Page building blocks

/// What appears on the screen while the key is held, moved by a made-up voice.
private struct SampleCapsule: View {
    @State private var demo = DemoVoice()
    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack(spacing: 10) {
            WaveformView(meter: demo.meter, renderer: demo.renderer)
                .foregroundStyle(settings.theme.capsuleAccent)
            Text("Salom, bugun havo yaxşi")
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .modifier(CapsuleSurface(color: settings.theme.capsule))
        .onAppear { demo.start() }
        .onDisappear { demo.stop() }
        .accessibilityHidden(true)
    }
}

private struct StepLabel: View {
    let title: LocalizedStringKey
    let isCurrent: Bool
    let isDone: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: isDone ? "checkmark" : isCurrent ? "circle.fill" : "circle")
                .font(.system(size: isDone ? 10 : 7, weight: .bold))
                .frame(width: 18)
            Text(title).font(.system(size: 13, weight: isCurrent ? .medium : .regular))
        }
        .opacity(isCurrent || isDone ? 1 : 0.65)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

private struct OnboardingPage<Detail: View>: View {
    let title: Text
    let subtitle: Text
    let detail: Detail

    init(title: Text, subtitle: Text, @ViewBuilder detail: () -> Detail) {
        self.title = title
        self.subtitle = subtitle
        self.detail = detail()
    }

    init(title: LocalizedStringKey, subtitle: LocalizedStringKey, @ViewBuilder detail: () -> Detail) {
        self.init(title: Text(title), subtitle: Text(subtitle), detail: detail)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                title.font(.system(size: 28, weight: .semibold))
                subtitle
                    .font(.system(size: 14))
                    .lineSpacing(3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            detail
        }
    }
}

/// The model step: download with progress, or pick a file.
private struct ModelStep: View {
    @Environment(ModelManager.self) private var models

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch models.status {
            case .ready:
                Label("\(models.selectedModelName) modeli tayyor", systemImage: "checkmark")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.tint)
            case .downloading(let fraction):
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: fraction)
                        .frame(width: 280)
                    Text("Yuklab olinmoqda… \(Int(fraction * 100))%")
                        .font(.callout)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                    Button("Bekor qiliş") { models.cancelDownload() }
                        .buttonStyle(PillButtonStyle())
                }
            case .unpacking, .loading:
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView()
                    Text("Model tayyorlanmoqda…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            case .missing, .failed:
                if case .failed(let reason) = models.status {
                    Label(reason, systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.red)
                                                .fixedSize(horizontal: false, vertical: true)
                }
                if let model = models.selectedDescriptor ?? ModelCatalog.model(id: ModelCatalog.defaultModelID) {
                    Button {
                        models.download(model)
                    } label: {
                        Text("\(ModelCatalog.displayName(for: model)) modelini yuklab oliş (\(ModelSettingsSize.megabytes(model.downloadSize)))")
                    }
                    .buttonStyle(PillButtonStyle(prominent: true))
                }
                Button("Kompyuterdagi faylni tanlaş…") { models.chooseLocalFile() }
                    .buttonStyle(PillButtonStyle())
            }
        }
    }
}

enum ModelSettingsSize {
    static func megabytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
