// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Runs tinyasr off the main thread.
///
/// tinyasr's objects are not thread-safe and its calls block, so one `ASREngine` lives inside
/// this actor, and the actor runs on its own serial queue instead of Swift's shared pool: the
/// library asks for a thread of high quality-of-service, and a long recognition must not tie
/// up a pool thread that other async work is waiting for.
actor TranscriptionService {
    private let queue = DispatchSerialQueue(label: "uz.labbay.asr", qos: .userInteractive)

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    private let engine = ASREngine()
    private var liveGeneration = 0

    // Automatic language: a second recognizer, and tinylid to choose between the two.
    private let companion = ASREngine()
    private var detector: LanguageDetector?
    /// The last language that was certain: where the next recording starts.
    private var lastLanguage: String?

    var modelInfo: ASRModelInfo? { engine.modelInfo }

    /// Loads a recognizer and the VAD. On failure the previous model, if any, stays loaded.
    func load(modelURL: URL, vadURL: URL) throws -> ASRModelInfo {
        let started = Date()
        let info = try engine.load(modelURL: modelURL, vadURL: vadURL)
        Log.asr.info("model loaded in \(Int(Date().timeIntervalSince(started) * 1000), privacy: .public) ms: \(info.languages.joined(separator: ","), privacy: .public), \(info.threads, privacy: .public) threads")
        return info
    }

    func unload() {
        engine.unload()
    }

    /// Loads what automatic language detection needs next to the selected model.
    func loadCompanion(modelURL: URL, vadURL: URL, detectorURL: URL) throws {
        guard let loaded = LanguageDetector(modelData: try ASREngine.readModelFile(detectorURL)) else {
            throw ASRError.modelLoadFailed(reason: detectorURL.lastPathComponent)
        }
        try companion.load(modelURL: modelURL, vadURL: vadURL)
        detector = loaded
    }

    func unloadCompanion() {
        companion.unload()
        detector = nil
        lastLanguage = nil
    }

    private func engine(for language: String, _ automatic: RecognitionPlan.Automatic) -> ASREngine {
        automatic.usesCompanion(for: language) ? companion : engine
    }

    private func startLanguage(_ automatic: RecognitionPlan.Automatic) -> String {
        lastLanguage ?? (automatic.uzbekIsSelected ? "uz" : "en")
    }

    private func cancelStreams() {
        engine.cancelStream()
        companion.cancelStream()
    }

    /// The live pass: feeds the recorder's audio to a streaming session as it arrives and
    /// reports the text so far. Runs until the task is cancelled.
    ///
    /// The session's own re-decodes are greedy (`beam: 1`): this text is only shown while the
    /// user speaks, and the final pass replaces it.
    func runLive(
        recorder: AudioRecorder,
        plan: RecognitionPlan,
        onUpdate: @escaping @Sendable (_ text: String, _ language: String?) -> Void
    ) async {
        let automatic = detector != nil && companion.isLoaded ? plan.automatic : nil
        var language = automatic.map(startLanguage)
        var active = engine
        do {
            cancelStreams()
            if let automatic, let language {
                active = engine(for: language, automatic)
                try active.startStream(languages: automatic.codes(for: language), beam: 1)
            } else {
                try active.startStream(languages: plan.languages, beam: 1)
            }
        } catch {
            Log.asr.error("live session not started: \(error.localizedDescription, privacy: .public)")
            return
        }
        // This method suspends, so another live pass may start before this one notices it was
        // cancelled. The engine holds one session: only the newest pass may touch it.
        liveGeneration += 1
        let generation = liveGeneration
        defer {
            if liveGeneration == generation { cancelStreams() }
        }

        // At least 80 ms per push; when recognition falls behind, a push simply takes
        // everything that has piled up since the last one.
        let minimumChunk = Int(ASREngine.sampleRate * 0.08)
        var cursor = 0
        var checks = LanguageDetector.liveChecks[...]
        var checkedCount = 0
        while !Task.isCancelled, liveGeneration == generation {
            let chunk = recorder.samples(from: cursor)
            guard chunk.count >= minimumChunk else {
                // Sleeping suspends the actor, which also lets a waiting call in.
                try? await Task.sleep(for: .milliseconds(30))
                continue
            }
            cursor += chunk.count
            do {
                let update = try active.feed(chunk)
                if update.changed { onUpdate(update.text, update.language) }

                // Another language than the one being recognized: start over in it, from the
                // beginning of the recording. Looked at every quarter second at most.
                if let automatic, let check = checks.first,
                   cursor - checkedCount >= Int(ASREngine.sampleRate / 4),
                   cursor >= Int(check.seconds * ASREngine.sampleRate) {
                    checkedCount = cursor
                    let speech = LanguageDetector.speechOnly(recorder.samples(from: 0))
                    let needed = Int(check.seconds * ASREngine.sampleRate)
                    if speech.count >= needed {
                        checks = checks.dropFirst()
                        if let guess = detector?.detect(speech.prefix(needed)), guess.probability >= check.minimum {
                            lastLanguage = guess.language
                            if guess.language != language {
                                language = guess.language
                                cancelStreams()
                                active = engine(for: guess.language, automatic)
                                try active.startStream(languages: automatic.codes(for: guess.language), beam: 1)
                                cursor = 0
                                checkedCount = 0
                            }
                        }
                    }
                }
            } catch ASRError.noActiveStream {
                // Another call replaced the session while this one slept.
                return
            } catch {
                Log.asr.error("live push failed: \(error.localizedDescription, privacy: .public)")
                return
            }
            await Task.yield()
        }
    }

    /// The final pass: full context over the whole recording.
    func transcribe(_ samples: [Float], plan: RecognitionPlan, beam: Int) throws -> ASRTranscript {
        // A live session still open on these models would only waste memory now.
        liveGeneration += 1
        cancelStreams()
        var chosen = engine
        var languages = plan.languages
        if let automatic = plan.automatic, let detector, companion.isLoaded {
            let started = Date()
            let speech = LanguageDetector.speechOnly(samples)
            var guess = LanguageGuess(language: startLanguage(automatic), probability: 1)
            if speech.count >= Int(LanguageDetector.minimumSpeech * ASREngine.sampleRate),
               let heard = detector.detectFinal(speech.prefix(Int(LanguageDetector.window * ASREngine.sampleRate))) {
                guess = heard
                if heard.probability >= LanguageDetector.finalMinimum { lastLanguage = heard.language }
            }
            chosen = engine(for: guess.language, automatic)
            languages = automatic.finalCodes(for: guess)
            Log.asr.info("language: \(guess.language, privacy: .public) \(Int(guess.probability * 100), privacy: .public)% in \(Int(Date().timeIntervalSince(started) * 1000), privacy: .public) ms")
        }
        var transcript = try chosen.transcribe(samples, languages: languages, beam: beam)
        if let automatic = plan.automatic, automatic.mixed, companion.isLoaded,
           chosen === engine(for: "uz", automatic) {
            transcript = try MixedSpeech.complete(
                transcript, samples: samples, with: engine(for: "en", automatic), beam: beam)
        }
        Log.asr.info("final pass: \(String(format: "%.2f", transcript.audioDuration), privacy: .public) s of audio in \(Int(transcript.processingTime * 1000), privacy: .public) ms, \(transcript.words.count, privacy: .public) words")
        return transcript
    }
}
