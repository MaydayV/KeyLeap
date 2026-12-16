import KeyLeapCore
import SwiftUI

extension SettingsPanelView {
    var recordingSettings: some View {
        let recordSettings = appState.settings.screenRecordSettings
        let unlimitedBadge = isFeatureNew(FeatureBadgeCatalog.recordingUnlimitedMP4)

        return VStack(alignment: .leading, spacing: 20) {
            SettingsGroup(title: L("录制参数", "Recording Parameters")) {
                SettingsRow(title: L("默认格式", "Default Format")) {
                    SettingsSegmentedPicker(
                        selection: recordFormatBinding,
                        options: ScreenRecordFileFormat.allCases.map {
                            .init(value: $0, title: $0.displayName)
                        }
                    )
                }

                SettingsDivider()

                SettingsRow(
                    title: L("默认时长", "Default Duration"),
                    detail: recordDurationDetail,
                    isNew: unlimitedBadge
                ) {
                    HStack(spacing: 8) {
                        if recordSettings.exportFormat == .mp4 {
                            Toggle(
                                L("不限", "Unlimited"),
                                isOn: Binding(
                                    get: { recordSettings.isUnlimited },
                                    set: { unlimited in
                                        appState.updateSettings {
                                            $0.screenRecordSettings.durationSeconds = unlimited
                                                ? ScreenRecordSettings.unlimitedDurationSeconds
                                                : ScreenRecordSettings.defaultDurationSeconds
                                        }
                                    }
                                )
                            )
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        }
                        if !recordSettings.isUnlimited {
                            SettingsNumericControl(
                                value: recordDurationBinding,
                                range: ScreenRecordSettings.durationSecondsRange,
                                unit: "s"
                            )
                        }
                    }
                }

                SettingsDivider()

                SettingsRow(
                    title: L("画质", "Quality"),
                    detail: recordQualityEstimateDetail
                ) {
                    SettingsSegmentedPicker(
                        selection: recordQualityBinding,
                        options: ScreenRecordQuality.allCases.map {
                            .init(value: $0, title: $0.displayName)
                        }
                    )
                }

                SettingsDivider()

                SettingsRow(title: L("默认帧率", "Default Frame Rate")) {
                    Picker(L("默认帧率", "Default Frame Rate"), selection: recordFPSBinding) {
                        ForEach(ScreenRecordSettings.allowedFrameRates, id: \.self) { fps in
                            Text("\(fps) fps").tag(fps)
                        }
                    }
                    .settingsMenuPicker()
                }

                SettingsDivider()

                SettingsRow(
                    title: L("视频编码", "Video Codec"),
                    help: L(
                        "H.265 (HEVC) 体积更小且画质更佳；如需兼容旧设备可切回 H.264。",
                        "H.265 (HEVC) produces smaller files at higher quality; switch to H.264 for legacy compatibility."
                    ),
                    isEnabled: recordSettings.exportFormat != .gif
                ) {
                    SettingsSegmentedPicker(
                        selection: recordVideoCodecBinding,
                        options: ScreenRecordVideoCodec.allCases.map {
                            .init(value: $0, title: $0.displayName)
                        }
                    )
                    .disabled(recordSettings.exportFormat == .gif)
                }
            }

            let isGIF = recordSettings.exportFormat == .gif
            SettingsGroup(
                title: L("声音", "Audio"),
                help: L("仅 MP4 支持录音；系统声音与麦克风同时开启时自动混成单轨。", "Audio is recorded in MP4 only; both sources mix automatically into one track.")
            ) {
                SettingsRow(title: L("录制系统声音", "Record System Audio"), isEnabled: !isGIF) {
                    SettingsToggle(isOn: recordSystemAudioBinding)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("录制麦克风", "Record Microphone"),
                    detail: recordMicrophoneDetail,
                    isEnabled: !isGIF && ScreenRecordMicrophoneCapture.isSupported
                ) {
                    SettingsToggle(isOn: recordMicrophoneBinding)
                        .disabled(!ScreenRecordMicrophoneCapture.isSupported)
                }
            }
            .disabled(isGIF)

            SettingsGroup(
                title: L("自动运镜", "Auto Zoom"),
                help: L("录制完成后按鼠标点击位置平滑推拉镜头，仅 MP4 生效。", "Smoothly zooms toward mouse clicks after recording (MP4 only).")
            ) {
                SettingsRow(title: L("启用自动运镜", "Enable Auto Zoom"), isEnabled: !isGIF) {
                    SettingsToggle(isOn: recordAutoZoomBinding)
                }

                if recordSettings.autoZoomEnabled {
                    SettingsDivider()

                    SettingsRow(title: L("推近幅度", "Zoom Depth"), isEnabled: !isGIF) {
                        SettingsSegmentedPicker(
                            selection: recordAutoZoomIntensityBinding,
                            options: ScreenRecordAutoZoomIntensity.allCases.map {
                                .init(value: $0, title: $0.displayName)
                            }
                        )
                    }

                    SettingsDivider()

                    SettingsRow(title: L("跟随灵敏度", "Sensitivity"), isEnabled: !isGIF) {
                        SettingsSegmentedPicker(
                            selection: recordAutoZoomSensitivityBinding,
                            options: ScreenRecordAutoZoomSensitivity.allCases.map {
                                .init(value: $0, title: $0.displayName)
                            }
                        )
                    }
                }
            }
            .disabled(isGIF)

            SettingsGroup(title: L("画面叠加", "Overlays")) {
                SettingsRow(title: L("开始前倒计时", "Countdown Before Start")) {
                    SettingsToggle(isOn: recordCountdownBinding)
                }

                SettingsDivider()

                SettingsRow(title: L("显示光标", "Show Cursor")) {
                    SettingsToggle(isOn: recordShowsCursorBinding)
                }

                SettingsDivider()

                SettingsRow(title: L("点击效果", "Click Effects")) {
                    SettingsToggle(isOn: recordClickEffectsBinding)
                }

                SettingsDivider()

                SettingsRow(
                    title: L("按键显示", "Keystroke HUD"),
                    help: L("需授予辅助功能权限，密码框输入自动屏蔽。", "Requires Accessibility permission; masked automatically in password fields.")
                ) {
                    SettingsToggle(isOn: recordKeyHUDBinding)
                }

                if !accessibilityGranted {
                    SettingsDivider()

                    SettingsInlineHintRow(
                        message: L("按键显示需要辅助功能权限才能捕获组合键。", "Keystroke HUD requires Accessibility permission."),
                        actionTitle: L("去开启权限 →", "Grant Permission →")
                    ) {
                        navigateTo(section: .system)
                    }
                }
            }

            SettingsGroup(title: L("保存位置", "Save Location")) {
                SettingsRow(
                    title: L("录屏保存位置", "Recording Save Location"),
                    detail: recordPathDetail,
                    isHighlighted: highlightedTargetID == "record_save_dir"
                ) {
                    HStack(spacing: 8) {
                        if !appState.settings.screenRecordSettings.outputDirectoryPath.isEmpty {
                            Button(L("恢复默认", "Reset")) {
                                appState.updateSettings {
                                    $0.screenRecordSettings.outputDirectoryPath = ""
                                }
                            }
                            .settingsActionButton()
                        }
                        Button {
                            chooseRecordOutputDirectory()
                        } label: {
                            Label(L("选择…", "Choose…"), appSymbol: "folder")
                        }
                        .settingsActionButton()
                    }
                }
                .id("record_save_dir")

                SettingsDivider()

                SettingsRow(title: L("每次询问保存位置", "Always Ask for Location")) {
                    SettingsToggle(isOn: recordAskPathBinding)
                }
            }
        }
    }

