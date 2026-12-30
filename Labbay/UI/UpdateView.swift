// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Asks about a downloaded update: install it and start again, or later.
struct UpdateView: View {
    @Environment(UpdateChecker.self) private var updates
    @Environment(AppSettings.self) private var settings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let close: () -> Void

    var body: some View {
        let phase = updates.installer.phase
        VStack(alignment: .leading, spacing: 0) {
            title(for: phase)
                .font(.system(size: 20, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)

            message(for: phase)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)

            footnote(for: phase)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.top, 12)

            actions(for: phase)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .trailing)
                .padding(.top, 22)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheetSurface()
        .padding([.horizontal, .bottom], 8)
        .padding(.top, 34)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .windowFrame(settings.theme)
        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: phase)
    }

    // MARK: Pieces

    @ViewBuilder
    private func title(for phase: UpdateInstaller.Phase) -> some View {
        switch phase {
        case .ready(let version), .installing(let version):
            Text("Labbay \(version.description) tayyor")
        case .failed, .unsupported:
            Text("Yangilanişni örnatib bölmadi")
        case .idle, .preparing:
            Text("Yangilaniş yuklab olinmoqda…")
        }
    }

    @ViewBuilder
    private func message(for phase: UpdateInstaller.Phase) -> some View {
        switch phase {
        case .ready, .installing, .idle, .preparing:
            Text("Yangi versiya yuklab olindi va tekşirildi. Örnatiş uçun Labbay bir zumga yopilib, qayta oçiladi.")
        case .failed, .unsupported:
            Text("Labbay özgarmadi. Yangi versiyani sahifadan yuklab olib, qölda örnatişingiz mumkin.")
        }
    }

    @ViewBuilder
    private func actions(for phase: UpdateInstaller.Phase) -> some View {
        switch phase {
        case .ready:
            HStack(spacing: 10) {
                Button("Keyinroq", action: close)
                    .buttonStyle(PillButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button {
                    updates.installer.install()
                } label: {
                    Text("Örnatiş va qayta oçiş")
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
        case .installing, .preparing, .idle:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Örnatilmoqda…").foregroundStyle(.secondary)
            }
        case .failed, .unsupported:
            HStack(spacing: 10) {
                Button("Yopiş", action: close)
                    .buttonStyle(PillButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button {
                    updates.openReleasesPage()
                    close()
                } label: {
                    Text("Sahifani oçiş")
                }
                .buttonStyle(PillButtonStyle(prominent: true))
                .keyboardShortcut(.defaultAction)
            }
        }
    }

    @ViewBuilder
    private func footnote(for phase: UpdateInstaller.Phase) -> some View {
        HStack(spacing: 6) {
            if let current = UpdateChecker.currentVersion {
                Text("Sizdagi versiya: \(current.description)")
            }
            if case .ready(let version) = phase, let page = updates.notesPage(for: version) {
                Text(verbatim: "·")
                Link(destination: page) { Text("Nimalar yangi?").foregroundStyle(.tint) }
            }
        }
    }
}
