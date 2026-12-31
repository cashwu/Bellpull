import Observation

@MainActor
@Observable
final class OnboardingModel {
    enum Step: Int, CaseIterable {
        case welcome, accessibility, ready

        var previous: Step? { Self(rawValue: rawValue - 1) }
        var next: Step? { Self(rawValue: rawValue + 1) }
    }

    var step: Step = .welcome {
        didSet { movesForward = step.rawValue > oldValue.rawValue }
    }

    @ObservationIgnored private(set) var movesForward = true
    let shortcut: OnboardingShortcutSession

    init(shortcut: OnboardingShortcutSession) {
        self.shortcut = shortcut
    }
}
