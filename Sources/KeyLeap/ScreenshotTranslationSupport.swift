import AppKit
import Foundation
import ImageIO
import KeyLeapCore
import SwiftUI
import UniformTypeIdentifiers

#if canImport(Translation)
@preconcurrency import Translation
#endif

struct ScreenshotTranslationLanguage: Hashable, Sendable {
    let identifier: String

    static let english = ScreenshotTranslationLanguage(identifier: "en")
    static let simplifiedChinese = ScreenshotTranslationLanguage(identifier: "zh-Hans")
    static let traditionalChinese = ScreenshotTranslationLanguage(identifier: "zh-Hant")

    var displayLabel: String {
        switch identifier {
        case "zh-Hans": return "简体中文"
        case "zh-Hant": return "繁體中文"
        case "en": return "English"
        case "ja": return "日本語"
        case "ko": return "한국어"
        default: return identifier
        }
    }
}

struct ScreenshotTranslationPair: Equatable, Sendable {
    let source: ScreenshotTranslationLanguage?
    let target: ScreenshotTranslationLanguage

    static let englishToSimplifiedChinese = ScreenshotTranslationPair(
        source: .english,
        target: .simplifiedChinese
    )

    static let simplifiedChineseToEnglish = ScreenshotTranslationPair(
        source: .simplifiedChinese,
        target: .english
    )

    static let englishToTraditionalChinese = ScreenshotTranslationPair(
        source: .english,
        target: .traditionalChinese
    )

    static let traditionalChineseToEnglish = ScreenshotTranslationPair(
        source: .traditionalChinese,
        target: .english
    )

    static var defaultForCurrentLanguage: ScreenshotTranslationPair {
        switch AppLocalization.current {
        case .zhHans:
            return .englishToSimplifiedChinese
        case .zhHant:
            return .englishToTraditionalChinese
        case .en:
            return .simplifiedChineseToEnglish
        }
    }
}

enum ScreenshotTranslationScope: Equatable, Sendable {
    case selection
    case fullTranscript

    var displayName: String {
        switch self {
        case .selection:
            return L("所选文字", "Selection")
        case .fullTranscript:
            return L("全文", "Full Text")
        }
    }
}

struct ScreenshotTranslationSegment: Identifiable, Equatable, Sendable {
    let id: UUID
    let sourceText: String
}

struct ScreenshotTranslatedSegment: Identifiable, Equatable, Sendable {
    let id: UUID
    let sourceText: String
    let translatedText: String
}

struct ScreenshotTranslationRequest: Identifiable, Equatable, Sendable {
    let id: UUID
    let text: String
    let scope: ScreenshotTranslationScope
    let pair: ScreenshotTranslationPair
    let segments: [ScreenshotTranslationSegment]

    init(
        id: UUID = UUID(),
        text: String,
        scope: ScreenshotTranslationScope,
        pair: ScreenshotTranslationPair = .defaultForCurrentLanguage,
        segments: [ScreenshotTranslationSegment] = []
    ) {
        self.id = id
        self.text = text
        self.scope = scope
        self.pair = pair
        self.segments = segments
    }
}

struct ScreenshotTranslationResult: Equatable, Sendable {
    let requestID: UUID
    let sourceText: String
    let translatedText: String
    let scope: ScreenshotTranslationScope
    let pair: ScreenshotTranslationPair
    let segments: [ScreenshotTranslatedSegment]
}

enum ScreenshotTranslationState: Equatable {
    case idle
    case translating(ScreenshotTranslationScope)
    case ready(ScreenshotTranslationScope)
    case failed(String)
}

@MainActor
protocol ScreenshotTranslationProviding {
    func translate(_ request: ScreenshotTranslationRequest) async throws -> ScreenshotTranslationResult
}

enum ScreenshotTranslationProviderKind: Equatable, Sendable {
    case bilibiliIndexTranslate
    case customOpenAI
    case appleSystem
}

