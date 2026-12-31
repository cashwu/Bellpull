import SwiftUI

/// The inline argument strip, as a `PaletteHeaderAccessory` the palette renders without reading.
@MainActor
enum RaycastExtensionArgumentsAccessory {
    /// Nil when the row declares no arguments, which is every row but an extension command's.
    static func make(
        entry: AppEntry?,
        coordinator: RaycastExtensionCoordinator,
        vm: PaletteState,
        focus: FocusState<String?>.Binding,
        metrics: InterfaceMetrics,
        onSubmit: @escaping () -> Void
    ) -> PaletteHeaderAccessory? {
        guard let entry, let arguments = coordinator.commandArguments(for: entry) else { return nil }

        let icon = entry.iconSource
        let values = { (name: String) -> Binding<String> in
            let key = PaletteState.argumentKey(entry.id, name)
            return Binding(
                get: { vm.commandArguments[key] ?? "" }, set: { vm.commandArguments[key] = $0 })
        }
        return PaletteHeaderAccessory(
            width: RaycastCommandArgumentsRow.totalWidth(for: arguments, metrics: metrics),
            fieldNames: arguments.map(\.name),
            firstIncompleteField: arguments.first {
                $0.required && values($0.name).wrappedValue.isEmpty
            }?.name,
            view: AnyView(
                RaycastCommandArgumentsRow(
                    arguments: arguments, icon: icon, value: values, focused: focus,
                    onSubmit: onSubmit)))
    }
}
