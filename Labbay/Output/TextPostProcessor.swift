// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// What to do with apostrophes in Uzbek text (the tutuq belgisi, as in "maʼno").
enum ApostropheStyle: String, CaseIterable, Identifiable, Sendable {
    /// Leave the text as the model wrote it.
    case keep
    /// U+02BB MODIFIER LETTER TURNED COMMA: ʻ
    case modifierLetter
    /// U+0027 APOSTROPHE: '
    case ascii

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .keep: "Özgarişsiz qoldiriş"
        case .modifierLetter: "ʻ belgisiga keltiriş (U+02BB)"
        case .ascii: "Oddiy ' belgisiga keltiriş (ASCII)"
        }
    }

    var replacement: Character? {
        switch self {
        case .keep: nil
        case .modifierLetter: "\u{02BB}"
        case .ascii: "'"
        }
    }
}

/// Turns the recognizer's text into the text to type.
///
/// The Uzbek model writes the new Latin alphabet (ö, ğ, ş, ç). That is kept as it is, unless
/// `oldLatin` asks for the earlier spelling (o', g', sh, ch).
struct TextPostProcessor: Equatable, Sendable {
    var apostropheStyle: ApostropheStyle = .keep
    /// tinyasr ends a recording that stops mid-sentence with "..." (its end-of-turn head
    /// thinks the speaker would go on). When dictating in several short holds that mark is
    /// noise, so it is dropped by default.
    var stripTrailingEllipsis = true
    /// Write Uzbek as o', g', sh, ch instead of ö, ğ, ş, ç.
    var oldLatin = false

    /// Characters people and models use for an apostrophe inside a word.
    static let apostropheLike: Set<Character> = ["'", "\u{2018}", "\u{2019}", "\u{02BB}", "\u{02BC}", "`", "\u{00B4}"]

    /// - Parameter language: the recognizer's language code ("uz-Latn"); apostrophes are only
    ///   normalized in Uzbek, where they are a letter, not in English contractions or quotes.
    func process(_ text: String, language: String?) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !result.isEmpty else { return "" }

        if stripTrailingEllipsis, result.hasSuffix("...") {
            result = String(result.dropLast(3)).trimmingCharacters(in: .whitespaces)
            // Nothing but the mark: no speech.
            if !result.contains(where: { $0.isLetter || $0.isNumber }) { return "" }
        }

        if let replacement = apostropheStyle.replacement, Self.isUzbek(language) {
            result = Self.normalizeApostrophes(in: result, to: replacement)
        }
        return respell(result, language: language)
    }

    /// The old Latin spelling when it is asked for and the text is Uzbek; else `text` itself.
    /// Runs after the apostrophes are normalized, so the ones it adds are not taken for quotes.
    func respell(_ text: String, language: String?) -> String {
        guard oldLatin, Self.isUzbek(language) else { return text }
        return Self.oldLatin(text, apostrophe: apostropheStyle.replacement ?? "'")
    }

    static func oldLatin(_ text: String, apostrophe: Character) -> String {
        let characters = Array(text)
        var output = ""
        output.reserveCapacity(characters.count + 8)
        for (index, character) in characters.enumerated() {
            switch character {
            case "ö": output.append("o"); output.append(apostrophe)
            case "Ö": output.append("O"); output.append(apostrophe)
            case "ğ": output.append("g"); output.append(apostrophe)
            case "Ğ": output.append("G"); output.append(apostrophe)
            case "ş": output.append("sh")
            case "ç": output.append("ch")
            case "Ş", "Ç":
                // "Şahar" → "Shahar", but "ŞAHAR" → "SHAHAR" and "BOŞ" → "BOSH".
                let next = index + 1 < characters.count ? characters[index + 1] : " "
                let previous = index > 0 ? characters[index - 1] : " "
                let allCaps = next.isLetter ? next.isUppercase : previous.isUppercase
                output.append(character == "Ş" ? "S" : "C")
                output.append(allCaps ? "H" : "h")
            default: output.append(character)
            }
        }
        return output
    }

    static func isUzbek(_ language: String?) -> Bool {
        guard let language else { return false }
        return language.lowercased().hasPrefix("uz")
    }

    /// Replaces apostrophe-like characters that follow a letter: the apostrophe inside or at
    /// the end of a word. Quotation marks are left alone: one that does not follow a letter
    /// opens a quote, and the next one at the end of a word closes it.
    static func normalizeApostrophes(in text: String, to replacement: Character) -> String {
        let characters = Array(text)
        var output = ""
        output.reserveCapacity(characters.count)
        var quoteIsOpen = false
        for (index, character) in characters.enumerated() {
            guard apostropheLike.contains(character) else {
                output.append(character)
                continue
            }
            let followsLetter = index > 0 && characters[index - 1].isLetter
            let precedesLetter = index + 1 < characters.count && characters[index + 1].isLetter
            if !followsLetter {
                quoteIsOpen = true
                output.append(character)
            } else if quoteIsOpen && !precedesLetter {
                quoteIsOpen = false
                output.append(character)
            } else {
                output.append(replacement)
            }
        }
        return output
    }
}