enum ScreenshotTranslationProviderResolver {
    static func preferredProvider(for settings: TranslationSettings) -> ScreenshotTranslationProviderKind? {
        switch settings.engine {
        case .bilibiliIndexTranslate:
            return .bilibiliIndexTranslate
        case .customOpenAI:
            guard TranslationSettings.resolvedChatCompletionsURL(from: settings.customEndpointURL) != nil,
                  !settings.customModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return .customOpenAI
        case .appleSystem:
            #if canImport(Translation)
            if #available(macOS 15.0, *) {
                return .appleSystem
            }
            #endif
            return nil
        }
    }

    static var isAppleSystemAvailable: Bool {
        #if canImport(Translation)
        if #available(macOS 15.0, *) { return true }
        #endif
        return false
    }

    static func resolvedPair(
        for text: String,
        target: TranslationTargetLanguage
    ) -> ScreenshotTranslationPair {
        switch target {
        case .auto:
            let cjkCount = text.unicodeScalars.filter {
                (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value)
            }.count
            let totalLetters = max(1, text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count)
            let isMostlyChinese = Double(cjkCount) / Double(totalLetters) >= 0.22
            if isMostlyChinese {
                return ScreenshotTranslationPair(source: nil, target: .english)
            }
            let targetChinese: ScreenshotTranslationLanguage = AppLocalization.current == .zhHant
                ? .traditionalChinese
                : .simplifiedChinese
            return ScreenshotTranslationPair(source: nil, target: targetChinese)
        case .zhHans:
            return ScreenshotTranslationPair(source: nil, target: .simplifiedChinese)
        case .zhHant:
            return ScreenshotTranslationPair(source: nil, target: .traditionalChinese)
        case .en:
            return ScreenshotTranslationPair(source: nil, target: .english)
        case .ja:
            return ScreenshotTranslationPair(source: nil, target: ScreenshotTranslationLanguage(identifier: "ja"))
        case .ko:
            return ScreenshotTranslationPair(source: nil, target: ScreenshotTranslationLanguage(identifier: "ko"))
        }
    }

    static func inferredTargetLanguage(fromOutput output: String) -> ScreenshotTranslationLanguage {
        let cjkCount = output.unicodeScalars.filter {
            (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value)
        }.count
        let totalLetters = max(1, output.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count)
        if Double(cjkCount) / Double(totalLetters) >= 0.22 {
            return AppLocalization.current == .zhHant ? .traditionalChinese : .simplifiedChinese
        }
        return .english
    }
}

enum AITranslationServiceError: LocalizedError {
    case invalidConfiguration
    case rateLimited
    case serverError(Int, String)
    case emptyResponse
    case imageEncodingFailed

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration:
            return L("AI 翻译接口或模型未配置完整，请检查「设置 › 识别与翻译」。", "AI translation endpoint or model is incomplete. Check Settings › AI & Translation.")
        case .rateLimited:
            return L("AI 翻译接口当前请求过于频繁，请稍后重试，或切换为 Apple 系统离线翻译。", "AI translation service is rate-limited. Try again shortly or switch to Apple On-Device Translation.")
        case let .serverError(status, detail):
            return L("AI 翻译服务返回错误（\(status)）：\(detail)", "AI translation service error (\(status)): \(detail)")
        case .emptyResponse:
            return L("AI 翻译未返回有效译文。", "AI translation returned an empty response.")
        case .imageEncodingFailed:
            return L("截图图像编码失败，已改用文字翻译或请重试。", "Failed to encode selection image for AI translation.")
        }
    }
}

/// OpenAI Chat Completions 兼容客户端：默认接入哔哩哔哩官方 `Index-Translate`（支持纯文本与多模态截图直译），并兼容自定义模型接口。
enum AITranslationService {
    private static let requestTimeout: TimeInterval = 30

