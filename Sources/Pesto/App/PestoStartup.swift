import Foundation
import Darwin

enum PestoStartup {
    // The pinned framework reads Chromium flags from NSProcessInfo at ChromeMain.
    // Supply them before creating NSApplication, including launches from Finder.
    static let disabled = [
        "OnDeviceAiDefaultEnabled", "OnDeviceModelWarmDrivers", "OnDeviceModelFetchPerformanceClassEveryStartup",
        "OnDeviceModelBackgroundDownload", "OnDeviceModelCpuBackend", "OnDeviceModelValidation",
        "OnDeviceModelUsageTracking", "OnDeviceCategoryClassifier", "OnDeviceWebSpeech", "OnDeviceSpeechRecognition",
        "OnDeviceWebSpeechGeminiNano", "OnDeviceWebSpeechPolisherModel", "OnDeviceWebSpeechSmallExpertModel",
        "AIHub", "AIDecisionModelAPI", "AIDecisionModelAPIForWorkers", "AIEmbeddingsAPI", "AIEmbeddingsAPIForWorkers",
        "AutofillAiServerModel", "AutofillAiUsePrivateAi", "WebNN", "WebNNCoreML",
        "OptimizationGuide", "OptimizationGuidePredictionModels", "OptimizationGuideProactivePersonalizedHintsFetching",
        "OptimizationGuideModelDownloading", "OptimizationGuideOnDeviceModel",
        "OptimizationGuideManifestBroker", "OptimizationGuideModelExecution",
        "OptimizationGuideFetching", "OptimizationTargetPrediction",
        "OnDeviceModelConversationBackend", "AIApiFoundationalModel",
        "AIPromptAPI", "AIPromptAPIForWorkers", "AIPromptAPIMultimodalInput",
        "AIWriterAPI", "AIWriterAPIForWorkers", "AIRewriterAPI", "AIRewriterAPIForWorkers",
        "AISummarizationAPI", "AISummarizationAPIForWorkers", "AIProofreaderAPI", "AIProofreadingAPI",
        "TranslationAPI", "TranslationAPIForWorkers", "LanguageDetectionAPI", "LanguageDetectionAPIForWorkers",
        "AutofillAi", "AutofillAiWithDataSchema", "Compose", "HistoryEmbeddings", "HistoryEmbeddingsAnswers",
        "Glic", "LensOverlay", "TabOrganization", "TabOrganizationModelExecution",
        "WebMachineLearningNeuralNetwork", "Translate",
        // Google Search's AI Mode, which also asks Google at each launch whether it may be offered, and Gemini's Skills.
        "AiMode", "AimEnabled", "AimServerEligibilityEnabled", "AimServerRequestOnStartupEnabled",
        "AimServerRequestOnIdentityChangeEnabled", "GoogleSearchAiModeWorkspace", "EnableSearchAIModeSigninPromo",
        "ContextualTasks", "Actor", "Skills", "SkillsEnabled", "SkillsServiceApi", "SkillsDialog",
        // A connection to the search engine with each page opened, before anything is searched (bug-2313).
        "PreconnectToSearch", "SearchEnginePreconnect2"
    ]

    /// Chromium's own add-on parts, which hold Widevine and much Pesto leaves out. Off, unless Widevine is there to load
    /// (ProtectedMedia): then Chromium looks through its data folder for them, and asks for new ones at an address on this
    /// Mac where nothing answers. Pesto gets Widevine itself.
    static let componentsOff = "--disable-component-update"
    static let componentsFromDisk = "--component-updater=url-source=http://127.0.0.1:9/"

    /// At each launch Chromium asked Google which accounts are signed in there, for a browser sign-in Pesto doesn't have
    /// (bug-2312). It asks this Mac instead, where nothing answers. Google's own sign-in page is a website and still opens.
    static let accountsNowhere = "--gaia-url=http://127.0.0.1:9"

    static func launchArguments(_ args: [String], protectedMedia: Bool = false) -> [String] {
        let flag = "--disable-features=" + disabled.joined(separator: ",")
        // Chromium's OnDeviceModelPerformanceClass::kGpuBlocked (8) skips its
        // otherwise delayed hardware probe even on the first run of a new profile.
        // Do not inject --disable-background-networking. It also prevents
        // Chromium from checking for extension updates. Honor explicit opt-outs.
        let options = [flag, "--optimization-guide-performance-class=8",
                       "--disable-optimization-guide-model-downloads-for-benchmarking",
                       protectedMedia ? componentsFromDisk : componentsOff,
                       "--disable-breakpad", "--disable-software-updater", "--disable-sync",
                       "--disable-domain-reliability", "--no-pings", "--disable-translate", accountsNowhere]
        let overrides = ["--enable-features=", "--enable-blink-features=", "--disable-features=",
                         "--optimization-guide-performance-class=", "--component-updater=", "--gaia-url="]
        return args.filter { arg in
            !options.contains(arg) && arg != componentsOff && !overrides.contains(where: { arg.hasPrefix($0) })
        } + options
    }

    /// The program to start again. The first argument is only a name when a shell or a launcher found Pesto through PATH, or
    /// chose the name itself, and execv needs a path.
    static func executable(bundled: String?, argument: String) -> String { bundled ?? argument }

    static func configure(protectedMedia: Bool) {
        let args = CommandLine.arguments
        let launch = launchArguments(args, protectedMedia: protectedMedia)
        guard args != launch else { return }
        var argv = launch.map { strdup($0) } + [nil]
        execv(executable(bundled: Bundle.main.executablePath, argument: args[0]), &argv)
        fatalError("Pesto could not apply its startup settings.")
    }
}
