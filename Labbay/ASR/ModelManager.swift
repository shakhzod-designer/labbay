// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import CryptoKit
import Foundation
import Observation
import UniformTypeIdentifiers

enum ModelError: Error, LocalizedError, Equatable {
    case serverStatus(Int)
    case checksumMismatch(String)
    case fileMissing(String)
    case notAModelFile(String)

    var errorDescription: String? {
        switch self {
        case .serverStatus(let code):
            String(localized: "Server xato qaytardi (\(code))")
        case .checksumMismatch(let name):
            String(localized: "Yuklangan fayl buzilgan: \(name). Qayta urinib köring.")
        case .fileMissing(let path):
            String(localized: "Model fayli topilmadi: \(path)")
        case .notAModelFile(let name):
            String(localized: "Bu tinyasr modeli emas: \(name)")
        }
    }
}

/// Finds, downloads and loads the recognizer model.
///
/// Models are not in the repository or the app bundle. They live, unpacked, in
/// `~/Library/Application Support/Labbay/models/`, or wherever the user points to.
@MainActor
@Observable
final class ModelManager {
    enum Status: Equatable {
        /// The selected model is not on disk yet.
        case missing
        /// Download progress, 0...1.
        case downloading(Double)
        case unpacking
        case loading
        case ready
        case failed(String)
    }

    private(set) var status: Status = .loading
    /// The same for what automatic language detection needs; nil when it is off, or the
    /// selected model is not one it works with. Until it is ready, dictation goes on in the
    /// selected model alone.
    private(set) var automaticStatus: Status?
    /// What the loaded model reports about itself.
    private(set) var info: ASRModelInfo?

    @ObservationIgnored let service: TranscriptionService
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private var workTask: Task<Void, Never>?
    @ObservationIgnored private var companionTask: Task<Void, Never>?
    /// Counts load requests, so a slow load that was overtaken does not report over a newer one.
    @ObservationIgnored private var loadGeneration = 0

    init(settings: AppSettings, service: TranscriptionService) {
        self.settings = settings
        self.service = service
    }

    var isReady: Bool { status == .ready }

    var isBusy: Bool {
        switch status {
        case .downloading, .unpacking, .loading: true
        case .missing, .ready, .failed: false
        }
    }

    // MARK: Locations

