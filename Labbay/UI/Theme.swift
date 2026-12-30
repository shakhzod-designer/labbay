// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The colour of the app: the window frame, the capsule and everything that can be pressed.
enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case turquoise, pomegranate, saffron, mountain, night

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .turquoise: "Feruza"
        case .pomegranate: "Anor"
        case .saffron: "Zaʼfaron"
        case .mountain: "Toğ"
        case .night: "Tun"
        }
    }

    /// The window around the sheet.
    var frame: Color {
        switch self {
        case .turquoise: .adaptive(0xB9DEDA, 0x17393A)
        case .pomegranate: .adaptive(0xF0C6C1, 0x45201F)
        case .saffron: .adaptive(0xF0DAA6, 0x3D3014)
        case .mountain: .adaptive(0xCBDDBA, 0x27361F)
        case .night: .adaptive(0xD3D8E0, 0x22262E)
        }
    }

    /// Fills and symbols on the sheet: at least 4.5:1 against it.
    var accent: Color {
        switch self {
        case .turquoise: .adaptive(0x0B726E, 0x6CCFC6)
        case .pomegranate: .adaptive(0xB02E3A, 0xF39A98)
        case .saffron: .adaptive(0x8A5A00, 0xEBBB57)
        case .mountain: .adaptive(0x44702A, 0xA9D184)
        case .night: .adaptive(0x3B4657, 0xBFC9DA)
        }
    }

    /// The capsule floats over any app, so it is dark in both appearances.
    var capsule: Color {
        switch self {
        case .turquoise: Color(hex: 0x102B2C)
        case .pomegranate: Color(hex: 0x331718)
        case .saffron: Color(hex: 0x2C220D)
        case .mountain: Color(hex: 0x1B2715)
        case .night: Color(hex: 0x191C22)
        }
    }

    /// Bars and the check mark on the capsule.
    var capsuleAccent: Color {
        switch self {
        case .turquoise: Color(hex: 0x7FE0D6)
        case .pomegranate: Color(hex: 0xFFA9A5)
        case .saffron: Color(hex: 0xF5C967)
        case .mountain: Color(hex: 0xB8E092)
        case .night: Color(hex: 0xD3DCEB)
        }
    }

    static let sheet = Color.adaptive(0xFFFFFF, 0x1B1C1E)
    static let onAccent = Color.adaptive(0xFFFFFF, 0x101214)
}

extension Color {
    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }
}

private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Window

/// The look every Labbay window shares: a tinted, slightly see-through frame that holds a
/// sidebar, and one solid sheet with the content.
struct FramedWindow<Sidebar: View, Content: View>: View {
    @ViewBuilder var sidebar: Sidebar
    @ViewBuilder var content: Content

    @Environment(AppSettings.self) private var settings

    static var sidebarWidth: CGFloat { 196 }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 44) // the window's buttons
                .padding([.horizontal, .bottom], 10)
                .frame(width: Self.sidebarWidth)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .sheetSurface()
                .padding([.vertical, .trailing], 8)
        }
        .windowFrame(settings.theme)
    }
}

extension View {
    func sheetSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return background(AppTheme.sheet, in: shape)
            .clipShape(shape)
            .shadow(color: .black.opacity(0.14), radius: 5, y: 1)
    }

    func windowFrame(_ theme: AppTheme) -> some View {
        background {
            ZStack {
                VisualEffectBlur(material: .underWindowBackground)
                theme.frame.opacity(0.86)
            }
        }
        .ignoresSafeArea()
        .tint(theme.accent)
    }
}

// MARK: - Controls

/// The app's button. It gives a little under the pointer; the main one carries the accent.
struct PillButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        Pill(configuration: configuration, prominent: prominent)
    }

    private struct Pill: View {
        let configuration: Configuration
        let prominent: Bool
        @State private var hovers = false
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            configuration.label
                .font(.system(size: 13, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(prominent ? AnyShapeStyle(AppTheme.onAccent) : AnyShapeStyle(.primary))
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                    if prominent {
                        shape.fill(.tint).brightness(hovers ? 0.05 : 0)
                    } else {
                        shape.fill(.primary.opacity(hovers ? 0.11 : 0.07))
                    }
                }
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.4)
                .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
                .onHover { hovers = $0 }
        }
    }
}

/// A key as it looks on the keyboard. It goes down while the real one is held.
struct KeyCap: View {
    let choice: HotkeyChoice
    var size: CGFloat = 64
    var isSelected = true
    var isDown = false

    private var legend: String {
        switch choice {
        case .rightOption, .leftOption: "option"
        case .rightCommand: "command"
        case .fn: "fn"
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.17, style: .continuous)
        let depth = size * 0.05
        ZStack(alignment: .bottom) {
            shape.fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(0.18)))
                .brightness(isSelected ? -0.14 : 0)
            VStack(alignment: .leading) {
                Image(systemName: choice.symbol)
                    .font(.system(size: size * 0.24, weight: .medium))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Spacer(minLength: 0)
                Text(verbatim: legend)
                    .font(.system(size: max(9, size * 0.17), weight: .medium))
            }
            .padding(size * 0.14)
            .foregroundStyle(isSelected ? AnyShapeStyle(AppTheme.onAccent) : AnyShapeStyle(.primary.opacity(0.8)))
            .background {
                if isSelected { shape.fill(.tint) } else { shape.fill(AppTheme.sheet).overlay(shape.fill(.primary.opacity(0.06))) }
            }
            .padding(.bottom, depth)
            .offset(y: isDown ? depth : 0)
        }
        .frame(width: size * 1.22, height: size)
        .animation(.easeOut(duration: 0.08), value: isDown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(choice.title))
    }
}
