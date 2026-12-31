import Testing

@testable import Bellpull

@MainActor
@Suite("Onboarding steps")
struct OnboardingStepTests {
    private typealias Step = OnboardingModel.Step

    @Test func goingForwardVisitsEveryPageOnce() {
        var visited: [Step] = [.welcome]
        while let next = visited.last?.next, visited.count < 10 { visited.append(next) }
        #expect(visited == [.welcome, .accessibility, .ready])
    }

    @Test func goingBackRetracesThePages() {
        #expect(Step.ready.previous == .accessibility)
        #expect(Step.accessibility.previous == .welcome)
        #expect(Step.welcome.previous == nil)
    }

    @Test func theProgressDotsMatchTheVisitedPages() {
        #expect(Step.allCases == [.welcome, .accessibility, .ready])
    }
}
