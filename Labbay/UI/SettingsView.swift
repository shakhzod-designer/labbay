// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import ServiceManagement
import SwiftUI

/// Which page the settings window shows; also set from outside ("About Labbay").
@MainActor
@Observable
final class SettingsNavigation {
    enum Page: Int, CaseIterable, Identifiable {
        case dictation, languages, text, permissions, app

        var id: Int { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .dictation: "Diktovka"
            case .languages: "Tillar"
            case .text: "Matn"
            case .permissions: "Ruxsatlar"
            case .app: "Ilova"
            }
        }

        var symbol: String {
            switch self {
            case .dictation: "mic"
            case .languages: "character.bubble"
            case .text: "textformat"
            case .permissions: "hand.raised"
            case .app: "app.dashed"
            }
        }
    }

    var page: Page = .dictation
}

struct SettingsView: View {
    @Bindable var navigation: SettingsNavigation

    static let size = CGSize(width: 780, height: 580)

    var body: some View {
        FramedWindow {
            SettingsSidebar(navigation: navigation)
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(navigation.page.title)
                        .font(.system(size: 24, weight: .semibold))
                        .padding(.bottom, 18)
                    page
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // A new page starts at its top.
            .id(navigation.page)
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    @ViewBuilder
    private var page: some View {
        switch navigation.page {
        case .dictation: DictationPage()
        case .languages: LanguagesPage()
        case .text: TextPage()
        case .permissions: PermissionsPage()
        case .app: AppPage()
        }
    }
}

// MARK: - Sidebar

private struct SettingsSidebar: View {
    @Bindable var navigation: SettingsNavigation
    @Environment(AppSettings.self) private var settings
    @Environment(PermissionsManager.self) private var permissions
    @Environment(ModelManager.self) private var models
    @Environment(DictationController.self) private var dictation

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            status
                .padding(.bottom, 12)
            ForEach(SettingsNavigation.Page.allCases) { page in
                SidebarItem(
                    title: page.title, symbol: page.symbol, isSelected: navigation.page == page,
                    needsAttention: page == .permissions && !permissions.requiredGranted && !isReady
                ) { navigation.page = page }
            }
            Spacer()
            ThemePicker()
        }
    }

    /// Where a browser has its address: what Labbay is doing. Leads to whatever is missing.
    private var status: some View {
        Button {
            if !permissions.requiredGranted || !dictation.isHotkeyActive {
                navigation.page = .permissions
            } else {
                navigation.page = models.isReady ? .dictation : .languages
            }
        } label: {
            HStack(spacing: 8) {
                if isReady {
                    Image(systemName: settings.hotkey.symbol)
                    Text(settings.hotkey.shortTitle)
                } else {
                    Image(systemName: "exclamationmark.circle.fill")
                    if !permissions.requiredGranted || !dictation.isHotkeyActive {
                        Text("Ruxsat kerak")
                    } else if models.isBusy {
                        Text("Model yuklanmoqda…")
                    } else {
                        Text("Model yuklanmagan")
                    }
                }
                Spacer(minLength: 0)
            }
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var isReady: Bool {
        #if DEBUG
        if WindowSnapshots.isRunning { return true }
        #endif
        return permissions.requiredGranted && dictation.isHotkeyActive && models.isReady
    }
}

struct SidebarItem: View {
    let title: LocalizedStringKey
    let symbol: String
    let isSelected: Bool
    var needsAttention = false
    let action: () -> Void

    @State private var hovers = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                Spacer(minLength: 0)
                if needsAttention {
                    Circle().fill(.tint).frame(width: 7, height: 7)
                        .accessibilityLabel(Text("Ruxsat kerak"))
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background {
                let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
                if isSelected {
                    shape.fill(AppTheme.sheet.opacity(0.85)).shadow(color: .black.opacity(0.1), radius: 1.5, y: 0.5)
                } else if hovers {
                    shape.fill(.primary.opacity(0.06))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovers = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ThemePicker: View {
    @Environment(AppSettings.self) private var settings

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTheme.allCases) { theme in
                Button { settings.theme = theme } label: {
                    Circle()
                        .fill(theme.accent)
                        .frame(width: 12, height: 12)
                        .padding(4)
                        .overlay {
                            if settings.theme == theme {
                                Circle().strokeBorder(.primary.opacity(0.55), lineWidth: 1.5)
                            }
                        }
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(Text(theme.title))
                .accessibilityLabel(Text(theme.title))
                .accessibilityAddTraits(settings.theme == theme ? .isSelected : [])
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Rows

/// A name, what it means if that is not obvious, and the control.
struct SettingRow<Control: View>: View {
    let title: Text
    var detail: Text?
    @ViewBuilder var control: Control

    init(_ title: LocalizedStringKey, detail: LocalizedStringKey? = nil, @ViewBuilder control: () -> Control) {
        self.title = Text(title)
        self.detail = detail.map { Text($0) }
        self.control = control()
    }

    init(title: Text, detail: Text? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 3) {
                title.font(.system(size: 13, weight: .medium))
                detail?
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control
        }
        .padding(.vertical, 11)
        .frame(minHeight: 46)
        .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.07)).frame(height: 1) }
    }
}

private struct SwitchRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title, detail: detail) {
            Toggle(isOn: $isOn) { Text(title) }
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
    }
}

private struct SectionTitle: View {
    let title: LocalizedStringKey
    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 15, weight: .semibold))
            .padding(.top, 28)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Dictation

private struct DictationPage: View {
    @Environment(AppSettings.self) private var settings
    @Environment(AppState.self) private var state

