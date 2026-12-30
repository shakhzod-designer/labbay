// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import TinyASR

/// What to recognize a dictation in.
struct RecognitionPlan: Equatable, Sendable {
    /// The selected model's languages: used as they are when `automatic` is nil.
    var languages: [String]
    var automatic: Automatic?

    /// The language is detected, among Uzbek, English and Russian.
    struct Automatic: Equatable, Sendable {
        /// The selected model is the Uzbek one (else it is en-ru-uk, and Uzbek the companion).
        var uzbekIsSelected: Bool
        /// How to write Uzbek: the codes picked for the Uzbek model.
        var uzbekLanguages: [String]
        /// Look for English and Russian words inside Uzbek speech (see `MixedSpeech`).
        var mixed = false
    }

    /// The two models automatic detection needs; each is the other's companion.
    static func companion(of modelID: String) -> String? {
        switch modelID {
        case "uz": "en-ru-uk"
        case "en-ru-uk": "uz"
        default: nil
        }
    }
}

extension RecognitionPlan.Automatic {
    /// Whether the companion model, not the selected one, knows `language`.
    func usesCompanion(for language: String) -> Bool { (language == "uz") != uzbekIsSelected }

    /// The model's own codes for a detected language.
    func codes(for language: String) -> [String] { language == "uz" ? uzbekLanguages : [language] }

    /// The codes for the final pass. An unsure guess between English and Russian is left to the
    /// recognizer, which tries both and keeps the surer text: one model knows them both.
    func finalCodes(for guess: LanguageGuess) -> [String] {
        if guess.language == "uz" { return uzbekLanguages }
        return guess.probability >= LanguageDetector.finalMinimum ? [guess.language] : ["en", "ru"]
    }
}

/// What tinylid makes of a stretch of speech, limited to the languages asked about.
struct LanguageGuess: Equatable, Sendable {
    /// "uz", "en" or "ru".
    var language: String
    var probability: Double
}

/// Spoken language identification with tinylid, the way Telegram picks a model for dictation:
/// it hears the speech first, then the recognizer that knows the language gets it.
///
/// Not tied to a thread, but its calls block: `TranscriptionService` owns the only instance.
final class LanguageDetector {
    static let languages = ["uz", "en", "ru"]

    /// While recording: after this many seconds of speech, a guess at least this sure counts.
    /// The values are those of the tinyasr demo.
    static let liveChecks: [(seconds: Double, minimum: Double)] = [
        (1, 0.85), (2, 0.75), (5, 0.6), (10, 0.6), (20, 0.6),
    ]
    /// Less speech than this says nothing about the language.
    static let minimumSpeech = 0.5
    /// The guess on the finished recording is taken as certain from here on.
    static let finalMinimum = 0.6
    /// tinylid hears no more than this.
    static let window = 30.0

    private static let sampleRate = 16_000
    private let model: OpaquePointer
    private let codes: [String]

    init?(modelData: Data, threads: Int = ASREngine.recommendedThreadCount) {
        let loaded: OpaquePointer? = modelData.withUnsafeBytes {
            tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, modelData.count)
        }
        guard let loaded else { return nil }
        model = loaded
        codes = (0..<tinylid_num_languages(loaded)).map { index in
            tinylid_language(loaded, index).map { String(cString: $0) } ?? ""
        }
        guard Self.languages.allSatisfy(codes.contains) else {
            tinylid_free(loaded)
            return nil
        }
        tinylid_set_threads(loaded, UInt32(max(1, threads)))
    }

    deinit { tinylid_free(model) }

    /// The likeliest of `languages` for `speech` (16 kHz, pauses removed); nil if it cannot say.
    func detect(_ speech: ArraySlice<Float>) -> LanguageGuess? {
        guard !speech.isEmpty else { return nil }
        var probabilities = [Float](repeating: 0, count: codes.count)
        let status = speech.withUnsafeBufferPointer { audio in
            tinylid_predict_parallel(model, audio.baseAddress, audio.count, UInt32(Self.sampleRate), 0, &probabilities)
        }
        guard status == 0 else { return nil }
        // A neighbour outside the list (Ukrainian, say) lends its probability to the closest one.
        var limited = probabilities
        guard tinylid_restrict(model, probabilities, Self.languages.joined(separator: ","), &limited) == 0 else {
            return nil
        }
        let listed = Self.languages.compactMap { code in
            codes.firstIndex(of: code).map { LanguageGuess(language: code, probability: Double(limited[$0])) }
        }
        return listed.max { $0.probability < $1.probability }
    }

    /// The guess on a finished recording. When the whole of it is unsure, one clearly Uzbek
    /// stretch decides: plain English or Russian has none (measured), mixed speech does.
    func detectFinal(_ speech: ArraySlice<Float>) -> LanguageGuess? {
        guard let whole = detect(speech) else { return nil }
        guard whole.language != "uz", whole.probability < Self.finalMinimum else { return whole }
        let length = 2 * Self.sampleRate
        var start = speech.startIndex
        while start + length <= speech.endIndex {
            if let part = detect(speech[start..<start + length]), part.language == "uz", part.probability >= 0.5 {
                return part
            }
            start += length
        }
        return whole
    }

    /// Samples in one frame of `soundFrames`: 30 ms.
    static let frameLength = 480

    /// Which 30 ms frames are well over the recording's own noise floor.
    static func soundFrames(_ samples: [Float]) -> [Bool] {
        let hop = frameLength
        let frames = samples.count / hop
        guard frames > 0 else { return [] }
        let levels: [Float] = samples.withUnsafeBufferPointer { audio in
            (0..<frames).map { frame in
                var energy: Float = 0
                for index in frame * hop..<(frame + 1) * hop { energy += audio[index] * audio[index] }
                return 10 * log10(energy / Float(hop) + 1e-12)
            }
        }
        let sorted = levels.sorted()
        // A quiet microphone can stay under -55 dBFS altogether, and one that never pauses has
        // no floor to speak of: whatever is within 20 dB of the loud parts is speech too.
        let loud = sorted[frames * 95 / 100]
        let threshold = min(max(sorted[frames / 10] + 12, -55), loud - 20)
        return levels.map { $0 > threshold }
    }

    /// Only the speech: the frames with sound and 200 ms around them. Pauses and room noise
    /// tell nothing about the language.
    static func speechOnly(_ samples: [Float]) -> [Float] {
        let sound = soundFrames(samples)
        let frames = sound.count
        let padding = 7
        var keep = [Bool](repeating: false, count: frames)
        for frame in 0..<frames where sound[frame] {
            for near in max(0, frame - padding)...min(frames - 1, frame + padding) { keep[near] = true }
        }
        var speech: [Float] = []
        speech.reserveCapacity(samples.count)
        for frame in 0..<frames where keep[frame] {
            speech.append(contentsOf: samples[frame * frameLength..<(frame + 1) * frameLength])
        }
        return speech
    }
}
