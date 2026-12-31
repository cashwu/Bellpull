import SwiftUI

enum OnboardingSetupPages {
    struct Pasting: View {
        let access: Permissions.AppControlAccess
        let compact: Bool

        var body: some View {
            VStack(spacing: compact ? Theme.Spacing.xl : Theme.Spacing.xxl) {
                Icon(symbol: "accessibility", compact: compact)
                Header(title: "Paste in Active App") {
                    Text("Allow Tinycast to paste clipboard items and insert snippets in other apps.")
                        .foregroundStyle(.secondary)
                }
                VStack(spacing: Theme.Spacing.lg) {
                    let name = Text(PrivacySettings.current.appControl).fontWeight(.medium)
                    let status = Label {
                        Text(access.title)
                    } icon: {
                        Image(systemName: access == .granted ? "checkmark.circle.fill" : "circle.dashed")
                    }
                    .foregroundStyle(access == .granted ? Theme.Colors.success : .secondary)

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Theme.Spacing.md) {
                            name
                            Text(verbatim: "·").accessibilityHidden(true)
                            status
                        }
                        VStack(spacing: Theme.Spacing.xs) {
                            name
                            status
                        }
                    }
                    .font(.callout)
                    .padding(.horizontal, Theme.Spacing.xl)
                    .padding(.vertical, Theme.Spacing.sm)
                    .background(Theme.Colors.cardFill, in: Capsule())
                    .accessibilityElement(children: .combine)
                    if access == .limited {
                        Text("Tinycast can control only the apps you choose.")
                            .font(.callout).foregroundStyle(.secondary)
                    } else if access == .notGranted {
                        Text("Optional — you can grant access later in Settings › Permissions.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: Theme.Onboarding.setupWidth)
        }
    }

    struct Header<Subtitle: View>: View {
        let title: LocalizedStringKey
        @ViewBuilder let subtitle: Subtitle

        var body: some View {
            VStack(spacing: Theme.Spacing.xl) {
                Text(title)
                    .font(.system(size: Theme.Onboarding.stepTitleSize, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                subtitle.font(.title3)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private struct Icon: View {
        let symbol: String
        let compact: Bool

        var body: some View {
            let diameter = Theme.Onboarding.setupIconSize * (compact ? 0.6 : 1)
            Image(systemName: symbol)
                .font(.system(size: diameter * 0.5, weight: .semibold))
                .foregroundStyle(Theme.Onboarding.emblemInk)
                .frame(width: diameter, height: diameter)
                .background(Theme.Onboarding.featureIconFill, in: Circle())
                .accessibilityHidden(true)
        }
    }
}
