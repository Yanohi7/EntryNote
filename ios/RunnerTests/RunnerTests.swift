import UniformTypeIdentifiers
import XCTest

class RunnerTests: XCTestCase {

  func testEntryNoteFilesAreRegisteredWithTheHostApp() throws {
    let documents = try XCTUnwrap(
      Bundle.main.object(forInfoDictionaryKey: "CFBundleDocumentTypes") as? [[String: Any]]
    )
    XCTAssertTrue(documents.contains { document in
      (document["LSItemContentTypes"] as? [String])?.contains("app.entrynote.entry") == true
    })

    let entryNote = try XCTUnwrap(UTType(filenameExtension: "entrynote"))
    XCTAssertEqual(entryNote.identifier, "app.entrynote.entry")
    XCTAssertTrue(entryNote.conforms(to: .data))
  }

}
