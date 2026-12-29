import SwiftUI
import AVFoundation
import AppKit
import ServiceManagement

struct SettingsView: View {
    @EnvironmentObject private var appModel: AppModel

    @State private var apiKeyDraft: String = ""
    @State private var hasStoredAPIKey: Bool = false
    @State private var apiKeyStatus: String?
    @State private var micPermission = AVAudioApplication.shared.recordPermission
    @State private var microphoneInputDevices: [MicrophoneInputDevice] = []
    @State private var microphoneTestMessage: String?
    @State private var microphoneTestSucceeded: Bool?

    @State private var autoModeDraft: Bool = true

    @State private var correctionFromDraft: String = ""
    @State private var correctionToDraft: String = ""
    private let correctionDefaultWholeWord: Bool = true
    private let correctionDefaultMatchCase: Bool = false

    @State private var historyLengthDraft: Double = 20
    @State private var setupDetailsExpanded: Bool = false

    private var apiKeyReference: String {
        appModel.settingsStore.settings.apiKeyReference
    }

    private var currentHotkey: HotkeyShortcut {
        HotkeyShortcut.parse(from: appModel.settingsStore.settings.pushToTalkShortcut)
    }

    private var currentProvider: SpeechProvider {
        appModel.settingsStore.settings.speechProvider
    }

    private var canConfigureModels: Bool {
        hasAPIKey || currentProvider.allowsMissingAPIKey
    }

