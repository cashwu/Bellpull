import Foundation
import Testing

@testable import Bellpull

/// R8: which links are Raycast's, what they open, and what a person is asked before one runs.
struct RaycastExtensionLinkTests {
    private func link(_ text: String) throws -> RaycastExtensionDeepLink {
        let route = RaycastExtensionDeepLink.route(url: try #require(URL(string: text)))
        guard case .command(let link) = route else { throw CocoaError(.formatting) }
        return link
    }

    @Test(
        "the extension links are taken, and Bellpull's own are left alone",
        arguments: [
            ("raycast://extensions/a/hello/greet", true),
            ("com.raycast:/extensions/a/hello/greet", true),
            ("bellpull://extensions/hello/greet", true),
            ("bellpull://command/clipboard-history", false),
            ("bellpull://extension-command/hello/greet", false),
            ("tinycast://extensions/hello/greet", false),
            ("https://raycast.com/a/hello", false)
        ])
    func claimed(_ text: String, _ isTaken: Bool) throws {
        let url = try #require(URL(string: text))
        #expect(RaycastExtensionDeepLink.isExtensionLink(url, appScheme: "bellpull") == isTaken)
    }

    @Test("E16: a command from outside asks first")
    func asks() throws {
        let action = HotKeyAction.raycastCommand(entryID: "raycast-extension:hello/greet")
        let input = try link("raycast://extensions/a/hello/greet").consentInput
        #expect(input.isEmpty)
        #expect(DeepLinkConsentPolicy.requiresConsent(action, input: input))
    }

    @Test(
        "always allowing one link allows no other input",
        arguments: [
            "?arguments=%7B%22city%22%3A%22Taipei%22%7D", "?fallbackText=hello", "?launchType=background",
            "?context=%7B%22id%22%3A1%7D"
        ])
    func grantsAreExact(_ query: String) throws {
        let entryID = "raycast-extension:hello/greet"
        let plain = try link("raycast://extensions/a/hello/greet").consentInput
        let filled = try link("raycast://extensions/a/hello/greet" + query).consentInput
        #expect(!filled.isEmpty)
        #expect(
            DeepLinkConsentPolicy.key(entryID: entryID, input: filled)
                != DeepLinkConsentPolicy.key(entryID: entryID, input: plain))
    }

    @Test("E18: a store link names the listing and runs nothing")
    func storeLink() throws {
        let url = try #require(URL(string: "raycast://extensions/a/hello?source=webstore"))
        #expect(
            RaycastExtensionDeepLink.route(url: url) == .storeInstall(.init(handle: "a", name: "hello")))
    }

    @Test(
        "a copied link opens the command it came from",
        arguments: ["raycast-extension:hello/greet", "raycast-extension:@me/hello/greet"])
    @MainActor
    func copiedLink(_ entryID: String) throws {
        let ref = try #require(RaycastExtensionCommandRef(entryID: entryID))
        let url = try #require(
            RaycastExtensionCoordinator.deepLink(forEntryID: entryID, arguments: ["q": "a&b=c"]))
        let link = try link(url.absoluteString)
        #expect(link.matches(manifestName: ref.extensionName))
        #expect(link.commandName == ref.commandName)
        #expect(link.arguments == ["q": "a&b=c"])
    }
}
