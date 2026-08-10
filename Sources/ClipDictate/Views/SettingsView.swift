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

    @State private var autoModeDraft: Bool = true

    @State private var correctionFromDraft: String = ""
    @State private var correctionToDraft: String = ""
    private let correctionDefaultWholeWord: Bool = true
    private let correctionDefaultMatchCase: Bool = false

    @State private var historyLengthDraft: Double = 20

    private var apiKeyReference: String {
        appModel.settingsStore.settings.apiKeyReference
    }

    private var currentHotkey: HotkeyShortcut {
        HotkeyShortcut.parse(from: appModel.settingsStore.settings.pushToTalkShortcut)
    }

    private var hasAPIKey: Bool {
        hasStoredAPIKey || !apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                SettingsCard(
                    systemImage: "checkmark.seal.fill",
                    title: "Setup",
                    description: "Complete these 3 steps to start dictating.",
                    bodyLeadingInset: 0
                ) {
                    VStack(alignment: .leading, spacing: 10) {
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
                                    Text("If ClipDictate is missing from the list, click “+” in that pane and choose the revealed app.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }

                        StepRow(
                            stepNumber: 3,
                            title: "OpenAI API key",
                            statusText: hasAPIKey ? "Saved" : "Missing",
                            systemStatusImage: hasAPIKey ? "checkmark.circle.fill" : "key.slash",
                            isComplete: hasAPIKey
                        ) {
                            if !hasAPIKey {
                                Text("Paste your key above, then Save.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                SettingsCard(
                    systemImage: "key.fill",
                    title: "API key",
                    description: "Stored encrypted on this Mac (no Keychain prompts). Needed for transcription and cleanup."
                ) {
                    SecureField("OpenAI API key", text: $apiKeyDraft)

                    HStack {
                        Button("Save") { saveApiKey() }
                            .buttonStyle(.borderedProminent)
                        if hasStoredAPIKey {
                            Button("Remove saved key") { removeSavedApiKey() }
                                .buttonStyle(.bordered)
                        }
                        if let apiKeyStatus {
                            Text(apiKeyStatus)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Get it from OpenAI:")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 12) {
                            Link("API keys page", destination: URL(string: "https://platform.openai.com/api-keys")!)
                            Button("How") { openHowToGetApiKey() }
                                .buttonStyle(.borderless)
                        }

                        Text("Example prefix: `sk-`")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                SettingsCard(
                    systemImage: "wand.and.stars",
                    title: "Auto mode",
                    description: "Simple mode. Most people only need to set an API key."
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Use automatic defaults".loc, isOn: $autoModeDraft)
                            .onChange(of: autoModeDraft) { _, isEnabled in
                                appModel.settingsStore.update { $0.autoMode = isEnabled }
                                if isEnabled {
                                    applyAutoModeDefaults()
                                }
                            }

                        Text(
                            autoModeDraft
                            ? "Advanced options are hidden. Disable Auto mode to tune shortcut, language, models, cleanup, memory, and history.".loc
                            : "Advanced options are visible below.".loc
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                }

                if !autoModeDraft {
                    Group {
                        SettingsCard(
                            systemImage: "keyboard",
                            title: "Shortcut",
                            description: "Press and hold to record. Release to transcribe."
                        ) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Current: ".loc + currentHotkey.userLabel())
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                Picker("Shortcut", selection: shortcutBinding) {
                                    Text("Control + Space (hold)").tag(HotkeyShortcut.Preset.controlSpaceHold.rawValue)
                                    Text("Option + Space (hold)").tag(HotkeyShortcut.Preset.optionSpaceHold.rawValue)

                                    let current = appModel.settingsStore.settings.pushToTalkShortcut
                                    let isPreset =
                                        current == HotkeyShortcut.Preset.controlSpaceHold.rawValue ||
                                        current == HotkeyShortcut.Preset.optionSpaceHold.rawValue
                                    if !isPreset {
                                        Text("Custom: \(currentHotkey.userLabel())")
                                            .tag(current)
                                    }
                                }
                                .onChange(of: appModel.settingsStore.settings.pushToTalkShortcut) { _, _ in
                                    appModel.restartHotkeyFromCurrentSettings()
                                }

                                Text("Requires Input Monitoring permission.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                if let warning = currentHotkey.conflictWarning() {
                                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                                        .font(.footnote)
                                        .foregroundStyle(.orange)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                if !hasAPIKey {
                                    Text("Save an API key to enable transcription.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }

                                ShortcutPickerCustomCapture(hasAPIKey: hasAPIKey, onCapture: { captured in
                                    appModel.settingsStore.update { settings in
                                        settings.pushToTalkShortcut = captured.settingString()
                                    }
                                })
                            }
                        }
                        SettingsCard(
                            systemImage: "globe",
                            title: "Language",
                            description: "Auto detects the language. Fixed always uses the language you choose."
                        ) {
                            VStack(alignment: .leading, spacing: 10) {
                                Picker("Language mode", selection: languageModeBinding) {
                                    Text("Auto").tag(LanguageMode.auto)
                                    Text("Fixed").tag(LanguageMode.fixed)
                                }
                                .pickerStyle(.segmented)

                                Picker("Fixed language", selection: fixedLanguageBinding) {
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
                                .pickerStyle(.menu)
                                .disabled(appModel.settingsStore.settings.languageMode != .fixed)
                                .opacity(appModel.settingsStore.settings.languageMode == .fixed ? 1 : 0.6)

                                Text(
                                    appModel.settingsStore.settings.languageMode == .fixed
                                    ? "Fixed mode forces transcription to use this language hint.".loc
                                    : "Auto mode does not require a manual language selection.".loc
                                )
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            }
                        }

                        if hasAPIKey {
                            SettingsCard(
                                systemImage: "mic.badge.waveform",
                                title: "Transcription model",
                                description: "Choose a faster or a higher-quality model."
                            ) {
                                VStack(alignment: .leading, spacing: 8) {
                                    if appModel.modelAvailabilityState == .loading {
                                        Text("Checking available models…")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }

                                    if !appModel.availableTranscriptionModels.isEmpty {
                                        Picker("Model", selection: transcriptionModelBinding) {
                                            ForEach(appModel.availableTranscriptionModels, id: \.self) { model in
                                                Text(model).tag(model)
                                            }
                                        }
                                        .pickerStyle(.menu)
                                    } else if appModel.modelAvailabilityState == .ready {
                                        Text("No transcription models available for this API key.")
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    } else if case .error(let message) = appModel.modelAvailabilityState, hasAPIKey {
                                        Text(message)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .disabled(appModel.availableTranscriptionModels.isEmpty)
                            }

                            SettingsCard(
                                systemImage: "sparkles",
                                title: "Cleanup (optional)",
                                description: "Improves punctuation and readability before copying."
                            ) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Toggle("Improve text before copy", isOn: cleanupEnabledBinding)

                                    if appModel.settingsStore.settings.cleanupEnabled && hasAPIKey {
                                        Picker("Preset", selection: cleanupPresetBinding) {
                                            Text("Minimal cleanup").tag(AppSettings.CleanupPreset.minimal)
                                            Text("Email/message cleanup").tag(AppSettings.CleanupPreset.emailMessage)
                                            Text("Custom instructions").tag(AppSettings.CleanupPreset.custom)
                                        }
                                        .pickerStyle(.menu)

                                        VStack(alignment: .leading, spacing: 8) {
                                            if appModel.modelAvailabilityState == .loading {
                                                Text("Checking available models…")
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)
                                            }

                                            if !appModel.availableCleanupModels.isEmpty {
                                                Picker("Cleanup model", selection: cleanupModelBinding) {
                                                    ForEach(appModel.availableCleanupModels, id: \.self) { model in
                                                        Text(model).tag(model)
                                                    }
                                                }
                                                .pickerStyle(.menu)
                                            } else if appModel.modelAvailabilityState == .ready {
                                                Text("No cleanup models available for this API key.")
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)
                                            } else if case .error(let message) = appModel.modelAvailabilityState, hasAPIKey {
                                                Text(message)
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .disabled(appModel.availableCleanupModels.isEmpty)

                                        if appModel.settingsStore.settings.cleanupPreset == .custom {
                                            Text("Custom instructions")
                                                .font(.footnote)
                                                .foregroundStyle(.secondary)

                                            Text("You can use this for translation and writing style. Example: German speech -> English output in software-engineering tone.")
                                                .font(.footnote)
                                                .foregroundStyle(.secondary)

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

                                                HStack(spacing: 8) {
                                                    Button("Light") { setCleanupCustomInstructions(lightCleanupSuggestion) }
                                                        .buttonStyle(.bordered)
                                                    Button("Email") { setCleanupCustomInstructions(emailCleanupSuggestion) }
                                                        .buttonStyle(.bordered)
                                                    Button("Tech") { setCleanupCustomInstructions(techTermsCleanupSuggestion) }
                                                        .buttonStyle(.bordered)
                                                }

                                                HStack(spacing: 8) {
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
                        } else {
                            SettingsCard(
                                systemImage: "mic.badge.waveform",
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
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                SettingsCard(
                    systemImage: "arrow.triangle.2.circlepath",
                    title: "Auto-fix (memory)",
                    description: "Automatically replace words that are often misheard."
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Auto-fix common mistakes", isOn: correctionsEnabledBinding)

                        if appModel.settingsStore.settings.correctionsEnabled {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 8) {
                                    TextField("Misheard", text: $correctionFromDraft)
                                    Text("→")
                                    TextField("Replace with", text: $correctionToDraft)
                                }

                                Button("Add rule") { addCorrectionRule() }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(correctionFromDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                                              correctionToDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                                Text("Example: `ht` → `how to`")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)

                                if appModel.settingsStore.settings.corrections.isEmpty {
                                    Text("Add your first rule.")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                } else {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ForEach(appModel.settingsStore.settings.corrections) { rule in
                                            HStack {
                                                Text("\(rule.from) → \(rule.to)")
                                                    .lineLimit(1)
                                                Spacer()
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
                    systemImage: "power",
                    title: "Startup",
                    description: "Open ClipDictate automatically when you log in."
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Launch at login", isOn: launchAtLoginBinding)

                        Text(LaunchAtLoginService.statusDescription)
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        if case .notFound = SMAppService.mainApp.status {
                            Text("Launch at login needs a packaged .app (not `swift run`).")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                SettingsCard(
                    systemImage: "rectangle.stack.badge.person.crop",
                    title: "HUD & history",
                    description: "Show quick status messages and keep recent transcripts."
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Show HUD", isOn: showHUDBinding)
                            .onChange(of: appModel.settingsStore.settings.showHUD) { _, isEnabled in
                                if isEnabled {
                                    appModel.previewHUD()
                                }
                            }

                        Toggle("Play sounds", isOn: playSoundsBinding)

                        Toggle("Paste-ready mode", isOn: pasteReadyModeBinding)
                        Text("Trims whitespace and lightly normalizes punctuation before copying.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 10) {
                            Text((appModel.settingsStore.settings.showHUD ? "HUD is enabled." : "HUD is disabled.").loc)
                                .font(.footnote)
                                .foregroundStyle(.secondary)

                            if appModel.settingsStore.settings.showHUD {
                                Button("Preview HUD") {
                                    appModel.previewHUD()
                                }
                                .buttonStyle(.borderless)
                            }
                        }

                        .onChange(of: appModel.settingsStore.settings.historyLength) { _, newValue in
                            historyLengthDraft = Double(newValue)
                        }

                        Stepper(value: $historyLengthDraft, in: 5...50, step: 1) {
                            Text("History length: ".loc + "\(appModel.settingsStore.settings.historyLength)")
                        }
                        .onChange(of: historyLengthDraft) { _, newValue in
                            appModel.settingsStore.update { $0.historyLength = Int(newValue.rounded()) }
                        }

                        Button("Clear history") {
                            appModel.historyStore.clear()
                        }
                        .buttonStyle(.borderless)
                        .help("Delete saved transcripts from local history")
                    }
                }

                SettingsCard(
                    systemImage: "mic.fill",
                    title: "Permissions",
                    description: "Allow Microphone and Input Monitoring in macOS Settings."
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Microphone")
                            Spacer()
                            Text(micPermissionLabel)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        if micPermission != .granted {
                            Button("Request Microphone Access") { requestMicrophoneAccess() }
                                .buttonStyle(.bordered)
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("If the shortcut doesn’t respond, enable Input Monitoring for ClipDictate.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 12) {
                                Button("Open Input Monitoring") { openInputMonitoringPrivacy() }
                                    .buttonStyle(.borderless)
                                Button("Reveal ClipDictate.app") { Permissions.revealApplicationBundle() }
                                    .buttonStyle(.borderless)
                            }
                            Text("Missing from the list? Click “+” and select the revealed ClipDictate.app.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            refreshStoredAPIKeyState()
            refreshMicPermission()
            autoModeDraft = appModel.settingsStore.settings.autoMode
            historyLengthDraft = Double(appModel.settingsStore.settings.historyLength)
            // Load model lists when a key exists, without exposing key text in UI.
            if hasAPIKey {
                appModel.refreshModelAvailabilityIfPossible()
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
            bodyLeadingInset: CGFloat = 32,
            @ViewBuilder content: () -> Content
        ) {
            self.systemImage = systemImage
            self.title = title
            self.description = description
            self.bodyLeadingInset = bodyLeadingInset
            self.content = content()
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: systemImage)
                        .foregroundStyle(.secondary)
                        .font(.system(size: 16))
                        .frame(width: 22, alignment: .center)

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
            .padding(14)
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 2)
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
                HStack(alignment: .firstTextBaseline) {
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

                    Text(title.loc)
                        .font(.subheadline)
                        .foregroundStyle(.primary)

                    Spacer()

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
            }
            .padding(12)
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var micPermissionLabel: String {
        switch micPermission {
        case .granted: return "Granted".loc
        case .denied: return "Denied".loc
        case .undetermined: return "Not determined".loc
        @unknown default: return "Unknown".loc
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

    private var cleanupEnabledBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.cleanupEnabled },
            set: { newValue in
                appModel.settingsStore.update { $0.cleanupEnabled = newValue }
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
            settings.pushToTalkShortcut = HotkeyShortcut.Preset.controlSpaceHold.rawValue
            settings.languageMode = .auto
            settings.transcriptionModel = "gpt-4o-mini-transcribe"
            settings.cleanupEnabled = false
            settings.cleanupModel = "gpt-4o-mini"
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
            VStack(alignment: .leading, spacing: 10) {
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
                        Spacer()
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
                        Text("Set is allowed, but recording needs an API key.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(10)
            .background(.thinMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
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
        if let envKey = ProcessInfo.processInfo.environment["CLIPDICTATE_OPENAI_API_KEY"],
           !envKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            hasStoredAPIKey = true
            apiKeyStatus = "Using env var key (debug)".loc
            return
        }
        hasStoredAPIKey = APIKeyResolver.hasStoredKey(reference: apiKeyReference)
        if hasStoredAPIKey {
            if SecureSecretStore.containsSecret(account: apiKeyReference) {
                apiKeyStatus = "API key saved on this Mac".loc
            } else {
                apiKeyStatus = "Using local-dev key file".loc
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
            apiKeyStatus = "Verifying API key…".loc

            appModel.restartHotkeyFromCurrentSettings()

            Task { @MainActor in
                let ok = await appModel.verifyAPIKeyAndLoadModels()
                if ok {
                    apiKeyStatus = "Saved".loc
                } else {
                    if case .error(let message) = appModel.modelAvailabilityState {
                        apiKeyStatus = message
                    } else {
                        apiKeyStatus = "Key verification failed".loc
                    }
                }
            }
        } catch {
            apiKeyStatus = "Could not save API key".loc
        }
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

    private func openPrivacyAndSecurity() {
        openInputMonitoringPrivacy()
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