    private var hasAPIKey: Bool {
        hasStoredAPIKey || !apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var isCustomEndpointUsable: Bool {
        !currentProvider.usesConfigurableBaseURL
            || appModel.settingsStore.settings.customEndpointEvaluation.isUsable
    }

    private var isSetupComplete: Bool {
        micPermission == .granted
            && appModel.inputMonitoringState == .granted
            && isCustomEndpointUsable
            && (currentProvider.allowsMissingAPIKey
                || appModel.apiKeyHealth.isCompleteForSetupChecklist)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SettingsLayout.sectionSpacing) {
                SettingsCard(
                    systemImage: "checkmark.seal.fill",
                    title: "Setup",
                    description: "Complete these 3 steps to start dictating.",
                    bodyLeadingInset: 0
                ) {
                    if isSetupComplete && !setupDetailsExpanded {
                        Button {
                            setupDetailsExpanded = true
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                                    .frame(width: SettingsLayout.iconWidth, alignment: .center)
                                Text("Setup complete")
                                    .font(.subheadline.weight(.medium))
                                Spacer(minLength: 0)
                                Text("Show details")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, SettingsLayout.bodyLeadingInset)
                    } else {
                        VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                            if isSetupComplete {
                                Button {
                                    setupDetailsExpanded = false
                                } label: {
                                    HStack {
                                        Spacer(minLength: 0)
                                        Text("Hide details")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }

                            StepRow(
                                stepNumber: 1,
                                title: "Microphone",
                                statusText: micPermission == .granted ? "Enabled" : "Required",
                                systemStatusImage: micPermission == .granted ? "checkmark.circle.fill" : "exclamationmark.circle",
                                isComplete: micPermission == .granted
                            ) {
                                if micPermission != .granted {
                                    Button("Request") { requestMicrophoneAccess() }
                                        .buttonStyle(.bordered)
                                }
                            }

                            StepRow(
                                stepNumber: 2,
                                title: "Input Monitoring",
                                statusText: inputMonitoringStatusText,
                                systemStatusImage: "lock.open",
                                isComplete: appModel.inputMonitoringState == .granted,
                                accessoryActionTitle: "Open Input Monitoring",
                                accessoryAction: { openInputMonitoringPrivacy() }
                            ) {
                                if appModel.inputMonitoringState != .granted {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Button("Request access") {
                                            requestInputMonitoringAccess()
                                        }
                                        .buttonStyle(.bordered)
                                        Button("Reveal ClipDictate.app") {
                                            Permissions.revealApplicationBundle()
                                        }
                                        .buttonStyle(.borderless)
                                        Text("If ClipDictate isn’t in the list, click “+” and choose the app that was just revealed.")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }

                            StepRow(
                                stepNumber: 3,
                                title: currentProvider.usesConfigurableBaseURL ? "Speech server" : "\(currentProvider.displayName) API key",
                                statusText: apiKeyStepStatusText,
                                systemStatusImage: appModel.apiKeyHealth.systemImage,
                                isComplete: isCustomEndpointUsable
                                    && (currentProvider.allowsMissingAPIKey
                                        || appModel.apiKeyHealth.isCompleteForSetupChecklist)
                            ) {
                                if currentProvider.id == .custom {
                                    Text("Set the server address in Speech API below, then click Check. A key is optional for most local servers.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                } else if currentProvider.id == .cloudflare {
                                    Text("Deploy the example Worker, then paste its HTTPS address and secret in Speech API below and click Check.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                } else if !hasAPIKey {
                                    Text("Paste your key in the section below, then click Save.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                } else if case .noCredits = appModel.apiKeyHealth.kind {
                                    Text("Key is saved, but there’s no credit left. Add credit under Billing below (a ChatGPT plan won’t work).")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }

                SettingsCard(
                    systemImage: "waveform.badge.mic",
                    title: "Microphone",
                    description: "Choose an input and test that it captures your voice."
                ) {
                    VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                        SettingsFormRow("Input") {
                            Picker("", selection: microphoneDeviceBinding) {
                                Text("System default").tag("")
                                if !appModel.settingsStore.settings.microphoneDeviceUID.isEmpty,
                                   !microphoneInputDevices.contains(where: {
                                       $0.uid == appModel.settingsStore.settings.microphoneDeviceUID
                                   }) {
                                    Text("Unavailable microphone")
                                        .tag(appModel.settingsStore.settings.microphoneDeviceUID)
                                }
                                ForEach(microphoneInputDevices) { device in
                                    Text(device.name).tag(device.uid)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .disabled(appModel.isWorkflowBusy)
                        }

                        HStack(spacing: 10) {
                            Button((appModel.isTestingMicrophone ? "Speak now…" : "Test microphone").loc) {
                                microphoneTestMessage = nil
                                microphoneTestSucceeded = nil
                                let previouslySelectedUID = appModel.settingsStore.settings.microphoneDeviceUID
                                Task { @MainActor in
                                    do {
                                        let detected = try await appModel.testMicrophone()
                                        microphoneTestSucceeded = detected
                                        if detected {
                                            microphoneTestMessage = "Microphone is capturing audio."
                                        } else if appModel.settingsStore.settings.microphoneDeviceUID != previouslySelectedUID {
                                            microphoneTestMessage = "No audio detected. Switched to the built-in microphone; test again."
                                        } else {
                                            microphoneTestMessage = "No audio detected. Speak during the test or choose another input."
                                        }
                                    } catch {
                                        microphoneTestSucceeded = false
                                        microphoneTestMessage = (error as? AppError)?.userFacingMessage ?? error.localizedDescription
                                    }
                                }
                            }
                            .buttonStyle(.bordered)
                            .disabled(appModel.isWorkflowBusy)

                            Button("Refresh") {
                                refreshMicrophoneInputDevices()
                            }
                            .buttonStyle(.borderless)
                            .disabled(appModel.isWorkflowBusy)
                        }

                        if let fallback = appModel.microphoneFallbackName {
                            Text("Microphone fallback: ".loc + fallback)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }

                        if let microphoneTestMessage {
                            Text(microphoneTestMessage.loc)
                                .font(.footnote)
                                .foregroundStyle(microphoneTestSucceeded == true ? .green : .secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            SettingsFootnote("If an input is unavailable or initially silent, ClipDictate tries the built-in microphone during recording.")
                        }
                    }
                }

                SettingsCard(
                    systemImage: "mic.fill",
                    title: "Dictate",
                    description: "Hold to record. Release to copy. Paste anywhere with ⌘V."
                ) {
                    dictateHowTo
                }

                SettingsCard(
                    systemImage: "key.fill",
                    title: "Speech API",
                    description: currentProvider.shortHelp
                ) {
                    VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                        SettingsFormRow("Provider") {
                            Picker("", selection: speechProviderBinding) {
                                ForEach(SpeechProvider.all) { provider in
                                    Text(provider.displayName).tag(provider.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .disabled(appModel.isWorkflowBusy)
                        }

                        if currentProvider.usesConfigurableBaseURL {
                            customServerFields
                        }

                        SecureField("Paste API key (\(currentProvider.keyPlaceholder))", text: $apiKeyDraft)

                        HStack(spacing: 10) {
                            let checkTitle = currentProvider.allowsMissingAPIKey ? "Check" : "Check key"
                            let checkDisabled = (!hasAPIKey && !currentProvider.allowsMissingAPIKey)
                                || !isCustomEndpointUsable
                                || appModel.apiKeyHealth.kind == .checking

                            if currentProvider.usesConfigurableBaseURL {
                                Button(checkTitle) { checkSpeechAPI() }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(checkDisabled)
                                Button("Save key") { saveApiKey() }
                                    .buttonStyle(.bordered)
                                    .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            } else {
                                Button("Save") { saveApiKey() }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                                Button(checkTitle) { checkSpeechAPI() }
                                    .buttonStyle(.bordered)
                                    .disabled(checkDisabled)
                            }
                            if hasStoredAPIKey {
                                Button("Remove") { removeSavedApiKey() }
                                    .buttonStyle(.bordered)
                            }
                            Spacer(minLength: 0)
                        }

                        apiKeyHealthPanel

                        if let helpURL = currentProvider.helpURL {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(currentProvider.id == .cloudflare ? "Need the Worker?" : "Need a key?")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                HStack(spacing: 12) {
                                    Link(
                                        currentProvider.id == .cloudflare ? "Example Worker on GitHub" : "Get an API key",
                                        destination: helpURL
                                    )
                                    if currentProvider.id == .openai {
                                        Link("Add credit", destination: URL(string: "https://platform.openai.com/settings/organization/billing")!)
                                    }
                                    if currentProvider.id == .cloudflare {
                                        Link(
                                            "Workers AI docs",
                                            destination: URL(string: "https://developers.cloudflare.com/workers-ai/")!
                                        )
                                    }
                                }
                            }
                        }
                    }
                }

                SettingsCard(
                    systemImage: "wand.and.stars",
                    title: "Auto mode",
                    description: "Recommended for most people. Turn this off only if you want to change models or shortcuts."
                ) {
                    VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                        Toggle("Use recommended defaults".loc, isOn: $autoModeDraft)
                            .onChange(of: autoModeDraft) { _, isEnabled in
                                appModel.settingsStore.update { $0.autoMode = isEnabled }
                                if isEnabled {
                                    applyAutoModeDefaults()
                                }
                            }

                        SettingsFootnote(
                            autoModeDraft
                            ? "Extra options are hidden. Speech API stays here so you can change provider or key. Turn Auto mode off to change shortcut, language, models, cleanup, and more."
                            : "Extra options are shown below."
                        )
                    }
                }

                SettingsCard(
                    systemImage: "eye",
                    title: "Feedback",
                    description: "On-screen HUD and optional sounds while dictating."
                ) {
                    VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                        Toggle("Show HUD", isOn: showHUDBinding)
                            .onChange(of: appModel.settingsStore.settings.showHUD) { _, isEnabled in
                                if isEnabled {
                                    appModel.previewHUD()
                                }
                            }

                        if appModel.settingsStore.settings.showHUD {
                            Button("Preview HUD") {
                                appModel.previewHUD()
                            }
                            .buttonStyle(.borderless)
                        }

                        Toggle("Play sounds", isOn: playSoundsBinding)
                    }
                }

                if !autoModeDraft {
                    Group {
                        SettingsCard(
                            systemImage: "keyboard",
                            title: "Shortcut",
                            description: "Press and hold to record. Release to transcribe."
                        ) {
                            VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                SettingsFormRow("Shortcut") {
                                    Picker("", selection: shortcutBinding) {
                                        Text("Control + Space (hold)").tag(HotkeyShortcut.Preset.controlSpaceHold.rawValue)
                                        Text("Option + Space (hold)").tag(HotkeyShortcut.Preset.optionSpaceHold.rawValue)
                                        Text("Globe / Fn (hold)").tag(HotkeyShortcut.Preset.globeFnHold.rawValue)

                                        let current = appModel.settingsStore.settings.pushToTalkShortcut
                                        let isPreset = HotkeyShortcut.Preset(rawValue: current) != nil
                                        if !isPreset {
                                            Text("Custom: \(currentHotkey.userLabel())")
                                                .tag(current)
                                        }
                                    }
                                    .labelsHidden()
                                    .disabled(appModel.isWorkflowBusy)
                                    .onChange(of: appModel.settingsStore.settings.pushToTalkShortcut) { _, _ in
                                        appModel.restartHotkeyFromCurrentSettings()
                                    }
                                }

                                VStack(alignment: .leading, spacing: 6) {
                                    SettingsFootnote("Current: \(currentHotkey.userLabel())")
                                    SettingsFootnote("Requires Input Monitoring permission.")

                                    if appModel.isWorkflowBusy {
                                        SettingsFootnote("Shortcut changes are paused while dictation is in progress.")
                                    }

                                    if let warning = currentHotkey.conflictWarning() {
                                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                                            .font(.footnote)
                                            .foregroundStyle(.orange)
                                            .fixedSize(horizontal: false, vertical: true)
                                        if currentHotkey.isFunctionKey {
                                            Button("Open Keyboard Settings") {
                                                Permissions.openKeyboardSettings()
                                            }
                                            .buttonStyle(.bordered)
                                        }
                                    }

                                    if !hasAPIKey {
                                        SettingsFootnote("Save an API key to enable transcription.")
                                    }
                                }

                                ShortcutPickerCustomCapture(hasAPIKey: hasAPIKey, onCapture: { captured in
                                    guard !appModel.isWorkflowBusy else { return }
                                    appModel.settingsStore.update { settings in
                                        settings.pushToTalkShortcut = captured.settingString()
                                    }
                                })
                                .disabled(appModel.isWorkflowBusy)
                            }
                        }
                        SettingsCard(
                            systemImage: "globe",
                            title: "Language",
                            description: "Auto detects the language. Fixed always uses the language you choose."
                        ) {
                            VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                Picker("Language mode", selection: languageModeBinding) {
                                    Text("Auto").tag(LanguageMode.auto)
                                    Text("Fixed").tag(LanguageMode.fixed)
                                }
                                .pickerStyle(.segmented)

                                SettingsFormRow("Fixed language") {
                                    Picker("", selection: fixedLanguageBinding) {
                                        Text("English").tag(FixedLanguage.english)
                                        Text("German").tag(FixedLanguage.german)
                                        Text("French").tag(FixedLanguage.french)
                                        Text("Spanish").tag(FixedLanguage.spanish)
                                        Text("Italian").tag(FixedLanguage.italian)
                                        Text("Portuguese").tag(FixedLanguage.portuguese)
                                        Text("Dutch").tag(FixedLanguage.dutch)
                                        Text("Polish").tag(FixedLanguage.polish)
                                        Text("Turkish").tag(FixedLanguage.turkish)
                                        Text("Japanese").tag(FixedLanguage.japanese)
                                        Text("Korean").tag(FixedLanguage.korean)
                                        Text("Chinese").tag(FixedLanguage.chinese)
                                    }
                                    .labelsHidden()
                                    .pickerStyle(.menu)
                                    .disabled(appModel.settingsStore.settings.languageMode != .fixed)
                                    .opacity(appModel.settingsStore.settings.languageMode == .fixed ? 1 : 0.6)
                                }

                                SettingsFootnote(
                                    appModel.settingsStore.settings.languageMode == .fixed
                                    ? "Transcription uses the language you chose."
                                    : "Auto detects the spoken language."
                                )
                            }
                        }

                        if canConfigureModels {
                            SettingsCard(
                                systemImage: "waveform.badge.mic",
                                title: "Transcription model",
                                description: "Choose a faster or a higher-quality model."
                            ) {
                                VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                    if appModel.modelAvailabilityState == .loading {
                                        SettingsFootnote("Checking available models…")
                                    }

                                    if !appModel.availableTranscriptionModels.isEmpty {
                                        SettingsFormRow("Model") {
                                            Picker("", selection: transcriptionModelBinding) {
                                                ForEach(appModel.availableTranscriptionModels, id: \.self) { model in
                                                    Text(model).tag(model)
                                                }
                                            }
                                            .labelsHidden()
                                            .pickerStyle(.menu)
                                        }
                                    } else if appModel.modelAvailabilityState == .ready {
                                        SettingsFootnote("No transcription models available for this API key.")
                                    } else if case .error(let message) = appModel.modelAvailabilityState, hasAPIKey {
                                        SettingsFootnote(message)
                                    }
                                }
                                .disabled(appModel.availableTranscriptionModels.isEmpty)
                            }

                            SettingsCard(
                                systemImage: "sparkles",
                                title: "Cleanup (optional)",
                                description: "Improves punctuation and readability before copying."
                            ) {
                                VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                    Toggle("Improve text before copy", isOn: cleanupEnabledBinding)
                                        .disabled(cleanupToggleDisabled)

                                    if cleanupToggleDisabled && appModel.modelAvailabilityState == .ready {
                                        SettingsFootnote(cleanupUnavailableMessage)
                                    }

                                    if appModel.settingsStore.settings.cleanupEnabled && canConfigureModels {
                                        SettingsFormRow("Preset") {
                                            Picker("", selection: cleanupPresetBinding) {
                                                Text("Minimal cleanup").tag(AppSettings.CleanupPreset.minimal)
                                                Text("Email/message cleanup").tag(AppSettings.CleanupPreset.emailMessage)
                                                Text("Custom instructions").tag(AppSettings.CleanupPreset.custom)
                                            }
                                            .labelsHidden()
                                            .pickerStyle(.menu)
                                        }

                                        VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                            if appModel.modelAvailabilityState == .loading {
                                                SettingsFootnote("Checking available models…")
                                            }

                                            if !appModel.availableCleanupModels.isEmpty {
                                                SettingsFormRow("Cleanup model") {
                                                    Picker("", selection: cleanupModelBinding) {
                                                        ForEach(appModel.availableCleanupModels, id: \.self) { model in
                                                            Text(model).tag(model)
                                                        }
                                                    }
                                                    .labelsHidden()
                                                    .pickerStyle(.menu)
                                                }
                                            } else if appModel.modelAvailabilityState == .ready {
                                                SettingsFootnote(cleanupUnavailableMessage)
                                            } else if case .error(let message) = appModel.modelAvailabilityState, hasAPIKey {
                                                SettingsFootnote(message)
                                            }
                                        }
                                        .disabled(appModel.availableCleanupModels.isEmpty)

                                        if appModel.settingsStore.settings.cleanupPreset == .custom {
                                            VStack(alignment: .leading, spacing: 8) {
                                                Text("Custom instructions")
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)

                                                SettingsFootnote("You can use this for translation and writing style. Example: German speech -> English output in software-engineering tone.")

                                                TextEditor(text: cleanupCustomInstructionsBinding)
                                                    .frame(height: 95)
                                                    .overlay(
                                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                            .stroke(Color.secondary.opacity(appModel.settingsStore.settings.cleanupCustomInstructions.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.35 : 0.9), lineWidth: 1)
                                                    )

                                                VStack(alignment: .leading, spacing: 8) {
                                                    Text("Suggestions")
                                                        .font(.footnote)
                                                        .foregroundStyle(.secondary)

                                                    LazyVGrid(
                                                        columns: [GridItem(.adaptive(minimum: 120), spacing: 8)],
                                                        alignment: .leading,
                                                        spacing: 8
                                                    ) {
                                                        Button("Light") { setCleanupCustomInstructions(lightCleanupSuggestion) }
                                                            .buttonStyle(.bordered)
                                                        Button("Email") { setCleanupCustomInstructions(emailCleanupSuggestion) }
                                                            .buttonStyle(.bordered)
                                                        Button("Tech") { setCleanupCustomInstructions(techTermsCleanupSuggestion) }
                                                            .buttonStyle(.bordered)
                                                        Button("DE -> EN Tech Journal") { setCleanupCustomInstructions(germanToEnglishTechJournalSuggestion) }
                                                            .buttonStyle(.bordered)
                                                        Button("Meeting Summary EN") { setCleanupCustomInstructions(meetingSummaryEnglishSuggestion) }
                                                            .buttonStyle(.bordered)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        } else {
                            SettingsCard(
                                systemImage: "waveform.badge.mic",
                                title: "Transcription model",
                                description: "Choose a faster or a higher-quality model."
                            ) {
                                Text("Save an API key to load available transcription models.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }

                            SettingsCard(
                                systemImage: "sparkles",
                                title: "Cleanup (optional)",
                                description: "Improves punctuation and readability before copying."
                            ) {
                                Text("Save an API key to enable cleanup presets and models.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        SettingsCard(
                            systemImage: "arrow.triangle.2.circlepath",
                            title: "Auto-fix (memory)",
                            description: "Automatically replace words that are often misheard."
                        ) {
                            VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                Toggle("Auto-fix common mistakes", isOn: correctionsEnabledBinding)

                                if appModel.settingsStore.settings.correctionsEnabled {
                                    VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                        HStack(alignment: .bottom, spacing: 10) {
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Misheard")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                TextField("ht", text: $correctionFromDraft)
                                            }
                                            Text("→")
                                                .font(.title3)
                                                .foregroundStyle(.secondary)
                                                .padding(.bottom, 6)
                                            VStack(alignment: .leading, spacing: 4) {
                                                Text("Replace with")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                                TextField("how to", text: $correctionToDraft)
                                            }
                                        }

                                        Button("Add rule") { addCorrectionRule() }
                                            .buttonStyle(.borderedProminent)
                                            .disabled(correctionFromDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                                      correctionToDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                                        SettingsFootnote("Example: `ht` → `how to`")

                                        if appModel.settingsStore.settings.corrections.isEmpty {
                                            SettingsFootnote("Add your first rule.")
                                        } else {
                                            VStack(alignment: .leading, spacing: 6) {
                                                ForEach(appModel.settingsStore.settings.corrections) { rule in
                                                    HStack(spacing: 8) {
                                                        Text("\(rule.from) → \(rule.to)")
                                                            .lineLimit(1)
                                                        Spacer(minLength: 0)
                                                        Button { removeCorrectionRule(rule.id) } label: {
                                                            Image(systemName: "trash")
                                                        }
                                                        .buttonStyle(.borderless)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        SettingsCard(
                            systemImage: "doc.on.clipboard",
                            title: "Clipboard & history",
                            description: "How text is prepared for paste and how many transcripts to keep."
                        ) {
                            VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                                Toggle("Paste-ready mode", isOn: pasteReadyModeBinding)
                                SettingsFootnote("Trims whitespace and lightly normalizes punctuation before copying.")

                                Stepper(value: $historyLengthDraft, in: 5...50, step: 1) {
                                    Text("History length: ".loc + "\(appModel.settingsStore.settings.historyLength)")
                                }
                                .onChange(of: historyLengthDraft) { _, newValue in
                                    appModel.settingsStore.update { $0.historyLength = Int(newValue.rounded()) }
                                }
                                .onChange(of: appModel.settingsStore.settings.historyLength) { _, newValue in
                                    historyLengthDraft = Double(newValue)
                                }

                                Button("Clear history") {
                                    appModel.historyStore.clear()
                                }
                                .buttonStyle(.borderless)
                                .help("Delete saved transcripts from local history")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                SettingsCard(
                    systemImage: "hand.raised",
                    title: "Spoken instructions",
                    description: "Decide whether things you say can act as commands on the result."
                ) {
                    VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                        SettingsFormRow("Speech is") {
                            Picker("", selection: spokenInstructionModeBinding) {
                                ForEach(SpokenInstructionMode.allCases, id: \.self) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }

                        switch appModel.settingsStore.settings.spokenInstructionMode {
                        case .verbatim:
                            SettingsFootnote("Say “write an email about the delay” and you get those exact words on the clipboard — not a generated email.")

                            Toggle("Discard AI output that rewrites your words", isOn: verbatimGuardEnabledBinding)
                            SettingsFootnote("Safety net for cleanup: if the result no longer matches what you said, your words are copied instead. Discarded results are listed in History.")

                        case .triggerPhrase:
                            SettingsFormRow("Trigger phrase") {
                                TextField(SpokenInstructionParser.defaultTriggerPhrase, text: instructionTriggerPhraseBinding)
                                    .frame(maxWidth: 200)
                            }

                            SettingsFootnote("Everything after the trigger phrase runs as an instruction; everything before it is the content. Example: “Tom is late again. \(triggerPhrasePreview) turn this into a short polite email.”")

                            Text("Anything picked up by the microphone can now change the result — including speech that is not yours.")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)

                            if !hasCleanupCapableModel {
                                SettingsFootnote("Needs a chat model (same server as cleanup). Without one, the instruction stays plain text.")
                            }
                        }
                    }
                }

                SettingsCard(
                    systemImage: "chart.bar",
                    title: "Usage",
                    description: "Local estimates of OpenAI API spend from ClipDictate — not your OpenAI invoice. Savings compare against a typical dictation subscription (~$15/mo)."
                ) {
                    UsageSummaryPanel(
                        ledger: appModel.usageStore.ledger,
                        onReset: { appModel.usageStore.reset() }
                    )
                }

                SettingsCard(
                    systemImage: "power",
                    title: "Startup",
                    description: "Open ClipDictate automatically when you log in."
                ) {
                    VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                        Toggle("Launch at login", isOn: launchAtLoginBinding)

                        SettingsFootnote(LaunchAtLoginService.statusDescription)

                        if case .notFound = SMAppService.mainApp.status {
                            Text("Launch at login needs the installed ClipDictate.app.")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                updatesSettingsCard
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            refreshStoredAPIKeyState()
            refreshMicPermission()
            refreshMicrophoneInputDevices()
            autoModeDraft = appModel.settingsStore.settings.autoMode
            historyLengthDraft = Double(appModel.settingsStore.settings.historyLength)
            if hasAPIKey {
                Task { @MainActor in
                    _ = await appModel.verifyAPIKeyAndLoadModels()
                    syncApiKeyStatusFromHealth()
                }
            } else if currentProvider.allowsMissingAPIKey,
                      !appModel.settingsStore.settings.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Task { @MainActor in
                    _ = await appModel.verifyAPIKeyAndLoadModels()
                    syncApiKeyStatusFromHealth()
                }
            } else {
                syncApiKeyStatusFromHealth()
            }
        }
    }

    @ViewBuilder
    private var dictateHowTo: some View {
        VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
            HStack(alignment: .center, spacing: 12) {
                ShortcutKeycap(label: currentHotkey.compactUserLabel())
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hold to record · release to copy")
                        .font(.subheadline)
                    SettingsFootnote("Copied to the clipboard — paste with ⌘V")
                }

                Spacer(minLength: 0)
            }

            if currentHotkey.isFunctionKey {
                VStack(alignment: .leading, spacing: 8) {
                    SettingsFootnote("If the key does nothing, set Keyboard → “Press Globe key to” → Do Nothing, and turn off the system Dictation shortcut.")
                    Button("Open Keyboard Settings") {
                        Permissions.openKeyboardSettings()
                    }
                    .buttonStyle(.bordered)
                }
            }

            HStack(spacing: 12) {
                if autoModeDraft {
                    Button("Change shortcut…") {
                        autoModeDraft = false
                        appModel.settingsStore.update { $0.autoMode = false }
                    }
                    .buttonStyle(.borderless)
                }
                if appModel.settingsStore.settings.showHUD {
                    Button("Preview HUD") {
                        appModel.previewHUD()
                    }
                    .buttonStyle(.borderless)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var microphoneDeviceBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.microphoneDeviceUID },
            set: { uid in
                appModel.settingsStore.update { $0.microphoneDeviceUID = uid }
                microphoneTestMessage = nil
                microphoneTestSucceeded = nil
            }
        )
    }

    private func refreshMicrophoneInputDevices() {
        microphoneInputDevices = MicrophoneInputDeviceCatalog.availableDevices()
    }

    @ViewBuilder
    private var customServerFields: some View {
        let evaluation = appModel.settingsStore.settings.customEndpointEvaluation
        let typed = appModel.settingsStore.settings.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 8) {
            SettingsFormRow("Server") {
                TextField(
                    currentProvider.id == .cloudflare
                        ? "https://clipdictate-speech.your-subdomain.workers.dev"
                        : "127.0.0.1:8000",
                    text: customAPIBaseURLBinding
                )
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { checkSpeechAPI() }
            }

            if currentProvider.id == .cloudflare {
                SettingsFootnote("Deploy examples/cloudflare-speech-worker, then paste the Worker HTTPS address. ClipDictate adds /v1. The Worker must accept POST /audio/transcriptions and, for cleanup, POST /chat/completions.")
            } else {
                SettingsFootnote("Your server must accept OpenAI speech requests (POST /audio/transcriptions). Cleanup is optional when the same server supports POST /chat/completions.")
            }

            if typed.isEmpty {
                if currentProvider.id == .cloudflare {
                    SettingsFootnote("A Worker address is required.")
                } else {
                    SettingsFootnote("Empty uses \(SpeechProvider.custom.defaultBaseURL.absoluteString).")
                }
            } else if evaluation.isUsable,
                      let normalized = evaluation.url?.absoluteString,
                      typed != normalized {
                SettingsFootnote("Will use \(normalized)")
            }

            if let errorMessage = evaluation.errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let warningMessage = evaluation.warningMessage {
                Label(warningMessage, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func checkSpeechAPI() {
        Task { @MainActor in
            apiKeyStatus = nil
            _ = await appModel.verifyAPIKeyAndLoadModels()
            syncApiKeyStatusFromHealth()
        }
    }

    @ViewBuilder
    private var apiKeyHealthPanel: some View {
        let health = appModel.apiKeyHealth
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: health.systemImage)
                    .foregroundStyle(apiKeyHealthColor)
                Text(health.title)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
            }

            Text(health.detail(for: currentProvider))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if let apiKeyStatus, apiKeyStatus != health.title {
                Text(apiKeyStatus)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if case .noCredits = health.kind {
                Link(
                    "Open Billing",
                    destination: URL(string: "https://platform.openai.com/settings/organization/billing")!
                )
                .font(.footnote)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
    }

    private var apiKeyHealthColor: Color {
        switch appModel.apiKeyHealth.kind {
        case .ready:
            return .green
        case .checking:
            return .secondary
        case .noCredits, .invalidKey, .error:
            return .orange
        case .idle, .missing:
            return .secondary
        }
    }

    private var updatesSettingsCard: some View {
        let updateStore = appModel.updateCheckStore
        let installed = AppVersion.fromBundle()

        return SettingsCard(
            systemImage: "arrow.triangle.2.circlepath",
            title: "Updates"
        ) {
            VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                SettingsFormRow("Installed") {
                    Text(installed.displayString)
                        .font(.body.monospacedDigit())
                        .textSelection(.enabled)
                }

                Button {
                    Task { @MainActor in
                        await appModel.checkForUpdates()
                    }
                } label: {
                    if updateStore.isChecking {
                        Text("Checking…")
                    } else {
                        Text("Check for updates")
                    }
                }
                .buttonStyle(.bordered)
                .disabled(updateStore.isChecking)

                if let available = updateStore.availableUpdate {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Update available: \(available.version.displayString)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.orange)

                        HStack(spacing: 12) {
                            Link("View release", destination: available.releaseURL)
                            if let dmg = available.dmgURL {
                                Link("Download DMG", destination: dmg)
                            }
                            Button("Dismiss") {
                                appModel.dismissUpdateHint()
                            }
                            .buttonStyle(.borderless)
                        }
                        .font(.footnote)
                    }
                } else if let status = updateStore.lastStatusMessage {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var apiKeyStepStatusText: String {
        if currentProvider.usesConfigurableBaseURL, !isCustomEndpointUsable {
            return "Fix address"
        }
        if !hasAPIKey {
            return currentProvider.allowsMissingAPIKey ? "Optional" : "Missing"
        }
        switch appModel.apiKeyHealth.kind {
        case .ready:
            return "Ready"
        case .checking:
            return "Checking…"
        case .noCredits:
            return "Out of credit"
        case .invalidKey:
            return "Not accepted"
        case .error:
            return "Couldn’t check"
        case .missing, .idle:
            return "Saved"
        }
    }

    private enum SettingsLayout {
        static let iconWidth: CGFloat = 22
        static let iconTitleSpacing: CGFloat = 10
        static let bodyLeadingInset: CGFloat = iconWidth + iconTitleSpacing
        static let cardPadding: CGFloat = 14
        static let sectionSpacing: CGFloat = 12
        static let contentSpacing: CGFloat = 10
        static let formLabelWidth: CGFloat = 148
        static let stepExtraLeadingInset: CGFloat = 52
    }

    private struct SettingsFootnote: View {
        let text: String

        init(_ text: String) {
            self.text = text
        }

        var body: some View {
            Text(text.loc)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct SettingsFormRow<Control: View>: View {
        let label: String
        let labelWidth: CGFloat
        let control: Control

        init(
            _ label: String,
            labelWidth: CGFloat = SettingsLayout.formLabelWidth,
            @ViewBuilder control: () -> Control
        ) {
            self.label = label
            self.labelWidth = labelWidth
            self.control = control()
        }

        var body: some View {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label.loc)
                    .frame(width: labelWidth, alignment: .leading)
                control
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private struct SettingsCard<Content: View>: View {
        let systemImage: String
        let title: String
        let description: String?
        let bodyLeadingInset: CGFloat
        let content: Content

        @State private var showInfoPopover: Bool = false

        init(
            systemImage: String,
            title: String,
            description: String? = nil,
            bodyLeadingInset: CGFloat = SettingsLayout.bodyLeadingInset,
            @ViewBuilder content: () -> Content
        ) {
            self.systemImage = systemImage
            self.title = title
            self.description = description
            self.bodyLeadingInset = bodyLeadingInset
            self.content = content()
        }

        var body: some View {
            VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                HStack(alignment: .top, spacing: SettingsLayout.iconTitleSpacing) {
                    Image(systemName: systemImage)
                        .foregroundStyle(.secondary)
                        .font(.system(size: 16))
                        .frame(width: SettingsLayout.iconWidth, alignment: .center)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(title.loc)
                                .font(.headline)
                            if let description {
                                Button {
                                    showInfoPopover = true
                                } label: {
                                    Image(systemName: "info.circle")
                                        .font(.system(size: 13))
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                                .popover(isPresented: $showInfoPopover) {
                                    Text(description.loc)
                                        .font(.footnote)
                                        .foregroundStyle(.primary)
                                        .padding(12)
                                        .frame(width: 280, alignment: .leading)
                                }
                            }
                        }
                    }
                }

                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, bodyLeadingInset)
            }
            .padding(SettingsLayout.cardPadding)
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private struct StepRow<Extra: View>: View {
        let stepNumber: Int
        let title: String
        let statusText: String
        let systemStatusImage: String
        let isComplete: Bool
        let accessoryActionTitle: String?
        let accessoryAction: (() -> Void)?
        let extra: Extra

        init(
            stepNumber: Int,
            title: String,
            statusText: String,
            systemStatusImage: String,
            isComplete: Bool,
            accessoryActionTitle: String? = nil,
            accessoryAction: (() -> Void)? = nil,
            @ViewBuilder extra: () -> Extra
        ) {
            self.stepNumber = stepNumber
            self.title = title
            self.statusText = statusText
            self.systemStatusImage = systemStatusImage
            self.isComplete = isComplete
            self.accessoryActionTitle = accessoryActionTitle
            self.accessoryAction = accessoryAction
            self.extra = extra()
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    ZStack {
                        Circle()
                            .fill(isComplete ? Color.green.opacity(0.85) : Color.secondary.opacity(0.20))
                        Text("\(stepNumber)")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(isComplete ? Color.white : Color.secondary)
                    }
                    .frame(width: 24, height: 24)

                    Image(systemName: systemStatusImage)
                        .foregroundStyle(isComplete ? Color.green.opacity(0.9) : .secondary)
                        .frame(width: 16, alignment: .center)

                    Text(title.loc)
                        .font(.subheadline)
                        .foregroundStyle(.primary)

                    Spacer(minLength: 8)

                    if let accessoryActionTitle, let accessoryAction {
                        Button(accessoryActionTitle.loc, action: accessoryAction)
                            .buttonStyle(.borderless)
                    }

                    Text(statusText.loc)
                        .font(.footnote)
                        .foregroundStyle(isComplete ? Color.green.opacity(0.95) : .secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(isComplete ? Color.green.opacity(0.14) : Color.secondary.opacity(0.10))
                        )
                }

                extra
                    .padding(.leading, SettingsLayout.stepExtraLeadingInset)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var inputMonitoringStatusText: String {
        switch appModel.inputMonitoringState {
        case .granted:
            return "Enabled"
        case .denied, .unknown:
            return "Needed for press-and-hold"
        }
    }

    private var transcriptionModelBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.transcriptionModel },
            set: { newValue in
                appModel.settingsStore.update { $0.transcriptionModel = newValue }
            }
        )
    }

    private var speechProviderBinding: Binding<SpeechProviderID> {
        Binding(
            get: { appModel.settingsStore.settings.speechProviderID },
            set: { applySpeechProvider($0) }
        )
    }

    private var customAPIBaseURLBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.apiBaseURL },
            set: { newValue in
                appModel.settingsStore.update { $0.apiBaseURL = newValue }
            }
        )
    }

    private func applySpeechProvider(_ id: SpeechProviderID) {
        guard id != appModel.settingsStore.settings.speechProviderID else { return }
        let provider = SpeechProvider.named(id)
        apiKeyDraft = ""
        appModel.settingsStore.update { settings in
            settings.speechProviderID = id
            settings.apiKeyReference = provider.apiKeyReference
            settings.transcriptionModel = provider.defaultTranscriptionModel
            if provider.defaultCleanupModel.isEmpty {
                settings.cleanupModel = SpeechProvider.customFallbackCleanupModel
            } else {
                settings.cleanupModel = provider.defaultCleanupModel
            }
        }
        refreshStoredAPIKeyState()
        let shouldCheck = hasAPIKey
            || (provider.allowsMissingAPIKey
                && !appModel.settingsStore.settings.apiBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if shouldCheck {
            Task { @MainActor in
                _ = await appModel.verifyAPIKeyAndLoadModels()
                syncApiKeyStatusFromHealth()
            }
        }
    }

    // Intentionally use local state for Auto mode toggle reliability.

    private var languageModeBinding: Binding<LanguageMode> {
        Binding(
            get: { appModel.settingsStore.settings.languageMode },
            set: { newValue in
                appModel.settingsStore.update { $0.languageMode = newValue }
            }
        )
    }

    private var fixedLanguageBinding: Binding<FixedLanguage> {
        Binding(
            get: { appModel.settingsStore.settings.fixedLanguage },
            set: { newValue in
                appModel.settingsStore.update { $0.fixedLanguage = newValue }
            }
        )
    }

    private var cleanupToggleDisabled: Bool {
        appModel.modelAvailabilityState == .ready && appModel.availableCleanupModels.isEmpty
    }

    /// Spoken instructions need the same chat endpoint that cleanup uses.
    private var hasCleanupCapableModel: Bool {
        !cleanupToggleDisabled
    }

    private var triggerPhrasePreview: String {
        let phrase = appModel.settingsStore.settings.instructionTriggerPhrase
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return (phrase.isEmpty ? SpokenInstructionParser.defaultTriggerPhrase : phrase) + ":"
    }

    private var cleanupUnavailableMessage: String {
        if currentProvider.usesConfigurableBaseURL {
            return "No chat models found on this server. Cleanup needs POST /chat/completions."
        }
        return "No cleanup models available for this API key."
    }

    private var cleanupEnabledBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.cleanupEnabled },
            set: { newValue in
                appModel.settingsStore.update { $0.cleanupEnabled = newValue }
            }
        )
    }

    private var spokenInstructionModeBinding: Binding<SpokenInstructionMode> {
        Binding(
            get: { appModel.settingsStore.settings.spokenInstructionMode },
            set: { newValue in
                appModel.settingsStore.update { $0.spokenInstructionMode = newValue }
            }
        )
    }

    private var instructionTriggerPhraseBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.instructionTriggerPhrase },
            set: { newValue in
                appModel.settingsStore.update { $0.instructionTriggerPhrase = newValue }
            }
        )
    }

    private var verbatimGuardEnabledBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.verbatimGuardEnabled },
            set: { newValue in
                appModel.settingsStore.update { $0.verbatimGuardEnabled = newValue }
            }
        )
    }

    private var cleanupPresetBinding: Binding<AppSettings.CleanupPreset> {
        Binding(
            get: { appModel.settingsStore.settings.cleanupPreset },
            set: { newValue in
                appModel.settingsStore.update { $0.cleanupPreset = newValue }
            }
        )
    }

    private var cleanupModelBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.cleanupModel },
            set: { newValue in
                appModel.settingsStore.update { $0.cleanupModel = newValue }
            }
        )
    }

    private var cleanupCustomInstructionsBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.cleanupCustomInstructions },
            set: { newValue in
                appModel.settingsStore.update { $0.cleanupCustomInstructions = newValue }
            }
        )
    }

    private var lightCleanupSuggestion: String {
        """
        Clean up dictation errors lightly. Remove repeated filler words and obvious speech disfluencies.
        Preserve meaning, formatting intent, and technical terms. Do not invent content.
        """
    }

    private var emailCleanupSuggestion: String {
        """
        Clean up dictation for email/message use. Fix obvious grammar and punctuation while preserving intent.
        Preserve technical terms, names, and code symbols. Do not invent content.
        """
    }

    private var techTermsCleanupSuggestion: String {
        """
        Preserve technical terms, names, and code symbols exactly. Remove only disfluencies and accidental repetition.
        Do not invent content or add facts.
        """
    }

    private var germanToEnglishTechJournalSuggestion: String {
        """
        Translate the transcript to clear English.
        Use a concise technical journal style for software engineering.
        Preserve code symbols, API names, library names, and architecture terms exactly.
        Keep the original meaning and intent. Do not add facts.
        Return only the final text.
        """
    }

    private var meetingSummaryEnglishSuggestion: String {
        """
        Rewrite as polished English meeting notes.
        Keep decisions, action items, and blockers explicit.
        Preserve technical terms and names exactly.
        Keep it concise and do not invent details.
        Return only the final text.
        """
    }

    private func setCleanupCustomInstructions(_ text: String) {
        appModel.settingsStore.update { $0.cleanupCustomInstructions = text }
    }

    private func applyAutoModeDefaults() {
        appModel.settingsStore.update { settings in
            settings.pushToTalkShortcut = HotkeyShortcut.Preset.globeFnHold.rawValue
            settings.languageMode = .auto
            settings.transcriptionModel = settings.speechProvider.defaultTranscriptionModel
            settings.cleanupEnabled = false
            settings.cleanupModel = settings.speechProvider.defaultCleanupModel
            settings.cleanupPreset = .minimal
            settings.correctionsEnabled = false
            settings.showHUD = true
            settings.historyLength = 20
        }
        appModel.restartHotkeyFromCurrentSettings()
    }

    private var shortcutBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.pushToTalkShortcut },
            set: { newValue in
                appModel.settingsStore.update { $0.pushToTalkShortcut = newValue }
            }
        )
    }

    private struct ShortcutPickerCustomCapture: View {
        let hasAPIKey: Bool
        let onCapture: (HotkeyShortcut) -> Void

        @State private var isCapturing = false

        var body: some View {
            VStack(alignment: .leading, spacing: SettingsLayout.contentSpacing) {
                Text("Custom shortcut")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if isCapturing {
                    ShortcutCaptureView(
                        onCapture: { shortcut in
                            isCapturing = false
                            onCapture(shortcut)
                        },
                        onCancel: {
                            isCapturing = false
                        }
                    )
                    .frame(height: 1)

                    HStack(spacing: 8) {
                        Image(systemName: "record.circle")
                            .foregroundStyle(.orange)
                        Text("Press keys now (Esc cancels)")
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 0)
                        Button("Cancel") {
                            isCapturing = false
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.orange.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    Button {
                        isCapturing = true
                    } label: {
                        Label("Set custom shortcut…", systemImage: "keyboard.badge.ellipsis")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                    .disabled(false)

                    if !hasAPIKey {
                        SettingsFootnote("You can set a shortcut now. Transcription still needs an API key.")
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
        }
    }

    private var showHUDBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.showHUD },
            set: { newValue in
                appModel.settingsStore.update { $0.showHUD = newValue }
            }
        )
    }

    private var playSoundsBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.playSounds },
            set: { newValue in
                appModel.settingsStore.update { $0.playSounds = newValue }
            }
        )
    }

    private var pasteReadyModeBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.pasteReadyMode },
            set: { newValue in
                appModel.settingsStore.update { $0.pasteReadyMode = newValue }
            }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.launchAtLogin },
            set: { newValue in
                do {
                    try LaunchAtLoginService.setEnabled(newValue)
                    appModel.settingsStore.update { $0.launchAtLogin = LaunchAtLoginService.isEnabled }
                } catch {
                    appModel.settingsStore.update { $0.launchAtLogin = LaunchAtLoginService.isEnabled }
                    apiKeyStatus = "Could not update launch at login: \(error.localizedDescription)"
                }
            }
        )
    }

    private var correctionsEnabledBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.correctionsEnabled },
            set: { newValue in
                appModel.settingsStore.update { $0.correctionsEnabled = newValue }
            }
        )
    }

    private func refreshStoredAPIKeyState() {
        if currentProvider.id == .openai,
           let envKey = ProcessInfo.processInfo.environment["CLIPDICTATE_OPENAI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            hasStoredAPIKey = true
            apiKeyStatus = "Using an API key from the environment".loc
            return
        }
        hasStoredAPIKey = APIKeyResolver.hasStoredKey(reference: apiKeyReference)
        if hasStoredAPIKey {
            if SecureSecretStore.containsSecret(account: apiKeyReference) {
                apiKeyStatus = "API key saved on this Mac".loc
            } else {
                apiKeyStatus = "Using a local key file".loc
            }
        } else {
            apiKeyStatus = nil
        }
    }

    private func saveApiKey() {
        let trimmed = apiKeyDraft.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            apiKeyStatus = "API key cannot be empty".loc
            return
        }

        do {
            try SecureSecretStore.setSecret(trimmed, account: apiKeyReference)
            apiKeyDraft = ""
            hasStoredAPIKey = true
            APIKeyResolver.invalidate(reference: apiKeyReference)
            APIKeyResolver.prime(reference: apiKeyReference, apiKey: trimmed)
            apiKeyStatus = nil

            appModel.restartHotkeyFromCurrentSettings()

            Task { @MainActor in
                _ = await appModel.verifyAPIKeyAndLoadModels()
                syncApiKeyStatusFromHealth()
            }
        } catch {
            apiKeyStatus = "Could not save the key.".loc
        }
    }

    private func syncApiKeyStatusFromHealth() {
        // Status lives in the health panel; keep this only for short transient notes.
        apiKeyStatus = nil
    }

    private func removeSavedApiKey() {
        do {
            try SecureSecretStore.removeSecret(account: apiKeyReference)
            hasStoredAPIKey = false
            apiKeyDraft = ""
            APIKeyResolver.invalidate(reference: apiKeyReference)
            appModel.settingsStore.update { settings in
                settings.cleanupEnabled = false
            }
            apiKeyStatus = "Saved API key removed".loc
            appModel.refreshModelAvailabilityIfPossible()
        } catch {
            apiKeyStatus = "Failed to remove API key".loc
        }
    }

    private func refreshMicPermission() {
        micPermission = AVAudioApplication.shared.recordPermission
    }

    private func requestMicrophoneAccess() {
        AVAudioApplication.requestRecordPermission { granted in
            DispatchQueue.main.async {
                self.micPermission = granted ? .granted : .denied
                if !granted {
                    Permissions.openMicrophoneSettings()
                }
            }
        }
    }

    private func requestInputMonitoringAccess() {
        let granted = Permissions.requestInputMonitoringAccess()
        appModel.refreshInputMonitoringState()
        Permissions.openInputMonitoringSettings()
        if !granted {
            // Give TCC a moment, then reveal the bundle for the “+” picker.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                Permissions.revealApplicationBundle()
            }
        }
    }

    private func openInputMonitoringPrivacy() {
        Permissions.requestInputMonitoringAccess()
        Permissions.openInputMonitoringSettings()
    }

    private func openHowToGetApiKey() {
        NSWorkspace.shared.open(URL(string: "https://platform.openai.com/api-keys")!)
    }

    private func addCorrectionRule() {
        let from = correctionFromDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let to = correctionToDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !from.isEmpty, !to.isEmpty else { return }

        let rule = TranscriptCorrection(
            from: from,
            to: to,
            wholeWord: correctionDefaultWholeWord,
            matchCase: correctionDefaultMatchCase
        )

        appModel.settingsStore.update { settings in
            // Replace any existing identical "from" rule (simple UX).
            if let idx = settings.corrections.firstIndex(where: { $0.from.caseInsensitiveCompare(from) == .orderedSame }) {
                settings.corrections[idx] = rule
            } else {
                settings.corrections.append(rule)
            }
        }

        correctionFromDraft = ""
        correctionToDraft = ""
    }

    private func removeCorrectionRule(_ id: UUID) {
        appModel.settingsStore.update { settings in
            settings.corrections.removeAll { $0.id == id }
        }
    }
}

