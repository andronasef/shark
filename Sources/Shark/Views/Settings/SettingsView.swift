import SwiftUI

public struct SettingsView: View {
    @ObservedObject var settings = SharkSettings.shared
    @AppStorage(AppLocalization.preferenceKey) private var language = AppLanguage.system.rawValue
    @AppStorage(Self.tabKey) private var selectedTab = 0

    /// The open tab, so the sidebar's Manage Tags… can open Settings on Tags.
    /// A new key: the old one stored indexes from the six-tab layout.
    static let tabKey = "settings.tab"
    static let tagsTab = 2

    public init() {}

    public var body: some View {
        TabView(selection: $selectedTab) {
            generalTab
                .tabItem { Label(L10n.text("General"), systemImage: "gearshape") }
                .tag(0)

            BrowsingSettingsTab()
                .tabItem { Label(L10n.text("Browsing"), systemImage: "folder") }
                .tag(1)

            ThemesSettingsTab()
                .tabItem { Label(L10n.text("Themes"), systemImage: "paintpalette") }
                .tag(5)

            TagsSettingsTab()
                .tabItem { Label(L10n.text("Tags"), systemImage: "tag") }
                .tag(Self.tagsTab)

            ShortcutsSettingsTab()
                .tabItem { Label(L10n.text("Shortcuts"), systemImage: "keyboard") }
                .tag(4)

            privacyTab
                .tabItem { Label(L10n.text("Privacy"), systemImage: "hand.raised") }
                .tag(3)
        }
        .frame(width: 600, height: 500)
        .padding(20)
    }

