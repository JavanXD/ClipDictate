import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appModel: AppModel

    @State private var apiKeyDraft: String = ""
    @State private var apiKeyStatus: String?

    private var apiKeyReference: String {
        appModel.settingsStore.settings.apiKeyReference
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text("API Key")
                    .font(.subheadline)
                SecureField("Paste your OpenAI API key", text: $apiKeyDraft)
                    .textFieldStyle(.roundedBorder)
                HStack {
                    Button("Save API Key") {
                        saveApiKey()
                    }
                    .buttonStyle(.borderedProminent)

                    if let apiKeyStatus {
                        Text(apiKeyStatus)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Transcription Model")
                    .font(.subheadline)
                Picker("Model", selection: transcriptionModelBinding) {
                    Text("gpt-4o-mini-transcribe").tag("gpt-4o-mini-transcribe")
                    Text("gpt-4o-transcribe").tag("gpt-4o-transcribe")
                    Text("whisper-1").tag("whisper-1")
                }
                .pickerStyle(.menu)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Language Mode")
                    .font(.subheadline)
                Picker("Language", selection: languageModeBinding) {
                    Text("Auto").tag(LanguageMode.auto)
                    Text("Fixed").tag(LanguageMode.fixed)
                }
                .pickerStyle(.segmented)

                if appModel.settingsStore.settings.languageMode == .fixed {
                    Picker("Fixed language", selection: fixedLanguageBinding) {
                        Text("English").tag(FixedLanguage.english)
                        Text("German").tag(FixedLanguage.german)
                    }
                    .pickerStyle(.segmented)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Enable cleanup pass", isOn: cleanupEnabledBinding)
                Picker("Cleanup preset", selection: cleanupPresetBinding) {
                    Text("Minimal cleanup").tag(AppSettings.CleanupPreset.minimal)
                    Text("Email/message cleanup").tag(AppSettings.CleanupPreset.emailMessage)
                }
                .pickerStyle(.menu)

                Picker("Cleanup model", selection: cleanupModelBinding) {
                    Text("gpt-4o-mini").tag("gpt-4o-mini")
                    Text("gpt-4o").tag("gpt-4o")
                }
                .pickerStyle(.menu)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("Shortcut (press-and-hold)")
                    .font(.subheadline)
                Picker("Shortcut", selection: shortcutBinding) {
                    Text("Control + Space (hold)").tag(HotkeyShortcut.Preset.controlSpaceHold.rawValue)
                    Text("Option + Space (hold)").tag(HotkeyShortcut.Preset.optionSpaceHold.rawValue)
                }
                .pickerStyle(.menu)
                .onChange(of: appModel.settingsStore.settings.pushToTalkShortcut) { _, _ in
                    appModel.restartHotkeyFromCurrentSettings()
                }
            }

            Toggle("Show HUD", isOn: showHUDBinding)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("History length")
                    Spacer()
                    Text("\(appModel.settingsStore.settings.historyLength)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Slider(value: historyLengthBinding, in: 5...50, step: 1)
            }
        }
        .padding(12)
        .background(.thinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task {
            loadApiKeyFromKeychain()
        }
        .onAppear {
            ActivationPolicyManager.setDockVisible(true)
        }
        .onDisappear {
            ActivationPolicyManager.setDockVisible(false)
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

    private var shortcutBinding: Binding<String> {
        Binding(
            get: { appModel.settingsStore.settings.pushToTalkShortcut },
            set: { newValue in
                appModel.settingsStore.update { $0.pushToTalkShortcut = newValue }
            }
        )
    }

    private var showHUDBinding: Binding<Bool> {
        Binding(
            get: { appModel.settingsStore.settings.showHUD },
            set: { newValue in
                appModel.settingsStore.update { $0.showHUD = newValue }
            }
        )
    }

    private var historyLengthBinding: Binding<Double> {
        Binding<Double>(
            get: { Double(appModel.settingsStore.settings.historyLength) },
            set: { newValue in
                appModel.settingsStore.update { $0.historyLength = Int(newValue.rounded()) }
            }
        )
    }

    private func loadApiKeyFromKeychain() {
        let existing = KeychainService.shared.getSecret(account: apiKeyReference) ?? ""
        apiKeyDraft = existing
        apiKeyStatus = nil
    }

    private func saveApiKey() {
        let trimmed = apiKeyDraft.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            apiKeyStatus = "API key cannot be empty"
            return
        }

        do {
            try KeychainService.shared.setSecret(trimmed, account: apiKeyReference)
            apiKeyStatus = "Saved"
        } catch {
            apiKeyStatus = "Keychain save failed"
        }
    }
}

