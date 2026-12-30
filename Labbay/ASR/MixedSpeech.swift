// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Uzbek speech with English or Russian in it.
///
/// The Uzbek recognizer leaves out most foreign stretches: there is speech, but no words. So
/// where its words leave a gap that is not a pause, the other model hears that piece alone,
/// and its words go into the gap.
enum MixedSpeech {
    /// Shorter gaps are ordinary: filling them put invented words into plain Uzbek (measured).
    static let minimumGap = 0.7
    /// How much of a gap must be sound.
    private static let minimumSound = 0.8
    private static let maximumGaps = 12
    private static let sampleRate = 16_000

    static func complete(
        _ transcript: ASRTranscript, samples: [Float], with other: ASREngine, beam: Int
    ) throws -> ASRTranscript {
        // Nothing recognized at all is silence or noise, not a gap.
        guard !transcript.words.isEmpty else { return transcript }
        let started = Date()
        let sound = LanguageDetector.soundFrames(samples)
        var words = transcript.words
        // From the end, so the indices of earlier gaps stay valid.
        for gap in gaps(in: words, sound: sound).prefix(maximumGaps).reversed() {
            let from = max(0, Int((gap.start - 0.1) * Double(sampleRate)))
            let to = min(samples.count, Int((gap.end + 0.1) * Double(sampleRate)))
            guard from < to else { continue }
            let piece = [Float](repeating: 0, count: sampleRate / 5) + samples[from..<to]
                + [Float](repeating: 0, count: sampleRate * 3 / 10)
            let heard = try other.transcribe(piece, languages: ["en", "ru"], beam: beam).words
            insert(heard, into: &words, at: gap)
        }
        var result = transcript
        result.words = words
        result.text = words.joinedText
        result.processingTime += Date().timeIntervalSince(started)
        return result
    }

    struct Gap: Equatable {
        /// The word the gap comes before (`words.count`: after the last).
        var index: Int
        var start: Double
        var end: Double
    }

    /// Stretches between words that are long enough and full of sound.
    static func gaps(in words: [ASRWord], sound: [Bool]) -> [Gap] {
        let frame = Double(LanguageDetector.frameLength) / Double(sampleRate)
        let duration = Double(sound.count) * frame
        var result: [Gap] = []
        var end = 0.0
        for index in 0...words.count {
            let next = index < words.count ? words[index].start : duration
            if next - end >= minimumGap {
                let frames = sound[min(sound.count, Int(end / frame))..<min(sound.count, max(Int(end / frame), Int(next / frame)))]
                if Double(frames.count(where: { $0 })) * frame >= minimumGap * minimumSound {
                    result.append(Gap(index: index, start: end, end: next))
                }
            }
            if index < words.count { end = max(end, words[index].end) }
        }
        return result
    }

    /// The piece was heard as a sentence of its own: it becomes part of the one around it.
    static func insert(_ heard: [ASRWord], into words: inout [ASRWord], at gap: Gap) {
        guard let first = heard.first, let last = heard.last else { return }
        let marks = CharacterSet(charactersIn: ".…")
        var added = heard.map { ASRWord(text: $0.text, start: gap.start, end: gap.end, join: $0.join) }
        added[added.count - 1] = ASRWord(text: last.text.trimmingTrailing(marks), start: gap.start, end: gap.end, join: last.join)

        var startsSentence = gap.index == 0
        if gap.index > 0 {
            let before = words[gap.index - 1]
            if before.text.hasSuffix("...") || before.text.hasSuffix("…") {
                // Uzbek broke off here only because the next words were foreign.
                words[gap.index - 1] = ASRWord(text: before.text.trimmingTrailing(marks), start: before.start, end: before.end, join: before.join)
            } else {
                startsSentence = before.text.last.map { ".?!".contains($0) } ?? false
            }
        }
        if !startsSentence {
            let text = added[0].text
            // "Meeting" → "meeting", but "I", "I'm" and "API" stay.
            let isPronoun = first.text == "I" || first.text.hasPrefix("I'") || first.text.hasPrefix("I’")
            if !isPronoun, !text.dropFirst().contains(where: \.isUppercase) {
                added[0] = ASRWord(text: text.prefix(1).lowercased() + text.dropFirst(), start: gap.start, end: gap.end, join: first.join)
            }
        }
        words.insert(contentsOf: added.filter { !$0.text.isEmpty }, at: gap.index)
    }
}

private extension String {
    func trimmingTrailing(_ set: CharacterSet) -> String {
        var view = Substring(self)
        while let last = view.unicodeScalars.last, set.contains(last) { view.unicodeScalars.removeLast() }
        return String(view)
    }
}
