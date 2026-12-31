/// The stores behind the Launcher Learning category, so a suite can back up its own.
@MainActor
protocol LearningStores {
    var launcherRanking: LauncherRankingStore { get }
    var frequentEmoji: FrequentEmojiStore { get }
    var calcHistory: CalculatorHistoryStore { get }
    var menuItemRanking: LauncherRankingStore { get }
}

extension AppCore: LearningStores {}
