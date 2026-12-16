import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    var aiRecognitionSettings: some View {
        let translation = appState.settings.translationSettings
        let isAIEngine = translation.engine == .bilibiliIndexTranslate || translation.engine == .customOpenAI

        return VStack(alignment: .leading, spacing: 20) {
            SettingsGroup(
                title: L("AI 翻译", "AI Translation"),
                footer: translationFooter(for: translation.engine)
            ) {
                SettingsRow(
                    title: L("翻译引擎", "Translation Engine"),
                    isHighlighted: highlightedTargetID == "ai_translation_engine"
                ) {
                    Picker(L("翻译引擎", "Translation Engine"), selection: translationEngineBinding) {
                        ForEach(TranslationEngine.allCases) { engine in
                            Text(engine.title).tag(engine)
                        }
                    }
                    .settingsMenuPicker(width: 150)
                }
                .id("ai_translation_engine")

                SettingsDivider()

                SettingsRow(title: L("目标语言", "Target Language")) {
                    Picker(L("目标语言", "Target Language"), selection: translationTargetBinding) {
                        ForEach(TranslationTargetLanguage.allCases) { target in
                            Text(target.title).tag(target)
                        }
                    }
                    .settingsMenuPicker(width: 130)
                }

                if translation.engine == .bilibiliIndexTranslate {
                    SettingsDivider()

                    SettingsRow(title: L("AI 模型", "AI Model")) {
                        Picker(L("AI 模型", "AI Model"), selection: bilibiliModelBinding) {
                            ForEach(TranslationSettings.bilibiliModels, id: \.id) { model in
                                Text(L(model.zh, model.en)).tag(model.id)
                            }
                        }
                        .settingsMenuPicker(width: 150)
                    }

                    SettingsDivider()

                    SettingsRow(
                        title: L("AI 图文直译", "AI Image Direct Translate"),
                        detail: L(
                            "直接将截图送入多模态 AI 翻译，绕过传统 OCR 断行与错字",
                            "Sends cropped screenshots directly to multimodal AI for cleaner translation"
                        )
                    ) {
                        SettingsToggle(isOn: multimodalTranslationBinding)
                    }
                } else if translation.engine == .customOpenAI {
                    SettingsDivider()

                    SettingsRow(
                        title: L("接口地址", "Endpoint URL"),
                        detail: customEndpointValidationMessage(for: translation.customEndpointURL)
                    ) {
                        TextField("https://api.openai.com/v1", text: customEndpointBinding)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                            .frame(width: 240)
                    }

                    SettingsDivider()

                    SettingsRow(
                        title: "API Key",
                        detail: L("仅保存在系统钥匙串（Keychain），不写入本地数据库或备份", "Stored in macOS Keychain only; never written to SQLite or backups")
                    ) {
                        SecureField("sk-…", text: customAPIKeyBinding)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                            .frame(width: 240)
                    }

                    SettingsDivider()

                    SettingsRow(title: L("模型名称", "Model")) {
                        TextField("gpt-4o-mini", text: customModelBinding)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12))
                            .frame(width: 240)
                    }

                    SettingsDivider()

                    SettingsRow(
                        title: L("多模态图文直译", "Multimodal Image Input"),
                        detail: L(
                            "模型支持 image_url 视觉输入时直接读取截图翻译",
                            "Send screenshot image directly when the model supports vision input"
                        )
                    ) {
                        SettingsToggle(isOn: multimodalTranslationBinding)
                    }
                }

                if isAIEngine {
                    SettingsDivider()

                    SettingsRow(
                        title: L("连通性检查", "Connection Check"),
                        detail: aiTestStatusMessage
                    ) {
                        HStack(spacing: 8) {
                            if isTestingAIConnection {
                                ProgressView()
                                    .controlSize(.small)
                            }
                            Button(L("测试连接", "Test Connection")) {
                                runAITranslationConnectionTest()
                            }
                            .settingsActionButton()
                            .disabled(isTestingAIConnection || (
                                translation.engine == .customOpenAI && (
                                    TranslationSettings.resolvedChatCompletionsURL(from: translation.customEndpointURL) == nil
                                        || translation.customModel.isEmpty
                                )
                            ))
                        }
                    }
                }
            }

            SettingsGroup(
                title: L("AI 与文字识别（OCR）", "AI & Text Recognition (OCR)"),
                footer: L(
                    "简体与繁体中文环境下优先使用中文语言模型进行中英混排校正，并在截图较窄时自动 2× 高清放大以提升字形识别率。",
                    "Prioritizes Chinese-English mixed recognition models when Chinese UI is active, and 2× upscales compact selections for higher accuracy."
                )
            ) {
                SettingsRow(
                    title: L("剪贴板图片后台文字搜索", "Offline Clipboard Image Search"),
                    detail: appState.settings.indexClipboardImagesWithOCR
                        ? L("已开启 · 自动识别复制图片内的文字以便搜图", "Enabled · recognizes text inside copied images for search")
                        : L("未开启 · 可前往剪贴板设置开启", "Disabled · enable in Clipboard settings")
                ) {
                    Button(L("前往「剪贴板」设置 →", "Open Clipboard →")) {
                        navigateTo(section: .clipboard, highlightID: "clipboard_ocr_index")
                    }
                    .settingsActionButton()
                }
            }
        }
    }

    private func customEndpointValidationMessage(for rawEndpoint: String) -> String? {
        let trimmed = rawEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              TranslationSettings.resolvedChatCompletionsURL(from: trimmed) == nil else {
            return nil
        }
        return L(
            "公网接口必须使用 https://；明文 http:// 仅允许本机 localhost / 127.0.0.1",
            "Remote endpoints require https://; plain http:// is restricted to localhost / 127.0.0.1"
        )
    }

    private func translationFooter(for engine: TranslationEngine) -> String {
        switch engine {
        case .bilibiliIndexTranslate:
            return L(
                "联网警告：启用后会把所选文字（若开启图文直译则包含截图）发送至哔哩哔哩公网推理接口（index-translate.bilibili.com），免 Key 开箱即用；注重完全离线请使用系统翻译。",
                "Cloud notice: Selected text (or cropped screenshots when Image Direct Translate is enabled) is sent to Bilibili's public API (index-translate.bilibili.com). Use Apple Translate for 100% offline privacy."
            )
        case .customOpenAI:
            return L(
                "联网警告：兼容 OpenAI Chat Completions；公网地址强制 HTTPS（明文 HTTP 仅限本机 Ollama / vLLM 等回环服务），API Key 独立保存在系统钥匙串。",
                "Cloud notice: Compatible with OpenAI Chat Completions; remote hosts require HTTPS (plain HTTP allowed only for local loopback services). API keys are stored in macOS Keychain."
            )
        case .appleSystem:
            return ScreenshotTranslationProviderResolver.isAppleSystemAvailable
                ? L("使用 macOS 原生离线翻译，数据完全保留在本机。", "Uses macOS on-device Translation locally with no cloud requests.")
                : L("Apple 系统离线翻译需要 macOS 15 或更高版本。", "Apple On-Device Translation requires macOS 15 or later.")
        }
    }

    private var translationEngineBinding: Binding<TranslationEngine> {
        Binding {
            appState.settings.translationSettings.engine
        } set: { engine in
            aiTestStatusMessage = nil
            appState.updateSettings { $0.translationSettings.engine = engine }
        }
    }

    private var translationTargetBinding: Binding<TranslationTargetLanguage> {
        Binding {
            appState.settings.translationSettings.targetLanguage
        } set: { target in
            appState.updateSettings { $0.translationSettings.targetLanguage = target }
        }
    }

    private var bilibiliModelBinding: Binding<String> {
        Binding {
            appState.settings.translationSettings.bilibiliModel
        } set: { model in
            aiTestStatusMessage = nil
            appState.updateSettings { $0.translationSettings.bilibiliModel = model }
        }
    }

    private var multimodalTranslationBinding: Binding<Bool> {
        Binding {
            appState.settings.translationSettings.preferMultimodalImageTranslation
        } set: { enabled in
            appState.updateSettings { $0.translationSettings.preferMultimodalImageTranslation = enabled }
        }
    }

    private var customEndpointBinding: Binding<String> {
        Binding {
            appState.settings.translationSettings.customEndpointURL
        } set: { value in
            aiTestStatusMessage = nil
            appState.updateSettings { $0.translationSettings.customEndpointURL = value }
        }
    }

    private var customAPIKeyBinding: Binding<String> {
        Binding {
            appState.settings.translationSettings.customAPIKey
        } set: { value in
            appState.updateSettings { $0.translationSettings.customAPIKey = value }
        }
    }

    private var customModelBinding: Binding<String> {
        Binding {
            appState.settings.translationSettings.customModel
        } set: { value in
            aiTestStatusMessage = nil
            appState.updateSettings { $0.translationSettings.customModel = value }
        }
    }

    private func runAITranslationConnectionTest() {
        let snapshot = appState.settings.translationSettings
        isTestingAIConnection = true
        aiTestSucceeded = false
        aiTestStatusMessage = L("正在连接测试…", "Testing connection…")
        Task { @MainActor in
            do {
                let sample = try await AITranslationService.testConnection(settings: snapshot)
                aiTestSucceeded = true
                aiTestStatusMessage = L("连接成功（示例译文：\(sample)）", "Connected (sample: \(sample))")
            } catch {
                aiTestSucceeded = false
                aiTestStatusMessage = error.localizedDescription
            }
            isTestingAIConnection = false
        }
    }
}