    private var isHeld: Bool { state.phase == .arming || state.phase == .listening }

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                ForEach(HotkeyChoice.allCases) { choice in
                    let isSelected = settings.hotkey == choice
                    Button { settings.hotkey = choice } label: {
                        VStack(spacing: 8) {
                            KeyCap(choice: choice, isSelected: isSelected, isDown: isSelected && isHeld)
                            Text(choice.shortTitle)
                                .font(.system(size: 12, weight: isSelected ? .medium : .regular))
                                .foregroundStyle(isSelected ? .primary : .secondary)
                        }
                        .frame(width: 96)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.leading, -9) // the first key, not its wider label, lines up with the text
            Text("Tugmani bosib turing, gapiring va qöyib yuboring. Esc yozuvni bekor qiladi.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.top, 14)
            if settings.hotkey == .fn {
                Text("Fn tugmasi boşqa narsani oçmasligi uçun System Settings › Keyboard › “Press 🌐 key to” ni “Do Nothing” qilib qöying.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
            }

            VStack(alignment: .leading, spacing: 0) {
                SettingRow("Kapsula joyi") {
                    HStack(spacing: 8) {
                        ForEach(CapsulePosition.allCases) { position in
                            PlacementButton(position: position, isSelected: settings.capsulePosition == position) {
                                settings.capsulePosition = position
                            }
                        }
                    }
                }
                SettingRow("Matn kiritiş usuli", detail: "300 belgidan uzun matn doim buferdan qöyiladi.") {
                    Picker("Matn kiritiş usuli", selection: $settings.typingMethod) {
                        ForEach(TypingMethod.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                SwitchRow(title: "Matndan keyin böş joy qöşiş", isOn: $settings.addTrailingSpace)
                SwitchRow(
                    title: "Bluetooth naushnikda Mac mikrofonidan yoziş",
                    detail: "Naushnik mikrofoni yoqilsa, musiqa sifati qönğiroq darajasiga tuşadi. Mac qopqoği yopiq bölsa, buni öçiring.",
                    isOn: $settings.avoidsBluetoothMicrophone)
            }
            .padding(.top, 20)
        }
    }
}

/// A small screen with the capsule where it would appear.
private struct PlacementButton: View {
    let position: CapsulePosition
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(.primary.opacity(0.06))
                .overlay(alignment: position == .bottom ? .bottom : .top) {
                    Capsule()
                        .fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.35)))
                        .frame(width: 22, height: 6)
                        .padding(.vertical, 6)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.12)), lineWidth: isSelected ? 2 : 1)
                }
                .frame(width: 58, height: 38)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(Text(position.title))
        .accessibilityLabel(Text(position.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Languages

private struct LanguagesPage: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ModelManager.self) private var models

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 0) {
            if models.companionDescriptor != nil {
                SwitchRow(
                    title: "Tilni avtomatik aniqlaş",
                    detail: "Özbekça, inglizça yoki rusça gapiring: Labbay tilni ovozdan aniqlaydi.",
                    isOn: Binding { settings.automaticLanguage } set: { models.setAutomaticLanguage($0) })
                SwitchRow(
                    title: "Aralaş nutq",
                    detail: "Özbekça gap içidagi inglizça va rusça sözlarni ham yozadi. Rusça sözlar kirillda çiqadi.",
                    isOn: $settings.mixedSpeech)
                    .disabled(!settings.automaticLanguage)
                    .opacity(settings.automaticLanguage ? 1 : 0.45)
                if case .failed(let reason) = models.automaticStatus {
                    Text(reason).font(.system(size: 12)).foregroundStyle(.red).padding(.top, 8)
                }
            }

            SectionTitle("Modellar")
            ForEach(ModelCatalog.models) { ModelRow(model: $0) }
            if models.usesCustomModel {
                SettingRow(title: Text("Mahalliy fayl"), detail: Text(verbatim: models.selectedModelName)) {
                    ModelStatusLabel(status: models.status)
                }
            }
            HStack(spacing: 8) {
                Button("Fayl tanlaş…") { models.chooseLocalFile() }
                Button("Finder’da körsatiş") { models.revealInFinder() }
            }
            .buttonStyle(PillButtonStyle())
            .padding(.top, 14)

            if models.availableLanguages.count > 1 {
                SectionTitle("Taniş tili va yozuvi")
                ForEach(models.availableLanguages, id: \.self) { code in
                    SettingRow(title: Text(verbatim: ModelCatalog.languageName(for: code))) {
                        Toggle(isOn: Binding {
                            models.activeLanguages.contains(code)
                        } set: { models.setLanguage(code, enabled: $0) }) { Text(verbatim: code) }
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .labelsHidden()
                    }
                }
            }

            SectionTitle("Aniqlik")
            SwitchRow(
                title: "Beam search",
                detail: "Yakuniy matn uçun bir neçta variant soliştiriladi: aniqroq, lekin biroz sekinroq.",
                isOn: $settings.beamSearch)
        }
    }
}

