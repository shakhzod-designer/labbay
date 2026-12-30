// SPDX-License-Identifier: GPL-3.0-or-later

import Testing

@Suite("Mixed speech")
struct MixedSpeechTests {
    private func word(_ text: String, _ start: Double, _ end: Double) -> ASRWord { ASRWord(text: text, start: start, end: end) }

    @Test("a gap counts when it is long and has sound in it")
    func gaps() {
        let words = [word("Bugun", 0, 0.5), word("bor", 1.5, 2), word("ertaga", 2.3, 3)]
        let sound = [Bool](repeating: true, count: 100) // 3 s
        #expect(MixedSpeech.gaps(in: words, sound: sound) == [.init(index: 1, start: 0.5, end: 1.5)])
        #expect(MixedSpeech.gaps(in: words, sound: sound.map { _ in false }).isEmpty)
        #expect(MixedSpeech.gaps(in: [word("Ha", 0, 0.4)], sound: sound).map(\.index) == [1])
    }

    @Test("inserted words join the sentence around them")
    func insertion() {
        var words = [word("Bugun...", 0, 0.5), word("bor.", 1.5, 2)]
        MixedSpeech.insert([word("Team", 0, 0), word("meeting...", 0, 0)], into: &words, at: .init(index: 1, start: 0.5, end: 1.5))
        #expect(words.joinedText == "Bugun team meeting bor.")
        MixedSpeech.insert([word("Deadline.", 0, 0)], into: &words, at: .init(index: 4, start: 2, end: 3))
        #expect(words.joinedText == "Bugun team meeting bor. Deadline")
        var other = [word("Bu", 0, 0.5)]
        MixedSpeech.insert([word("API", 0, 0), word("I'm", 0, 0)], into: &other, at: .init(index: 1, start: 0.5, end: 1.5))
        MixedSpeech.insert([], into: &other, at: .init(index: 0, start: 0, end: 1))
        #expect(other.joinedText == "Bu API I'm")
    }
}