    static func translate(
        request: ScreenshotTranslationRequest,
        image: CGImage?,
        settings: TranslationSettings
    ) async throws -> ScreenshotTranslationResult {
        let (endpoint, apiKey, model): (URL, String?, String) = switch settings.engine {
        case .bilibiliIndexTranslate:
            (
                URL(string: TranslationSettings.defaultBilibiliEndpoint)!,
                nil,
                settings.bilibiliModel
            )
        case .customOpenAI:
            (
                try {
                    guard let url = TranslationSettings.resolvedChatCompletionsURL(from: settings.customEndpointURL) else {
                        throw AITranslationServiceError.invalidConfiguration
                    }
                    return url
                }(),
                settings.customAPIKey.isEmpty ? nil : settings.customAPIKey,
                settings.customModel
            )
        case .appleSystem:
            throw AITranslationServiceError.invalidConfiguration
        }

        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else {
            throw AITranslationServiceError.invalidConfiguration
        }

        let target = settings.targetLanguage
        let trimmedText = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let useImage = image != nil
            && settings.preferMultimodalImageTranslation
            && request.scope == .fullTranscript

        let translated: String
        if useImage, let image {
            guard let dataURI = encodedDataURI(from: image) else {
                throw AITranslationServiceError.imageEncodingFailed
            }
            let body = buildRequestBody(
                model: trimmedModel,
                messages: [[
                    "role": "user",
                    "content": [
                        ["type": "text", "text": imagePrompt(for: target)],
                        ["type": "image_url", "image_url": ["url": dataURI]]
                    ]
                ]],
                engine: settings.engine
            )
            do {
                translated = try await performChatCompletion(endpoint: endpoint, apiKey: apiKey, body: body)
            } catch let AITranslationServiceError.serverError(status, _)
                where settings.engine == .customOpenAI && (status == 400 || status == 415 || status == 422) && !trimmedText.isEmpty {
                // Pure-text custom OpenAI models reject `image_url`; fall back seamlessly to OCR text translation.
                let fallbackBody = buildRequestBody(
                    model: trimmedModel,
                    messages: [[
                        "role": "user",
                        "content": textPrompt(for: trimmedText, target: target)
                    ]],
                    engine: settings.engine
                )
                translated = try await performChatCompletion(endpoint: endpoint, apiKey: apiKey, body: fallbackBody)
            }
        } else {
            let body = buildRequestBody(
                model: trimmedModel,
                messages: [[
                    "role": "user",
                    "content": textPrompt(for: request.text, target: target)
                ]],
                engine: settings.engine
            )
            translated = try await performChatCompletion(endpoint: endpoint, apiKey: apiKey, body: body)
        }

        let resolvedPair: ScreenshotTranslationPair
        if target == .auto && trimmedText.isEmpty {
            resolvedPair = ScreenshotTranslationPair(
                source: request.pair.source,
                target: ScreenshotTranslationProviderResolver.inferredTargetLanguage(fromOutput: translated)
            )
        } else {
            resolvedPair = request.pair
        }

        return ScreenshotTranslationResult(
            requestID: request.id,
            sourceText: request.text,
            translatedText: translated,
            scope: request.scope,
            pair: resolvedPair,
            segments: []
        )
    }