private struct ModelRow: View {
    let model: ModelDescriptor
    @Environment(AppSettings.self) private var settings
    @Environment(ModelManager.self) private var models

    private var isSelected: Bool { settings.selectedModelID == model.id }

    var body: some View {
        SettingRow(
            title: Text(verbatim: ModelCatalog.displayName(for: model)),
            detail: Text(verbatim: ModelSettingsSize.megabytes(model.unpackedSize))
        ) {
            if isSelected {
                selectedControl
            } else if models.automaticStatus != nil, models.companionDescriptor?.id == model.id {
                if models.automaticStatus == .ready {
                    Text("Avtomatik işlatiladi").font(.system(size: 12)).foregroundStyle(.secondary)
                } else if let status = models.automaticStatus {
                    ModelStatusLabel(status: status)
                }
            } else if models.isDownloaded(model) {
                Button("Tanlaş") { models.select(model) }.buttonStyle(PillButtonStyle())
            } else {
                Button("Yuklab oliş") { models.download(model) }.buttonStyle(PillButtonStyle())
            }
        }
    }

    @ViewBuilder
    private var selectedControl: some View {
        switch models.status {
        case .downloading(let fraction):
            HStack(spacing: 10) {
                ProgressView(value: fraction).frame(width: 90)
                Button("Bekor qiliş") { models.cancelDownload() }.buttonStyle(PillButtonStyle())
            }
        case .missing:
            Button("Yuklab oliş") { models.download(model) }.buttonStyle(PillButtonStyle(prominent: true))
        case .failed:
            HStack(spacing: 10) {
                ModelStatusLabel(status: models.status)
                Button("Qayta yuklab oliş") { models.download(model) }.buttonStyle(PillButtonStyle())
            }
        case .ready, .loading, .unpacking:
            ModelStatusLabel(status: models.status)
        }
    }
}

