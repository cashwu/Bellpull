import AppKit

/// Copy Text from QR Code, from its Actions row to what the QR codes hold on the pasteboard.
@MainActor
struct ClipboardQRCodeCopy {
    let pasteboard: NSPasteboard
    var read: (ClipboardItem) async throws -> [String] = ClipboardTextWorker.qrCodes(in:)
    let reportUnavailable: (ClipboardItem) -> Void
    let showMessage: (String, DialogTone) -> Void

    static func menuItem(
        for item: ClipboardItem, perform: @escaping @MainActor (ClipboardItem) -> Void
    ) -> PopoverMenuItem? {
        guard item.offersTextExtraction else { return nil }
        return PopoverMenuItem(
            title: String(localized: "Copy Text from QR Code"), systemImage: "qrcode.viewfinder"
        ) {
            perform(item)
        }
    }

    /// Cancels `previous`, which then neither copies nor says anything. The pasteboard is noted before
    /// this returns, so a copy made right after is never replaced.
    func start(_ item: ClipboardItem, replacing previous: Task<Void, Never>? = nil) -> Task<Void, Never> {
        previous?.cancel()
        let changeCount = pasteboard.changeCount
        return Task {
            do {
                try await copy(item, unlessChangedSince: changeCount)
            } catch {
                // A failure after the cancellation belongs to a read nobody is waiting for.
                guard !Task.isCancelled else { return }
                showMessage(String(localized: "Couldn’t read the QR code"), .danger)
            }
        }
    }

    private func copy(_ item: ClipboardItem, unlessChangedSince changeCount: Int) async throws {
        guard let path = item.imagePath ?? item.filePath else { return }
        // A stat on an unmounted or network volume can stall, so it stays off-main.
        let exists = await Task.detached { FileManager.default.fileExists(atPath: path) }.value
        try Task.checkCancellation()
        guard exists else { return reportUnavailable(item) }
        let codes = try await read(item)
        try Task.checkCancellation()
        guard !codes.isEmpty else {
            return showMessage(String(localized: "No QR code found"), .neutral)
        }
        guard pasteboard.changeCount == changeCount else {
            return showMessage(String(localized: "Clipboard changed, QR code not copied"), .neutral)
        }
        Paster.copyPlainText(codes.joined(separator: "\n"), to: pasteboard)
        showMessage(String(localized: "Copied text from \(codes.count) QR codes"), .success)
    }
}