    private static func buildRequestBody(
        model: String,
        messages: [[String: Any]],
        engine: TranslationEngine
    ) -> [String: Any] {
        var body: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": 0.1
        ]
        if engine == .bilibiliIndexTranslate {
            body["chat_template_kwargs"] = ["enable_thinking": false]
        }
        return body
    }

    static func testConnection(settings: TranslationSettings) async throws -> String {
        let sample = ScreenshotTranslationRequest(
            text: "Technology connects the world.",
            scope: .selection,
            pair: .englishToSimplifiedChinese
        )
        var testSettings = settings
        testSettings.preferMultimodalImageTranslation = false
        testSettings.targetLanguage = .zhHans
        let result = try await translate(request: sample, image: nil, settings: testSettings)
        return result.translatedText
    }

    private static func textPrompt(for text: String, target: TranslationTargetLanguage) -> String {
        switch target {
        case .auto:
            return """
            Translate the following text naturally. If it is primarily Chinese, translate into English; otherwise translate into Simplified Chinese. Output ONLY the translation without explanations or quotes.

            \(text)
            """
        case .zhHans:
            return "Translate the following text into natural Simplified Chinese. Output ONLY the translation without explanations:\n\n\(text)"
        case .zhHant:
            return "Translate the following text into natural Traditional Chinese. Output ONLY the translation without explanations:\n\n\(text)"
        case .en:
            return "Translate the following text into natural English. Output ONLY the translation without explanations:\n\n\(text)"
        case .ja:
            return "Translate the following text into natural Japanese. Output ONLY the translation without explanations:\n\n\(text)"
        case .ko:
            return "Translate the following text into natural Korean. Output ONLY the translation without explanations:\n\n\(text)"
        }
    }

    private static func imagePrompt(for target: TranslationTargetLanguage) -> String {
        switch target {
        case .auto:
            return "Read all visible text in this screenshot accurately and translate it naturally. If the text is primarily Chinese, translate into English; otherwise translate into Simplified Chinese. Preserve line structure and output ONLY the translation without explanations."
        case .zhHans:
            return "Read all visible text in this screenshot accurately and translate it into natural Simplified Chinese. Preserve line structure and output ONLY the translation without explanations."
        case .zhHant:
            return "Read all visible text in this screenshot accurately and translate it into natural Traditional Chinese. Preserve line structure and output ONLY the translation without explanations."
        case .en:
            return "Read all visible text in this screenshot accurately and translate it into natural English. Preserve line structure and output ONLY the translation without explanations."
        case .ja:
            return "Read all visible text in this screenshot accurately and translate it into natural Japanese. Preserve line structure and output ONLY the translation without explanations."
        case .ko:
            return "Read all visible text in this screenshot accurately and translate it into natural Korean. Preserve line structure and output ONLY the translation without explanations."
        }
    }

    private static func performChatCompletion(
        endpoint: URL,
        apiKey: String?,
        body: [String: Any]
    ) async throws -> String {
        var req = URLRequest(url: endpoint, timeoutInterval: requestTimeout)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 } ?? "1.0.0"
        req.setValue("\(AppIdentity.displayName)/\(appVersion)", forHTTPHeaderField: "User-Agent")
        if let apiKey, !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            if http.statusCode == 429 {
                throw AITranslationServiceError.rateLimited
            }
            let message = extractErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw AITranslationServiceError.serverError(http.statusCode, message)
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let firstChoice = choices.first,
              let message = firstChoice["message"] as? [String: Any],
              let rawContent = message["content"] as? String else {
            throw AITranslationServiceError.emptyResponse
        }

        let cleaned = stripThinkingTags(rawContent).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else {
            throw AITranslationServiceError.emptyResponse
        }
        return cleaned
    }

    private static func stripThinkingTags(_ raw: String) -> String {
        guard let start = raw.range(of: "<think>"),
              let end = raw.range(of: "</think>", range: start.upperBound..<raw.endIndex) else {
            return raw
        }
        var stripped = raw
        stripped.removeSubrange(start.lowerBound..<end.upperBound)
        return stripped
    }

    private static func extractErrorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? [String: Any],
              let msg = error["message"] as? String,
              !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return msg
    }

    private static func encodedDataURI(from source: CGImage) -> String? {
        let resized = downscaledForAPI(source, maxDimension: 1440)
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.85
        ]
        CGImageDestinationAddImage(dest, resized, options as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return "data:image/jpeg;base64,\((data as Data).base64EncodedString())"
    }

    private static func downscaledForAPI(_ image: CGImage, maxDimension: Int) -> CGImage {
        let w = image.width
        let h = image.height
        let longest = max(w, h)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = Double(maxDimension) / Double(longest)
        let targetW = max(1, Int((Double(w) * scale).rounded()))
        let targetH = max(1, Int((Double(h) * scale).rounded()))
        let colorSpace = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return image
        }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: targetW, height: targetH))
        return ctx.makeImage() ?? image
    }
}