    private var generalTab: some View {
        Form {
            Section(L10n.text("Language")) {
                Picker(L10n.text("App Language:"), selection: $language) {
                    ForEach(AppLanguage.allCases, id: \.rawValue) { language in
                        Text(language.displayName).tag(language.rawValue)
                    }
                }
                .onChange(of: language) { oldVal, newVal in
                    guard oldVal != newVal else { return }
                    AppLocalization.updateProcessArguments()
                    // Let the picker finish updating before the modal question.
                    DispatchQueue.main.async { AppLocalization.confirmRelaunch() }
                }

                HStack {
                    Text(L10n.text("Restart Shark to apply the selected language."))
                        .font(.caption).foregroundColor(.secondary)
                    Spacer()
                    Button(L10n.text("Restart")) {
                        AppLocalization.relaunchApp()
                    }
                    .controlSize(.small)
                }
            }
            Section(L10n.text("Appearance")) {
                Picker(L10n.text("Appearance:"), selection: $settings.appAppearance) {
                    ForEach(AppAppearance.allCases) { appearance in
                        Text(appearance.displayName).tag(appearance.rawValue)
                    }
                }
                .onChange(of: settings.appAppearance) { _, _ in
                    settings.applyAppearance()
                }
                // A theme sets light or dark itself, so this only applies to the Shark (System) theme.
                .disabled(ThemeStore.shared.theme != nil)
                if let theme = ThemeStore.shared.theme {
                    Text(L10n.format("The %@ theme sets light or dark. Choose Shark (System) in Themes to use this setting.", theme.name))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Toggle(L10n.text("Enable Liquid Glass translucency and vibrancy"), isOn: $settings.liquidGlassTranslucency)
            }
            Section {
                Picker(L10n.text("New Windows Open With:"), selection: $settings.startupLocation) {
                    ForEach(DefaultStartupLocation.allCases) { loc in
                        Text(loc.displayName).tag(loc.rawValue)
                    }
                }
                Toggle(L10n.text("Show occasional tips in the status bar"), isOn: $settings.statusBarTipsEnabled)
            }

            Section(L10n.text("Default Folder App")) {
                DefaultFolderAppControls(allowsRestore: true)
            }

            Section(L10n.text("Updates")) {
                Toggle(L10n.text("Automatically check for updates"), isOn: $settings.automaticallyCheckForUpdates)
                    .onChange(of: settings.automaticallyCheckForUpdates) { _, enabled in UpdateChecker.setAutomaticChecks(enabled) }
                Text(L10n.text("Shark checks once a day and asks before installing anything. You can always use Shark › Check for Updates…"))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var privacyTab: some View {
        Form {
            Section(L10n.text("Full Disk Access")) {
                FullDiskAccessControls()
            }

            Section(L10n.text("Analytics & Crash Reporting")) {
                Toggle(L10n.text("Share anonymous usage statistics"), isOn: $settings.isAnalyticsEnabled)
                    .onChange(of: settings.isAnalyticsEnabled) { _, newValue in
                        TelemetryService.shared.setAnalyticsEnabled(newValue)
                    }
                Text(L10n.text("Helps us improve Shark by sharing anonymous feature usage data. File names, folder paths, and terminal commands are never collected."))
                    .font(.caption)
                    .foregroundColor(.secondary)

                Toggle(L10n.text("Send crash reports"), isOn: $settings.isCrashReportingEnabled)
                    .onChange(of: settings.isCrashReportingEnabled) { _, newValue in
                        TelemetryService.shared.setCrashReportingEnabled(newValue)
                    }
                Text(L10n.text("Automatically sends crash diagnostics to Firebase Crashlytics to help us diagnose and fix issues."))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// Everything about moving through folders: the folder view, sidebar, tabs and previews.
/// Optional mouse actions sit beside the feature they change; Help › Shark Help lists them all.
private struct BrowsingSettingsTab: View {
    @ObservedObject var settings = SharkSettings.shared
    @AppStorage("openImagesInShark") private var openImagesInShark = false
    @AppStorage(SidebarStyle.storageKey) private var sidebarStyle = SidebarStyle.places.rawValue
    @AppStorage(MouseSetting.marginDoubleClickUp.key) private var marginUp = true
    @AppStorage(MouseSetting.tabDoubleClickPin.key) private var tabPin = true
    @AppStorage(MouseSetting.sideButtons.key) private var sideButtons = true
    @AppStorage(MouseSetting.tabStripScroll.key) private var tabScroll = true
    @State private var confirmApplyToAll = false

    var body: some View {
        Form {
            Section(L10n.text("Folders")) {
                Picker(L10n.text("Default View Mode:"), selection: $settings.defaultViewMode) {
                    ForEach(DefaultViewModeSetting.allCases) { mode in
                        Text(mode.displayName).tag(mode.rawValue)
                    }
                }
                Button(L10n.text("Apply to All Folders…")) { confirmApplyToAll = true }
                Toggle(L10n.text("Show hidden files and dotfiles by default"), isOn: $settings.showHiddenFilesByDefault)
                Toggle(L10n.text("Double-click empty space to go up one level"), isOn: $marginUp)
                Toggle(L10n.text("Side buttons go back and forward (⌃ + side button switches tabs)"), isOn: $sideButtons)
                Toggle(L10n.text("Show a drop-down arrow beside hovered folders"), isOn: $settings.subfolderTipEnabled)
            }

            Section(L10n.text("Sidebar")) {
                Picker(L10n.text("Sidebar Style:"), selection: $sidebarStyle) {
                    ForEach(SidebarStyle.allCases) { style in
                        Text(style.displayName).tag(style.rawValue)
                    }
                }
                ForEach(PlaceSetting.allCases, id: \.self) { place in
                    Toggle(place.title, isOn: Binding(
                        get: { place.isShown },
                        set: { UserDefaults.standard.set($0, forKey: place.key) }))
                }
            }

            Section(L10n.text("Tabs")) {
                Toggle(L10n.text("Open new tabs at the far end of the strip"), isOn: $settings.openNewTabsAtEnd)
                Toggle(L10n.text("Confirm before closing a window with multiple tabs"), isOn: $settings.confirmBeforeClosingMultipleTabs)
                Toggle(L10n.text("Double-click a tab to pin or unpin it"), isOn: $tabPin)
                Toggle(L10n.text("Scroll over the tab strip to switch tabs"), isOn: $tabScroll)
            }

            Section(L10n.text("Previews")) {
                Toggle(L10n.text("Open images in Shark Photo Viewer on double-click"), isOn: $openImagesInShark)
                Toggle(L10n.text("Enable hover quick-previews for images, text, video, and audio"), isOn: $settings.hoverPreviewEnabled)
                if settings.hoverPreviewEnabled {
                    Toggle(L10n.text("Only preview while holding Shift"), isOn: $settings.hoverPreviewRequiresShift)
                    Toggle(L10n.text("Auto-play video and audio previews"), isOn: $settings.hoverPreviewAutoplay)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(L10n.text("Hover Delay:"))
                            Spacer()
                            Text("\(Int(settings.hoverPreviewDelayMs)) ms")
                                .foregroundColor(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $settings.hoverPreviewDelayMs, in: 150...1000, step: 50) {
                            Text(L10n.text("Hover Delay"))
                        } minimumValueLabel: {
                            Text(L10n.text("Fast")).font(.caption).foregroundColor(.secondary)
                        } maximumValueLabel: {
                            Text(L10n.text("Slow")).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
            Section(L10n.text("Archives")) {
                Picker(L10n.text("Double-clicking an archive:"), selection: $settings.archiveOpenAction) {
                    ForEach(ArchiveOpenAction.allCases) { Text($0.title).tag($0) }
                }
                Toggle(L10n.text("Show options when compressing"), isOn: $settings.askCompressionOptions)
                Text(L10n.text("Off: Compress makes a ZIP right away, like Finder."))
                    .font(.caption).foregroundStyle(.secondary)
            }

            Text(L10n.text("All mouse actions are listed in Help › Shark Help."))
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .formStyle(.grouped)
        .alert(L10n.text("Apply to All Folders?"), isPresented: $confirmApplyToAll) {
            Button(L10n.text("Apply to All Folders"), role: .destructive) { FolderViewStore.shared?.resetAll() }
            Button(L10n.text("Cancel"), role: .cancel) {}
        } message: {
            Text(L10n.text("This will apply your preferred view settings (view mode, sorting, icon size and grouping) to all folders and replace per-folder settings."))
        }
    }
}