private struct ModelStatusLabel: View {
    let status: ModelManager.Status

    var body: some View {
        Group {
            switch status {
            case .ready: Label("Tanlangan", systemImage: "checkmark").foregroundStyle(.tint)
            case .missing: Text("Yuklab olinmagan").foregroundStyle(.secondary)
            case .downloading(let fraction): Text("Yuklab olinmoqda… \(Int(fraction * 100))%").foregroundStyle(.secondary)
            case .unpacking, .loading: Text("Yuklanmoqda…").foregroundStyle(.secondary)
            case .failed(let reason): Text(verbatim: reason).foregroundStyle(.red).lineLimit(3)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .monospacedDigit()
    }
}

// MARK: - Text

private struct TextPage: View {
    @Environment(AppSettings.self) private var settings

    /// The settings below, applied to one sentence.
    private var preview: String {
        settings.textOptions.process("Şu kuni sanʼat haqida özbekça gaplaşdik, keyin töğri uyga...", language: "uz-Latn")
    }

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: preview)
                .font(.system(size: 17))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(settings.theme.frame.opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.bottom, 12)

            SettingRow("Alifbo", detail: "Faqat özbekça matn uçun.") {
                Picker("Alifbo", selection: $settings.oldLatin) {
                    Text(verbatim: "o' g' sh ch").tag(true)
                    Text(verbatim: "ö ğ ş ç").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
            SettingRow("Apostrof", detail: "“maʼno”, “sanʼat” kabi sözlardagi belgi.") {
                Picker("Apostrof", selection: $settings.apostropheStyle) {
                    ForEach(ApostropheStyle.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .fixedSize()
            }
            SwitchRow(
                title: "Tugallanmagan gap oxiridagi “...” ni olib taşlaş",
                detail: "Gap örtasida tugmani qöyib yuborsangiz, model oxiriga “...” qöyadi.",
                isOn: $settings.stripTrailingEllipsis)
        }
    }
}

// MARK: - Permissions

private struct PermissionsPage: View {
    @Environment(PermissionsManager.self) private var permissions
    @Environment(DictationController.self) private var dictation

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PermissionRow(kind: .microphone, status: permissions.microphone)
            PermissionRow(kind: .accessibility, status: permissions.accessibility)
            // Only when the key still is not heard with Accessibility granted.
            if permissions.accessibility == .granted, !dictation.isHotkeyActive {
                PermissionRow(kind: .inputMonitoring, status: permissions.inputMonitoring)
            }
            Text("Ruxsat berilişi bilan Labbay uni darhol payqaydi, qayta işga tuşiriş şart emas.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.top, 14)
        }
        .onAppear { permissions.beginWatching() }
        .onDisappear { permissions.endWatching() }
    }
}

/// One permission: what it is for, whether it is granted, and a button to grant it.
private struct PermissionRow: View {
    let kind: PermissionKind
    let status: PermissionStatus

    @Environment(PermissionsManager.self) private var permissions

    var body: some View {
        SettingRow(title: Text(kind.title), detail: Text(kind.explanation)) {
            if status == .granted {
                Label("Berilgan", systemImage: "checkmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tint)
            } else {
                Button("Ruxsat beriş") { permissions.request(kind) }
                    .buttonStyle(PillButtonStyle(prominent: true))
            }
        }
    }
}

// MARK: - App

private struct AppPage: View {
    @Environment(AppSettings.self) private var settings
    @Environment(UpdateChecker.self) private var updates
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var launchError: String?
    @State private var languageAtLaunch: InterfaceLanguage?

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 0) {
            SettingRow("Interfeys tili") {
                HStack(spacing: 8) {
                    if let languageAtLaunch, languageAtLaunch != settings.interfaceLanguage {
                        Button("Qayta işga tuşiriş") { AppRelaunch.relaunch() }.buttonStyle(PillButtonStyle(prominent: true))
                    }
                    Picker("Interfeys tili", selection: $settings.interfaceLanguage) {
                        ForEach(InterfaceLanguage.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            SwitchRow(title: "Tizimga kirganda işga tuşiriş", isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
            if let launchError {
                Text(verbatim: launchError).font(.system(size: 12)).foregroundStyle(.red).padding(.vertical, 8)
            }
            SwitchRow(
                title: "Yangilanişlarni avtomatik tekşiriş",
                detail: "Kuniga bir marta GitHub’dan söraladi. Örnatişdan oldin sizdan söraladi.",
                isOn: $settings.checksForUpdates)
            SettingRow(title: Text("Versiya \(UpdateChecker.currentVersion?.description ?? "?")"), detail: updateStatus) {
                updateButton.buttonStyle(PillButtonStyle())
            }

            SectionTitle("Labbay nimalardan yasalgan")
            Credit("Gapir", "Labbay şu ilova asosida qurilgan. Muallif: dilkhushvakhabov.", "https://github.com/dilkhushvakhabov/gapir")
            Credit("tinyasr", "Nutqni taniş kutubxonasi va modellari. Muallif: dkaraush.", "https://github.com/dkaraush/tinyasr")
            Credit("tinylid", "Tilni ovozdan aniqlaş. Muallif: dkaraush.", "https://github.com/dkaraush/tinylid")
            Credit("kotib.ai", "Özbek tili modeli kotib.ai bilan hamkorlikda öqitilgan.", "https://kotib.ai/")
            Credit("Silero VAD", "Nutq bor-yöqligini aniqlaş. MIT litsenziyasi.", "https://github.com/snakers4/silero-vad")
            Credit("YODAS v3", "Modellar asosan şu ovozlar töplamida öqitilgan. CC BY 3.0.", "https://huggingface.co/datasets/espnet/yodas3")
            Credit("GPL-3.0-or-later", "Labbay erkin dastur. Heç qanday kafolat berilmaydi.", "https://www.gnu.org/licenses/gpl-3.0.html")
        }
        .onAppear {
            if languageAtLaunch == nil { languageAtLaunch = settings.interfaceLanguage }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private var updateStatus: Text? {
        switch updates.installer.phase {
        case .preparing: return Text("Yangilaniş yuklab olinmoqda…")
        case .ready(let version), .installing(let version): return Text("Yangi versiya tayyor: \(version.description)")
        case .idle, .failed, .unsupported: break
        }
        switch updates.status {
        case .unknown: return nil
        case .checking: return Text("Tekşirilmoqda…")
        case .upToDate: return Text("Sizda eng yangi versiya")
        case .available(let version): return Text("Yangi versiya bor: \(version.description)")
        case .failed: return Text("Tekşirib bölmadi")
        }
    }

    @ViewBuilder
    private var updateButton: some View {
        switch updates.installer.phase {
        case .ready, .installing:
            Button("Örnatiş…") { AppEnvironment.shared.windows.showUpdate(byUser: true) }
        case .preparing:
            ProgressView().controlSize(.small)
        case .idle, .failed, .unsupported:
            if updates.availableVersion != nil {
                Button("Yuklab oliş") { updates.openReleasesPage() }
            } else {
                Button("Hozir tekşiriş") { Task { await updates.checkNow() } }
                    .disabled(updates.status == .checking)
            }
        }
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        guard enabled != (service.status == .enabled) else { return }
        do {
            if enabled { try service.register() } else { try service.unregister() }
            launchError = nil
        } catch {
            launchError = error.localizedDescription
            launchAtLogin = service.status == .enabled
        }
    }
}

private struct Credit: View {
    let name: String
    let detail: LocalizedStringKey
    let address: String

    init(_ name: String, _ detail: LocalizedStringKey, _ address: String) {
        self.name = name
        self.detail = detail
        self.address = address
    }

    var body: some View {
        SettingRow(title: Text(verbatim: name), detail: Text(detail)) {
            if let url = URL(string: address) {
                Link(destination: url) { Image(systemName: "arrow.up.right").foregroundStyle(.tint).frame(width: 28, height: 28) }
                    .accessibilityLabel(Text(verbatim: name))
            }
        }
    }
}
