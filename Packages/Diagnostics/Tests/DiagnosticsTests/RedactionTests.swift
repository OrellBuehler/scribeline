import Foundation
import Testing

@testable import Diagnostics

struct RedactionTests {
  @Test(arguments: [
    ("copy /private/var/mobile/Containers/Data/Küche Müller.pdf", "copy <file>.pdf"),
    ("copy /var/mobile/Haus (Müller).pdf", "copy <file>.pdf"),
    ("cannot read /var/mobile/x/a.pdf (errno 2), then retrying", "cannot read <file>.pdf (errno 2), then retrying"),
    ("see /var/log/x. Code=102 reason=1", "see <file>. Code=102 reason=1"),
    ("in <iCloud.ch.orellbuehler.scribeline>", "in <iCloud.ch.orellbuehler.scribeline>"),
    ("copy /var/mobile/Dr. Müller Küche.pdf", "copy <file>.pdf"),
    ("copy /var/mobile/Bad, Müller = neu.pdf", "copy <file>.pdf"),
    ("open PickedModel/Haus Müller.usdz", "open <file>.usdz"),
    ("no model in haus-müller.OBJ", "no model in <file>.OBJ"),
    (#"No file "Küche Müller.pdf" here"#, #"No file "<file>.pdf" here"#),
    ("No file 'Küche Müller.pdf' here", "No file '<file>.pdf' here"),
    ("Der Ordner ‚Küche Müller‘ fehlt", "Der Ordner ‘…’ fehlt"),
    (
      #"Error UserInfo={NSFilePath=/var/mobile/Containers/Haus am See.usdz, NSURL=file:///var/mobile/Haus%20am%20See.usdz}"#,
      "Error UserInfo={NSFilePath=<file>.usdz, NSURL=<file>.usdz}"
    ),
    ("open /Users/someone/Library: not found", "open <file>: not found"),
    ("The file “Küche.pdf” couldn’t be opened.", "The file “…” couldn’t be opened."),
    ("Die Datei „Küche.pdf“ konnte nicht geöffnet werden.", "Die Datei “…” konnte nicht geöffnet werden."),
    ("Le fichier «Küche.pdf» manque", "Le fichier «…» manque"),
    ("got https://www.shop.ch/oak-floor?id=12&user=me (404)", "got https://www.shop.ch/… (404)"),
    ("got https://me:secret@shop.ch:8080/a", "got https://shop.ch:8080/…"),
    ("got https://shop.ch/p/a,geheim)mehr", "got https://shop.ch/…"),
    ("got https://shop.ch/a'Müller/geheim now", "got https://shop.ch/… now"),
    ("got www.shop.ch/list/123", "got www.shop.ch/…"),
    ("Scribeline/ICloud.swift:154 failed", "Scribeline/ICloud.swift:154 failed"),
    ("sent to some.one@example.com", "sent to <email>"),
    ("owner _0123456789abcdef0123456789abcdef", "owner <user>"),
    (
      #"SQLite error 19: UNIQUE constraint failed: rooms.id - while executing `INSERT INTO "rooms" ("id") VALUES (?)`"#,
      #"SQLite error 19: UNIQUE constraint failed: rooms.id - while executing `INSERT INTO "rooms" ("id") VALUES (?)`"#
    ),
    ("3/4 of the scan, 2 walls / 1 door", "3/4 of the scan, 2 walls / 1 door"),
  ])
  func hidesWhatIsPrivate(_ text: String, _ expected: String) {
    #expect(text.redacted == expected)
  }

  @Test(arguments: ["a", "a/", "/var/a ", "a@", "“", "\"", "https://a", "a.", "' a"])
  func staysFastWithLongText(_ part: String) {
    let text = String(repeating: part, count: 100_000 / part.count)
    let time = ContinuousClock().measure { #expect(text.redacted.count <= 4000) }
    #expect(time < .seconds(1))
  }
}

struct ErrorDescriptionTests {
  private enum ScanError: Error { case noWalls }

  @Test func namesSwiftErrors() {
    #expect(describe(ScanError.noWalls).hasSuffix("ScanError noWalls"))
  }

  @Test func showsCodeReasonAndCause() {
    let cause = NSError(domain: "AVFoundationErrorDomain", code: -11852, userInfo: [NSLocalizedDescriptionKey: "No access"])
    let error = NSError(
      domain: "RoomCaptureErrorDomain", code: 3,
      userInfo: [NSLocalizedDescriptionKey: "The scan failed", "NSDebugDescription": "No camera", NSUnderlyingErrorKey: cause])
    #expect(
      describe(error)
        == "RoomCaptureErrorDomain 3, The scan failed, No camera, caused by [AVFoundationErrorDomain -11852, No access]")
  }

  @Test func countsRefusedRecords() {
    let refused = NSError(domain: "CKErrorDomain", code: 15, userInfo: [NSLocalizedDescriptionKey: "Refused"])
    let error = NSError(
      domain: "CKErrorDomain", code: 2,
      userInfo: [NSLocalizedDescriptionKey: "Partial failure", "CKPartialErrors": [AnyHashable("a"): refused, "b": refused]])
    #expect(describe(error) == "CKErrorDomain 2, Partial failure, 2 × [CKErrorDomain 15, Refused]")
  }

  @Test func endsWithErrorsThatCauseEachOther() {
    var error = NSError(domain: "a", code: 0, userInfo: [NSLocalizedDescriptionKey: "last"])
    for code in 1...50 {
      error = NSError(domain: "a", code: code, userInfo: [NSLocalizedDescriptionKey: "next", NSUnderlyingErrorKey: error])
    }
    #expect(describe(error).count < 200)
  }
}