#if canImport(Translation)
@available(macOS 15.0, *)
@MainActor
private final class AppleScreenshotTranslationProvider: ScreenshotTranslationProviding {
    private let session: TranslationSession
    private let setPreparingLanguages: @MainActor (Bool) -> Void

    init(
        session: TranslationSession,
        setPreparingLanguages: @escaping @MainActor (Bool) -> Void
    ) {
        self.session = session
        self.setPreparingLanguages = setPreparingLanguages
    }

    func translate(_ request: ScreenshotTranslationRequest) async throws -> ScreenshotTranslationResult {
        setPreparingLanguages(true)
        defer { setPreparingLanguages(false) }
        try await session.prepareTranslation()
        setPreparingLanguages(false)

        if !request.segments.isEmpty {
            let batch = request.segments.map {
                TranslationSession.Request(
                    sourceText: $0.sourceText,
                    clientIdentifier: $0.id.uuidString
                )
            }
            var responses: [TranslationSession.Response] = []
            for try await response in session.translate(batch: batch) {
                responses.append(response)
            }
            let responsesByID = Dictionary(
                uniqueKeysWithValues: responses.compactMap { response in
                    response.clientIdentifier.map { ($0, response) }
                }
            )
            let translatedSegments = request.segments.map { segment in
                ScreenshotTranslatedSegment(
                    id: segment.id,
                    sourceText: segment.sourceText,
                    translatedText: responsesByID[segment.id.uuidString]?.targetText ?? segment.sourceText
                )
            }
            return ScreenshotTranslationResult(
                requestID: request.id,
                sourceText: request.text,
                translatedText: translatedSegments.map(\.translatedText).joined(separator: "\n"),
                scope: request.scope,
                pair: request.pair,
                segments: translatedSegments
            )
        }

        let response = try await session.translate(request.text)
        return ScreenshotTranslationResult(
            requestID: request.id,
            sourceText: request.text,
            translatedText: response.targetText,
            scope: request.scope,
            pair: request.pair,
            segments: []
        )
    }
}

@available(macOS 15.0, *)
private actor TranslationCompletionGuard {
    private var completed = false

    func claim() -> Bool {
        guard !completed else { return false }
        completed = true
        return true
    }
}

private struct ScreenshotTranslationTimeoutError: LocalizedError {
    var errorDescription: String? {
        L("系统翻译超时，请检查语言包或稍后重试。", "System translation timed out. Check language packs or try again.")
    }
}

@available(macOS 15.0, *)
struct ScreenshotAppleTranslationTaskHost: View {
    let request: ScreenshotTranslationRequest
    let setPreparingLanguages: @MainActor (Bool) -> Void
    let onCompletion: @MainActor (Result<ScreenshotTranslationResult, Error>) -> Void

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .translationTask(
                source: request.pair.source.map { Locale.Language(identifier: $0.identifier) },
                target: Locale.Language(identifier: request.pair.target.identifier)
            ) { session in
                let completionGuard = TranslationCompletionGuard()
                let timeoutTask = Task { @MainActor in
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled, await completionGuard.claim() else { return }
                    setPreparingLanguages(false)
                    onCompletion(.failure(ScreenshotTranslationTimeoutError()))
                }
                defer { timeoutTask.cancel() }
                let provider = AppleScreenshotTranslationProvider(
                    session: session,
                    setPreparingLanguages: setPreparingLanguages
                )
                do {
                    let result = try await provider.translate(request)
                    guard !Task.isCancelled, await completionGuard.claim() else { return }
                    onCompletion(.success(result))
                } catch is CancellationError {
                    setPreparingLanguages(false)
                    return
                } catch {
                    guard !Task.isCancelled, await completionGuard.claim() else { return }
                    setPreparingLanguages(false)
                    onCompletion(.failure(error))
                }
            }
    }
}
#endif
