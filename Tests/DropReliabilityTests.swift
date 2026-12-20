import XCTest
import AppKit
import PDFKit
import UniformTypeIdentifiers
import Darwin

final class DropReliabilityTests: XCTestCase {
    private var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchiDropRegression-\(UUID())")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: folder) }
    private func provider(_ url: URL) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier, visibility: .all) { completion in
            completion(Data(url.absoluteString.utf8), nil); return nil
        }
        return provider
    }
    @MainActor private func finish(_ store: ShelfStore) async throws {
        let deadline = Date().addingTimeInterval(5)
        while store.isImporting && Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertFalse(store.isImporting)
    }
    func testDataOnlyFileURLProvidersPreserveMultipleFilesFoldersAndEscapedNames() async throws {
        var sources: [URL] = []
        for name in ["one #1.txt", "हिंदी file.txt", "three.txt"] {
            let url = folder.appendingPathComponent(name); try Data(name.utf8).write(to: url); sources.append(url)
        }
        let directory = folder.appendingPathComponent("a folder", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true); sources.append(directory)
        let result = await DropImporter(root: folder.appendingPathComponent("imports")).resolve(providers: sources.map { ProviderBox(provider($0)) })
        XCTAssertTrue(result.errors.isEmpty, result.errors.joined())
        XCTAssertEqual(result.urls.map(\.path), sources.map(\.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("imports").path))
    }
    @MainActor
    func testNativeAndProviderHandlersShareOneSessionAndSubsequentDropsWork() async throws {
        let first = folder.appendingPathComponent("first.txt"), second = folder.appendingPathComponent("second.txt")
        try Data("one".utf8).write(to: first); try Data("two".utf8).write(to: second)
        let store = ShelfStore(persistence: MemoryShelfPersistence()); defer { store.shutdown() }
        let pasteboard = NSPasteboard.withUniqueName(); defer { pasteboard.releaseGlobally() }
        pasteboard.writeObjects([first as NSURL])
        store.setDropTargeted(true)
        XCTAssertTrue(store.acceptDrop([provider(first)]))
        store.systemDragChanged(true) // Must not replace a session already claimed by SwiftUI.
        XCTAssertTrue(store.acceptPasteboard(pasteboard))
        try await finish(store)
        XCTAssertEqual(store.files.count, 1); XCTAssertEqual(store.gulpToken, 1)
        store.systemDragChanged(false); store.setDropTargeted(true)
        XCTAssertTrue(store.acceptDrop([provider(second)])); try await finish(store)
        XCTAssertEqual(store.files.count, 2); XCTAssertEqual(store.gulpToken, 2)
    }
    @MainActor
    func testMissingDropKeepsItsErrorAndDoesNotProduceBlankTryAgainState() async throws {
        let store = ShelfStore(persistence: MemoryShelfPersistence()); defer { store.shutdown() }
        store.setDropTargeted(true)
        XCTAssertTrue(store.acceptDrop([provider(folder.appendingPathComponent("missing.pdf"))]))
        try await finish(store)
        XCTAssertTrue(store.files.isEmpty); XCTAssertTrue(store.hasError)
        XCTAssertNotNil(store.message); XCTAssertFalse(store.message?.isEmpty ?? true)
    }
    @MainActor
    func testPersistenceFailureDoesNotTurnSuccessfulDropIntoFailure() async throws {
        final class FailingPersistence: ShelfPersistence {
            func read() throws -> [ShelfBookmark] { [] }
            func write(_ records: [ShelfBookmark]) throws { throw CocoaError(.fileWriteNoPermission) }
        }
        let source = folder.appendingPathComponent("kept.txt"); try Data("safe".utf8).write(to: source)
        let store = ShelfStore(persistence: FailingPersistence()); defer { store.shutdown() }
        store.setDropTargeted(true); XCTAssertTrue(store.acceptDrop([provider(source)])); try await finish(store)
        XCTAssertEqual(store.files.count, 1); XCTAssertFalse(store.hasError); XCTAssertNil(store.message)
        XCTAssertNotNil(store.retentionWarning); XCTAssertEqual(try String(contentsOf: source), "safe")
    }
    @MainActor
    func testNewDropClearsThePreviousActionFailure() async throws {
        let broken = folder.appendingPathComponent("broken.pdf"), source = folder.appendingPathComponent("good.txt")
        try Data("broken PDF".utf8).write(to: broken); try Data("good".utf8).write(to: source)
        let store = ShelfStore(persistence: MemoryShelfPersistence()); defer { store.shutdown() }
        store.add([broken]); let actions = ActionCoordinator()
        do { _ = try await actions.execute(NativeFileAction(operation: .compressPDF(.balanced)), item: try XCTUnwrap(store.files.first), store: store); XCTFail("Bad PDF must fail") } catch { }
        XCTAssertEqual(actions.job?.phase, .failure)
        store.setDropTargeted(true); XCTAssertTrue(store.acceptDrop([provider(source)]))
        XCTAssertNil(actions.job); try await finish(store)
        XCTAssertFalse(store.hasError); XCTAssertEqual(store.files.count, 2)
    }
    func testPlaceholderFlagIsNotConfusedWithAnEmptyLocalFileOrPDFPassword() throws {
        XCTAssertTrue(FileAvailability.isDataless(UInt32(SF_DATALESS)))
        XCTAssertFalse(FileAvailability.isDataless(0))
        let source = folder.appendingPathComponent("empty.pdf"); try Data().write(to: source)
        XCTAssertFalse(FileAvailability.needsDownload(source)); XCTAssertNoThrow(try FileAvailability.requireLocal(source))
        XCTAssertThrowsError(try PDFSource.open(source)) { XCTAssertEqual($0.localizedDescription, String(localized: "PDF unreadable")) }
    }
    func testRealEncryptedPDFHasADifferentErrorFromUnreadableInput() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let document = try XCTUnwrap(PDFDocument(url: root.appendingPathComponent("Fixtures/optimized.pdf")))
        let encrypted = folder.appendingPathComponent("locked.pdf")
        XCTAssertTrue(document.write(to: encrypted, withOptions: [.userPasswordOption: "test-password", .ownerPasswordOption: "test-owner"]))
        XCTAssertThrowsError(try PDFSource.open(encrypted)) { XCTAssertEqual($0.localizedDescription, String(localized: "PDF needs a password")) }
    }
    func testInvalidFileURLDataCannotMasqueradeAsAttachment() async {
        let item = NSItemProvider()
        item.registerDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier, visibility: .all) { completion in
            completion(Data("https://example.com/not-a-file".utf8), nil); return nil
        }
        let result = await DropImporter(root: folder).resolve(providers: [ProviderBox(item)])
        XCTAssertTrue(result.urls.isEmpty); XCTAssertEqual(result.errors.count, 1)
    }
}
