// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Testing

@Suite("Automatic language")
struct LanguageTests {
    private let uzbekFirst = RecognitionPlan.Automatic(uzbekIsSelected: true, uzbekLanguages: ["uz-Latn"])
    private let englishFirst = RecognitionPlan.Automatic(uzbekIsSelected: false, uzbekLanguages: ["uz-Cyrl"])

    @Test("each language goes to the model that knows it")
    func routing() {
        #expect(!uzbekFirst.usesCompanion(for: "uz"))
        #expect(uzbekFirst.usesCompanion(for: "en"))
        #expect(uzbekFirst.usesCompanion(for: "ru"))
        #expect(englishFirst.usesCompanion(for: "uz"))
        #expect(!englishFirst.usesCompanion(for: "ru"))
        #expect(englishFirst.codes(for: "uz") == ["uz-Cyrl"])
        #expect(RecognitionPlan.companion(of: "uz") == "en-ru-uk")
        #expect(RecognitionPlan.companion(of: "tr-az") == nil)
    }

    @Test("an unsure English or Russian guess lets the recognizer choose")
    func unsure() {
        #expect(uzbekFirst.finalCodes(for: .init(language: "en", probability: 0.9)) == ["en"])
        #expect(uzbekFirst.finalCodes(for: .init(language: "ru", probability: 0.4)) == ["en", "ru"])
        #expect(uzbekFirst.finalCodes(for: .init(language: "uz", probability: 0.4)) == ["uz-Latn"])
    }

    @Test("speech is kept and long pauses are dropped, also from a quiet microphone")
    func speechOnly() {
        for level: Float in [0.3, 0.001] {
            var samples = [Float](repeating: 0, count: 16_000 * 4)
            for index in 16_000..<32_000 { samples[index] = level * sin(Float(index) * 0.1) }
            let speech = LanguageDetector.speechOnly(samples)
            #expect(speech.count >= 16_000 && speech.count < 25_000)
        }
        #expect(LanguageDetector.speechOnly([]).isEmpty)
    }
}