    private var recordQualityEstimateDetail: String {
        let estimate = ScreenRecordStorageEstimate.estimate(
            settings: appState.settings.screenRecordSettings,
            pointWidth: 1920,
            pointHeight: 1080,
            backingScale: 1
        )
        return L("1080p 估算：\(estimate.caption)", "1080p est.: \(estimate.caption)")
    }

    private var recordSystemAudioBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.recordSystemAudio
        } set: { value in
            appState.updateSettings { $0.screenRecordSettings.recordSystemAudio = value }
        }
    }

    /// 打开麦克风前先申请权限；没有权限时开关保持关闭并说明原因。
    private var recordMicrophoneBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.recordMicrophone
        } set: { value in
            guard value else {
                appState.updateSettings { $0.screenRecordSettings.recordMicrophone = false }
                return
            }
            Task { @MainActor in
                let granted = await ScreenRecordMicrophoneCapture.requestAccess()
                microphoneDenied = !granted
                appState.updateSettings { $0.screenRecordSettings.recordMicrophone = granted }
            }
        }
    }

    private var recordMicrophoneDetail: String? {
        if !ScreenRecordMicrophoneCapture.isSupported {
            return L("当前构建不支持麦克风录制", "Microphone unavailable in this build")
        }
        if microphoneDenied {
            return L("无麦克风权限，请在「系统设置 › 隐私与安全性 › 麦克风」中允许", "Microphone denied. Allow \(AppIdentity.displayName) in System Settings › Privacy & Security › Microphone")
        }
        return nil
    }

    private var recordDurationDetail: String? {
        let recordSettings = appState.settings.screenRecordSettings
        guard recordSettings.isUnlimited else { return nil }
        return ScreenRecordStorageEstimate.estimate(
            settings: recordSettings,
            pointWidth: 1920,
            pointHeight: 1080,
            backingScale: 1
        ).caption
    }

    private var recordDurationBinding: Binding<Int> {
        Binding {
            Int(appState.settings.screenRecordSettings.durationSeconds.rounded())
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.durationSeconds = ScreenRecordSettings.clampDuration(
                    Double(value),
                    format: $0.screenRecordSettings.exportFormat
                )
            }
        }
    }

    private var recordFPSBinding: Binding<Int> {
        Binding {
            appState.settings.screenRecordSettings.framesPerSecond
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.framesPerSecond = ScreenRecordSettings.clampFPS(value)
            }
        }
    }

    private var recordVideoCodecBinding: Binding<ScreenRecordVideoCodec> {
        Binding {
            appState.settings.screenRecordSettings.videoCodec
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.videoCodec = value
            }
        }
    }

    private var recordShowsCursorBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.showsCursor
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.showsCursor = value
            }
        }
    }

    private var recordClickEffectsBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.showClickEffects
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.showClickEffects = value
            }
        }
    }

    private var recordKeyHUDBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.showKeyHUD
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.showKeyHUD = value
            }
        }
    }

    private var recordFormatBinding: Binding<ScreenRecordFileFormat> {
        Binding {
            appState.settings.screenRecordSettings.exportFormat
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.exportFormat = value
                if value == .gif && $0.screenRecordSettings.durationSeconds == 0 {
                    $0.screenRecordSettings.durationSeconds = ScreenRecordSettings.defaultDurationSeconds
                }
            }
        }
    }

    private var recordQualityBinding: Binding<ScreenRecordQuality> {
        Binding {
            appState.settings.screenRecordSettings.quality
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.quality = value
            }
        }
    }

    private var recordAutoZoomBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.autoZoomEnabled
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.autoZoomEnabled = value
                if value {
                    $0.screenRecordSettings.autoZoomTipDismissed = true
                }
            }
        }
    }

    private var recordAutoZoomIntensityBinding: Binding<ScreenRecordAutoZoomIntensity> {
        Binding {
            appState.settings.screenRecordSettings.autoZoomIntensity
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.autoZoomIntensity = value
            }
        }
    }

    private var recordAutoZoomSensitivityBinding: Binding<ScreenRecordAutoZoomSensitivity> {
        Binding {
            appState.settings.screenRecordSettings.autoZoomSensitivity
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.autoZoomSensitivity = value
            }
        }
    }

    private var recordCountdownBinding: Binding<Bool> {
        Binding {
            appState.settings.screenRecordSettings.countdownEnabled
        } set: { value in
            appState.updateSettings {
                $0.screenRecordSettings.countdownEnabled = value
            }
        }
    }
}
