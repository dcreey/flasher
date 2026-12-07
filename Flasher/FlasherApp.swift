import SwiftUI

@main
struct FlasherApp: App {
    init() {
        #if DEBUG
        // UI tests (-UITestFreshInstall) start from an empty app: no progress, settings or recent words
        if CommandLine.arguments.contains("-UITestFreshInstall"), let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        #endif
        Self.skipWelcomeForExistingUsers()
        // Everything the first search and the first word page would otherwise build while the user waits is built now,
        // on several background threads at once. Each table is built once and shared, so a thread that needs one
        // another is building just waits for it.
        Task.detached(priority: .utility) {   // the search index
            DictionaryIndex.warmUp()
            _ = DictionaryIndex.nounsWithForm("casas")
        }
        Task.detached(priority: .utility) {   // verb forms, and the pronoun-attached verbs built from them
            _ = VerbForms.index; VerbForms.warmUp()
            _ = Clitics.resolvePhrase("me gusta")
        }
        Task.detached(priority: .utility) {   // what a word page reads
            _ = Extras.shared
            _ = SeedData.sentencesByWord["hablar"]; _ = WordLinks.linked("hablar con ella")
            _ = MoodTriggers.byKey; _ = PersonNouns.feminine; _ = PersonNouns.masculine
            if let verb = Lexicon.shared.wordsByID["hablar"] {
                _ = RelatedForms.find(for: verb); _ = PhraseVerb.find(for: verb); _ = DiminutiveResolver.resolve("casa")
            }
        }
    }

    /// The welcome walkthrough is for new installs only. An update over an install that already saved anything
    /// (progress, settings, recent words) counts as seen, so it never appears after updating.
    private static func skipWelcomeForExistingUsers() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: AppSettings.welcomeSeenKey) == nil else { return }
        let saved = Bundle.main.bundleIdentifier.flatMap { defaults.persistentDomain(forName: $0) } ?? [:]
        if !saved.isEmpty { defaults.set(true, forKey: AppSettings.welcomeSeenKey) }
    }

    @AppStorage(AppSettings.appearanceKey) private var appearance = AppSettings.Appearance.system.rawValue
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(ProgressStore.shared)
                .preferredColorScheme(AppSettings.Appearance(rawValue: appearance)?.colorScheme)
                // Swiping down on any list or page puts the keyboard away, the way iOS does natively
                .scrollDismissesKeyboard(.interactively)
                .overlay(alignment: .bottomTrailing) { KeyboardDismissButton() }
        }
        .onChange(of: scenePhase) { _, phase in
            // Leaving the app closes the keyboard, so it isn't stuck open (with no Done button) on return
            if phase != .active { dismissKeyboard() }
        }
    }
}

func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// A small button on the top edge of the keyboard whenever it's open. The toolbar Done button can vanish after
/// switching apps (a SwiftUI bug), so this one follows the keyboard's own show and hide notifications instead.
/// It covers every screen: don't add a `ToolbarItemGroup(placement: .keyboard)` Done bar to any view.
private struct KeyboardDismissButton: View {
    @State private var keyboardTop: CGFloat?

    var body: some View {
        GeometryReader { proxy in
            if let keyboardTop {
                Button(action: dismissKeyboard) {
                    Image(systemName: "keyboard.chevron.compact.down")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 36)
                        .background(.regularMaterial, in: Capsule())
                        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide keyboard")
                .position(x: proxy.size.width - 36, y: keyboardTop - proxy.frame(in: .global).minY - 26)
            }
        }
        .ignoresSafeArea(.keyboard)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let screen = UIScreen.main.bounds.height
            keyboardTop = frame.minY < screen - 1 ? frame.minY : nil
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardTop = nil }
    }
}

