import Foundation

/// The files of a chat's earlier questions, and which of them a new question can take along.
struct EarlierAttachments: Equatable, Sendable {
    /// What the model being asked takes; a file it cannot take is named to it instead of sent.
    struct Limits: Equatable, Sendable {
        let images: Bool
        let documents: Bool
        /// On-device: a text file gets only what the chat's own text left of the route's budget.
        let sharesTextBudget: Bool

        static let everything = Limits(images: true, documents: true, sharesTextBudget: false)

        func takes(_ kind: AIAttachmentPolicy.Kind) -> Bool {
            switch kind {
            case .image: images
            case .pdf: documents
            case .text: true
            }
        }
    }

    /// One question's files, split into what goes out and what does not.
    struct Turn: Equatable, Sendable {
        fileprivate(set) var images: [AIImage] = []
        fileprivate(set) var documents: [AIDocument] = []
        /// Read by the model, never shown: without it an answer would guess at a file it cannot see.
        fileprivate(set) var note: String?

        fileprivate init() {}

        /// The question being asked: its files go out up to `AIAttachmentBudget`, if the model takes them.
        init(asking question: AIMessage, limits: Limits) {
            let readable = question.documents.filter { limits.documents || !$0.isPDF }
            let kept = AIAttachmentBudget.bounded(limits.images ? question.images : [], readable)
            images = kept.images
            documents = kept.documents
            let unreadable = question.documents.filter { !limits.documents && $0.isPDF }
            note = Self.note(
                missingImages: question.images.count - images.count,
                documents: unreadable + readable.dropFirst(documents.count))
        }

        fileprivate static func note(missingImages: Int, documents: [AIDocument]) -> String? {
            var names = documents.map { AIAttachmentPolicy.sanitized(name: $0.name) }
            if missingImages > 0 {
                names.insert(missingImages == 1 ? "1 image" : "\(missingImages) images", at: 0)
            }
            guard !names.isEmpty else { return nil }
            return "[Attachments not included with this request: \(names.joined(separator: ", "))]"
        }

        /// The question as it goes out, spelled the same whether it is being asked or sent again.
        func message(for question: AIMessage) -> AIMessage {
            let text = AIAttachmentPolicy.prompt(text: question.text, documents: documents)
            return AIMessage(
                role: question.role,
                text: [text, note ?? ""].filter { !$0.isEmpty }.joined(separator: "\n\n"),
                images: images,
                documents: documents.filter(\.isPDF))
        }
    }

    /// What the context card says about them.
    struct Summary: Equatable, Sendable {
        let sent: Int
        /// Everything the chat holds, so a file that stays behind shows as the difference.
        let total: Int
        let bytes: Int

        /// Nil when there is nothing to say, so the card leaves its row out.
        var label: String? {
            guard total > 0 else { return nil }
            let share = sent == total ? sent.formatted() : String(localized: "\(sent) of \(total)")
            return sent == 0 ? share : "\(share) · \(bytes.formatted(.byteCount(style: .file)))"
        }
    }

    /// In the order they were given, newest first.
    let turns: [Turn]

    /// `newest` brings the files that go out whatever happens; earlier ones share what they leave.
    /// One that does not fit is passed over, since a smaller one further back may still.
    init(of messages: [AIMessage], beside newest: Turn, spareTextBytes: Int, limits: Limits) {
        var count = AIAttachmentBudget.maxCount - newest.images.count - newest.documents.count
        var bytes = AIAttachmentBudget.maxBytes
        bytes -= newest.images.reduce(0) { $0 + $1.data.count }
        bytes -= newest.documents.reduce(0) { $0 + $1.data.count }
        var textBytes = AIAttachmentBudget.maxEarlierTextBytes
        if limits.sharesTextBudget {
            textBytes = spareTextBytes - (newest.note.map(Self.byteCount(ofNote:)) ?? 0)
        }

        func takes(_ data: Data) -> Bool {
            guard count > 0, data.count <= bytes else { return false }
            count -= 1
            bytes -= data.count
            return true
        }

        turns = messages.map { message in
            var turn = Turn()
            var missingImages = 0
            var missingDocuments: [AIDocument] = []
            for image in message.images {
                if limits.images, takes(image.data) {
                    turn.images.append(image)
                } else {
                    missingImages += 1
                }
            }
            for document in message.documents {
                let fits = document.isPDF ? limits.documents : document.data.count <= textBytes
                if fits, takes(document.data) {
                    if !document.isPDF { textBytes -= document.data.count }
                    turn.documents.append(document)
                } else {
                    missingDocuments.append(document)
                }
            }
            let note = Turn.note(missingImages: missingImages, documents: missingDocuments)
            // On-device a long chat's notes could fill the window by themselves.
            if let note, limits.sharesTextBudget {
                let bytes = Self.byteCount(ofNote: note)
                guard bytes <= textBytes else { return turn }
                textBytes -= bytes
            }
            turn.note = note
            return turn
        }
    }

    /// With the blank line that sets it off from the question.
    private static func byteCount(ofNote note: String) -> Int { note.utf8.count + 2 }

    var count: Int { turns.reduce(0) { $0 + $1.images.count + $1.documents.count } }

    var byteCount: Int {
        turns.reduce(0) { total, turn in
            total + turn.images.reduce(0) { $0 + $1.data.count }
                + turn.documents.reduce(0) { $0 + $1.data.count }
        }
    }
}

extension EarlierAttachments.Limits {
    init(_ capabilities: AIModelCapabilities, isOnDevice: Bool) {
        self.init(
            images: capabilities.images, documents: capabilities.documents,
            sharesTextBudget: isOnDevice)
    }

    /// OpenCode names what a model takes only once its catalog is read; until then images go out,
    /// since telling the model one is missing would be a guess.
    init(openCodeModel id: String, in models: [InstalledAIModel]) {
        self.init(
            images: models.first { $0.id == id }?.acceptsImages ?? true, documents: false,
            sharesTextBudget: false)
    }
}

extension AIDocument {
    fileprivate var isPDF: Bool { mimeType == AIAttachmentPolicy.pdfMIMEType }
}
