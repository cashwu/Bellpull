import Testing
import UniformTypeIdentifiers

@testable import Bellpull

#if !SWIFT_PACKAGE
    extension BackupSuite {
        @MainActor
        @Suite("File types")
        struct BackupFileTypeTests {
            @Test("E13") func importAlsoTakesTheOldFiles() {
                #expect(UTType.bellpullBackup.preferredFilenameExtension == "bellpull")
                #expect(BackupActions.importedTypes.contains(.bellpullBackup))
                #expect(
                    BackupActions.importedTypes.contains {
                        $0.tags[.filenameExtension]?.contains("tinycast") == true
                    })
            }
        }
    }
#endif
