import Store
import XCTest

@testable import Penchant

/// Sign-out and erase remove the sign-in's folder whole (`EraseTable.DeviceItem.sealedDeviceFiles`). A file is
/// covered only if it sits directly in that folder and stops writing once the journal closes, so a late write never
/// makes the folder again.
@MainActor final class DeviceFilesTests: XCTestCase {
    func testEverySealedDeviceFileSitsInTheFolderSignOutAndEraseRemove() throws {
        let files = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: files) }
        let dir = DeviceFileName.directory(in: files, uid: "u")
        let sealer = try Sealer(key: Data(repeating: 7, count: 32))
        let journal = JournalModel(
            source: PreviewSource(uid: "u", store: PreviewStore(sealer: sealer, start: Date()), deviceFiles: dir))

        for name in DeviceFileName.allCases {
            let file = try XCTUnwrap(journal.deviceFile(name))
            XCTAssertEqual(file.url.deletingLastPathComponent().standardizedFileURL, dir.standardizedFileURL, name.rawValue)
            file.write(Data("x".utf8))
            XCTAssertEqual(file.read(), Data("x".utf8), name.rawValue)
        }
        let held = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertTrue(Set(DeviceFileName.allCases.map(\.rawValue)).isSubset(of: held))
        XCTAssertTrue(EraseTable.DeviceItem.sealedDeviceFiles.removedBySignOut)

        // A file taken before the close, as a report run holds one across its awaits.
        let late = try XCTUnwrap(journal.deviceFile(.insightsReport))
        journal.close()
        try FileManager.default.removeItem(at: dir)
        for name in DeviceFileName.allCases { journal.deviceFile(name)?.write(Data("y".utf8)) }
        late.write(Data("y".utf8))
        XCTAssertFalse(FileManager.default.fileExists(atPath: dir.path))
    }

    func testTheNamesTheStoreKnowsAreTheJournalsNames() {
        XCTAssertEqual(LettersFile.file, DeviceFileName.letters.rawValue)
        XCTAssertEqual(DiagLogFile.name, DeviceFileName.diagEvents.rawValue)
    }
}