    static var modelsDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Labbay/models", isDirectory: true)
    }

    private static func ensureModelsDirectory() throws -> URL {
        let directory = modelsDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static var vadURL: URL { modelsDirectory.appendingPathComponent(ModelCatalog.vadFileName) }

    static var detectorURL: URL { modelsDirectory.appendingPathComponent(ModelCatalog.detectorFileName) }

    static func fileURL(for model: ModelDescriptor) -> URL {
        modelsDirectory.appendingPathComponent(model.fileName)
    }

    var selectedDescriptor: ModelDescriptor? { ModelCatalog.model(id: settings.selectedModelID) }

    var usesCustomModel: Bool { settings.selectedModelID == AppSettings.customModelID }

    /// The `.tzf` file of the selected model, whether or not it exists.
    var selectedModelURL: URL? {
        if usesCustomModel {
            return settings.customModelPath.map { URL(fileURLWithPath: $0) }
        }
        return selectedDescriptor.map(Self.fileURL(for:))
    }

    var selectedModelName: String {
        if usesCustomModel {
            return selectedModelURL?.lastPathComponent ?? String(localized: "Mahalliy fayl")
        }
        return selectedDescriptor.map { ModelCatalog.displayName(for: $0) } ?? settings.selectedModelID
    }

    func isDownloaded(_ model: ModelDescriptor) -> Bool {
        FileManager.default.fileExists(atPath: Self.fileURL(for: model).path)
    }

    // MARK: Languages

    /// The languages to offer for the selected model.
    var availableLanguages: [String] {
        guard let reported = info?.languages else {
            return selectedDescriptor?.languages ?? []
        }
        guard let descriptor = selectedDescriptor else { return reported }
        let offered = descriptor.languages.filter { code in
            reported.contains { $0.caseInsensitiveCompare(code) == .orderedSame }
        }
        return offered.isEmpty ? reported : offered
    }

    /// The languages recognition runs in: the user's choice, or the model's default.
    /// Never empty for a loaded model, because "all languages" multiplies the cost.
    var activeLanguages: [String] {
        let available = availableLanguages
        let chosen = (settings.languagesByModel[settings.selectedModelID] ?? []).filter(available.contains)
        if !chosen.isEmpty { return chosen }
        return available.first.map { [$0] } ?? []
    }

    func setLanguage(_ code: String, enabled: Bool) {
        var chosen = activeLanguages
        if enabled {
            if !chosen.contains(code) { chosen.append(code) }
        } else {
            chosen.removeAll { $0 == code }
            if chosen.isEmpty { return } // keep at least one
        }
        // Store in the model's order, so the first one is where recognition starts.
        settings.languagesByModel[settings.selectedModelID] = availableLanguages.filter(chosen.contains)
    }

    // MARK: Automatic language

    /// The model that is needed next to the selected one; nil if they do not make a pair.
    var companionDescriptor: ModelDescriptor? {
        RecognitionPlan.companion(of: settings.selectedModelID).flatMap(ModelCatalog.model(id:))
    }

    var plan: RecognitionPlan {
        var plan = RecognitionPlan(languages: activeLanguages)
        guard automaticStatus == .ready, let uzbek = ModelCatalog.model(id: "uz") else { return plan }
        let chosen = (settings.languagesByModel[uzbek.id] ?? []).filter(uzbek.languages.contains)
        var codes = chosen.isEmpty ? [uzbek.defaultLanguage] : chosen
        // This way of writing keeps far more of the foreign words than plain Latin does.
        if settings.mixedSpeech, codes == ["uz-Latn"] { codes = ["uz-Latin-Russian"] }
        plan.automatic = .init(
            uzbekIsSelected: settings.selectedModelID == uzbek.id,
            uzbekLanguages: codes,
            mixed: settings.mixedSpeech
        )
        return plan
    }

    func setAutomaticLanguage(_ enabled: Bool) {
        settings.automaticLanguage = enabled
        if isReady { loadCompanion() }
    }

    /// Loads, and downloads first if it must, what automatic detection needs. Call when the
    /// selected model is loaded.
    func loadCompanion() {
        companionTask?.cancel()
        guard settings.automaticLanguage, let model = companionDescriptor else {
            automaticStatus = nil
            companionTask = Task { await service.unloadCompanion() }
            return
        }
        automaticStatus = .loading
        companionTask = Task {
            do {
                let files = FileManager.default
                _ = try Self.ensureModelsDirectory()
                let needed: [(URL, String, URL)] = [
                    (ModelCatalog.detectorDownloadURL, ModelCatalog.detectorSHA256, Self.detectorURL),
                    (model.downloadURL, model.sha256, Self.fileURL(for: model)),
                ]
                for (remote, sha256, local) in needed where !files.fileExists(atPath: local.path) {
                    automaticStatus = .downloading(0)
                    try await ModelDownloader.fetch(remote, sha256: sha256, to: local) { fraction in
                        Task { @MainActor in
                            if case .downloading = self.automaticStatus { self.automaticStatus = .downloading(fraction) }
                        }
                    } unpacking: {}
                }
                try Task.checkCancellation()
                automaticStatus = .loading
                try await service.loadCompanion(
                    modelURL: Self.fileURL(for: model), vadURL: Self.vadURL, detectorURL: Self.detectorURL)
                try Task.checkCancellation()
                automaticStatus = .ready
            } catch {
                // Cancelled: a newer request has taken over and reports for itself.
                guard !Task.isCancelled else { return }
                automaticStatus = .failed(error.localizedDescription)
                Log.asr.error("automatic language unavailable: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: Loading

    /// Loads the selected model if it is on disk. Call at launch and after a selection change.
    func loadSelectedModel() {
        workTask?.cancel()
        workTask = Task { await performLoad() }
    }

    private func performLoad() async {
        loadGeneration += 1
        let generation = loadGeneration
        // The pair changes with the selected model: until it is loaded again, no detection.
        companionTask?.cancel()
        automaticStatus = nil
        guard let modelURL = selectedModelURL,
              FileManager.default.fileExists(atPath: modelURL.path),
              FileManager.default.fileExists(atPath: Self.vadURL.path) else {
            info = nil
            status = .missing
            await service.unload()
            return
        }
        status = .loading
        do {
            let loaded = try await service.load(modelURL: modelURL, vadURL: Self.vadURL)
            guard generation == loadGeneration else { return }
            info = loaded
            status = .ready
            loadCompanion()
        } catch {
            guard generation == loadGeneration else { return }
            info = nil
            status = .failed(error.localizedDescription)
            Log.asr.error("model load failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Selects a catalog model. Loads it if it is already downloaded; otherwise the status
    /// becomes `.missing` and the UI offers the download.
    func select(_ model: ModelDescriptor) {
        settings.selectedModelID = model.id
        loadSelectedModel()
    }

    // MARK: Download

    /// Downloads (if needed), verifies, unpacks and loads a catalog model.
    func download(_ model: ModelDescriptor) {
        workTask?.cancel()
        settings.selectedModelID = model.id
        status = .downloading(0)
        workTask = Task {
            do {
                let directory = try Self.ensureModelsDirectory()
                let needsVAD = !FileManager.default.fileExists(atPath: Self.vadURL.path)
                let total = Double(model.downloadSize + (needsVAD ? ModelCatalog.vadDownloadSize : 0))
                let vadShare = needsVAD ? Double(ModelCatalog.vadDownloadSize) / total : 0

                if needsVAD {
                    try await ModelDownloader.fetch(
                        ModelCatalog.vadDownloadURL, sha256: ModelCatalog.vadSHA256, to: Self.vadURL
                    ) { fraction in
                        Task { @MainActor in self.reportDownload(fraction * vadShare) }
                    } unpacking: {}
                }
                try await ModelDownloader.fetch(
                    model.downloadURL, sha256: model.sha256,
                    to: directory.appendingPathComponent(model.fileName)
                ) { fraction in
                    Task { @MainActor in self.reportDownload(vadShare + fraction * (1 - vadShare)) }
                } unpacking: {
                    Task { @MainActor in self.reportUnpacking() }
                }
                try Task.checkCancellation()
                await performLoad()
            } catch is CancellationError {
                await performLoad()
            } catch let error as URLError where error.code == .cancelled {
                await performLoad()
            } catch {
                status = .failed(error.localizedDescription)
                Log.asr.error("model download failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func cancelDownload() {
        workTask?.cancel()
    }

    private func reportDownload(_ fraction: Double) {
        // Late progress callbacks must not move the status back from a later stage.
        guard case .downloading = status else { return }
        status = .downloading(min(1, max(0, fraction)))
    }

    private func reportUnpacking() {
        guard case .downloading = status else { return }
        status = .unpacking
    }

    // MARK: Local file

    /// Lets the user pick a `.tzf` (or `.tzf.gz`) file from disk.
    func chooseLocalFile() {
        let panel = NSOpenPanel()
        panel.title = String(localized: "Model faylini tanlang")
        panel.message = String(localized: "tinyasr modeli: .tzf yoki .tzf.gz fayl")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        var types: [UTType] = [.gzip]
        if let tzf = UTType(filenameExtension: "tzf") { types.append(tzf) }
        panel.allowedContentTypes = types
        panel.allowsOtherFileTypes = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        useLocalFile(url)
    }

    /// Uses a model file from disk. A plain `.tzf` is used where it is; a gzip is unpacked
    /// into the models folder first. The VAD comes from next to the file when it is there,
    /// otherwise from the catalog.
    func useLocalFile(_ url: URL) {
        workTask?.cancel()
        status = .loading
        workTask = Task {
            do {
                let directory = try Self.ensureModelsDirectory()
                let folder = url.deletingLastPathComponent()

                if !FileManager.default.fileExists(atPath: Self.vadURL.path) {
                    let plain = folder.appendingPathComponent(ModelCatalog.vadFileName)
                    let packed = folder.appendingPathComponent("\(ModelCatalog.vadFileName).gz")
                    if FileManager.default.fileExists(atPath: plain.path) {
                        try FileManager.default.copyItem(at: plain, to: Self.vadURL)
                    } else if FileManager.default.fileExists(atPath: packed.path) {
                        try await ModelDownloader.unpack(packed, to: Self.vadURL)
                    } else {
                        status = .downloading(0)
                        try await ModelDownloader.fetch(
                            ModelCatalog.vadDownloadURL, sha256: ModelCatalog.vadSHA256, to: Self.vadURL
                        ) { fraction in
                            Task { @MainActor in self.reportDownload(fraction) }
                        } unpacking: {}
                    }
                }

                var modelURL = url
                if Gzip.isGzipped(fileAt: url) {
                    status = .unpacking
                    let name = url.deletingPathExtension().lastPathComponent
                    modelURL = directory.appendingPathComponent(name.hasSuffix(".tzf") ? name : "\(name).tzf")
                    try await ModelDownloader.unpack(url, to: modelURL)
                }
                try Task.checkCancellation()
                settings.customModelPath = modelURL.path
                settings.selectedModelID = AppSettings.customModelID
                await performLoad()
            } catch is CancellationError {
                await performLoad()
            } catch {
                status = .failed(error.localizedDescription)
            }
        }
    }

    func revealInFinder() {
        if let url = selectedModelURL, FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } else if let directory = try? Self.ensureModelsDirectory() {
            NSWorkspace.shared.open(directory)
        }
    }
}

/// Network and file work of a model download. Nothing here touches the main actor.
enum ModelDownloader {
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = 60
        return URLSession(configuration: configuration)
    }()

    /// Downloads `remote`, checks its SHA-256, and unpacks it to `destination`.
    static func fetch(
        _ remote: URL,
        sha256: String?,
        to destination: URL,
        progress: @escaping @Sendable (Double) -> Void,
        unpacking: @escaping @Sendable () -> Void
    ) async throws {
        let observer = DownloadProgressObserver(onProgress: progress)
        let (temporary, response) = try await session.download(from: remote, delegate: observer)
        defer { try? FileManager.default.removeItem(at: temporary) }

        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ModelError.serverStatus(http.statusCode)
        }
        if let sha256 {
            let actual = try sha256Hex(of: temporary)
            guard actual == sha256 else { throw ModelError.checksumMismatch(remote.lastPathComponent) }
        }
        try Task.checkCancellation()
        unpacking()
        try await unpack(temporary, to: destination)
    }

    /// Inflates a gzip file to `destination` (or copies it there if it is not gzip).
    static func unpack(_ source: URL, to destination: URL) async throws {
        if Gzip.isGzipped(fileAt: source) {
            try Gzip.decompress(fileAt: source, to: destination)
        } else {
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: source, to: destination)
        }
    }

    static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Reports a download task's progress by observing its `Progress`.
private final class DownloadProgressObserver: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let onProgress: @Sendable (Double) -> Void
    private let lock = NSLock()
    private var observation: NSKeyValueObservation?

    init(onProgress: @escaping @Sendable (Double) -> Void) {
        self.onProgress = onProgress
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        let observation = task.progress.observe(\.fractionCompleted, options: [.new]) { [onProgress] progress, _ in
            onProgress(progress.fractionCompleted)
        }
        lock.lock()
        self.observation = observation
        lock.unlock()
    }
}