private struct UsageSummaryPanel: View {
    let ledger: UsageLedger
    let onReset: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if ledger.allTime.transcriptionCalls == 0 && ledger.allTime.cleanupCalls == 0 {
                Text("No API usage yet. After a successful dictation, estimates show up here.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    periodBlock(
                        title: "This month",
                        totals: ledger.thisMonth,
                        savingsUSD: ledger.thisMonthSavingsUSD
                    )
                    Divider().opacity(0.35)
                    periodBlock(
                        title: "All time",
                        totals: ledger.allTime,
                        savingsUSD: ledger.allTimeSavingsUSD,
                        monthsWithUsage: ledger.monthsWithUsage
                    )
                }

                Text(savingsFootnote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Button("Reset usage stats") {
                onReset()
            }
            .buttonStyle(.borderless)
            .disabled(ledger.allTime.transcriptionCalls == 0 && ledger.allTime.cleanupCalls == 0)
            .help("Clear local usage estimates only — does not affect OpenAI billing")
        }
    }

    private var savingsFootnote: String {
        let price = formatUSD(OpenAIUsagePricing.alternativeMonthlyUSD)
        return "Savings compare estimated API spend to \(OpenAIUsagePricing.alternativeName) (~\(price)/mo). Transcription estimates use \(formatUSD(0.003))/min (mini) or \(formatUSD(0.006))/min (full); cleanup uses token rates when available. OpenAI’s billing dashboard is the source of truth."
    }

    @ViewBuilder
    private func periodBlock(
        title: String,
        totals: UsageTotals,
        savingsUSD: Double,
        monthsWithUsage: Int? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.semibold))

            HStack {
                Text("Audio")
                Spacer()
                Text(formatMinutes(totals.audioMinutes))
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)

            HStack {
                Text("Dictations")
                Spacer()
                Text("\(totals.successfulTranscriptions)")
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)

            HStack {
                Text("API calls")
                Spacer()
                Text(apiCallsText(totals: totals))
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)

            HStack {
                Text("Est. OpenAI spend")
                Spacer()
                Text(formatUSD(totals.estimatedCostUSD))
                    .foregroundStyle(.secondary)
            }
            .font(.footnote)

            HStack {
                Text("Est. saved vs a typical subscription")
                Spacer()
                Text(formatUSD(savingsUSD))
                    .foregroundStyle(savingsUSD > 0 ? Color.green.opacity(0.9) : .secondary)
            }
            .font(.footnote)

            if let monthsWithUsage {
                let monthWord = monthsWithUsage == 1 ? "month" : "months"
                Text("Assumes \(monthsWithUsage) \(monthWord) of a ~\(formatUSD(OpenAIUsagePricing.alternativeMonthlyUSD))/mo subscription.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func apiCallsText(totals: UsageTotals) -> String {
        "\(totals.transcriptionCalls) transcribe, \(totals.cleanupCalls) cleanup"
    }

    private func formatMinutes(_ minutes: Double) -> String {
        if minutes <= 0 { return "0 min" }
        if minutes < 1 {
            let seconds = Int((minutes * 60).rounded())
            return "\(seconds)s"
        }
        if minutes < 10 {
            return String(format: "%.1f min", minutes)
        }
        return String(format: "%.0f min", minutes.rounded())
    }

    private func formatUSD(_ value: Double) -> String {
        if value < 0.01 && value > 0 {
            return String(format: "$%.4f", value)
        }
        return String(format: "$%.2f", value)
    }
}

