import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

enum PlanImport {
  static func files(from photos: [PhotosPickerItem], title: String) async throws -> [PlanFile] {
    var files: [PlanFile] = []
    for (index, photo) in photos.enumerated() {
      guard let data = try await photo.loadTransferable(type: Data.self) else {
        throw PlanFileError.unreadable
      }
      let type = photo.supportedContentTypes.first { $0.conforms(to: .image) } ?? .jpeg
      files.append(try await PlanFile.write(data, title: numbered(title, index, of: photos.count), type: type))
    }
    return files
  }

  static func files(from scans: [UIImage], title: String) async throws -> [PlanFile] {
    var files: [PlanFile] = []
    for (index, scan) in scans.enumerated() {
      guard let data = scan.jpegData(compressionQuality: 0.85) else { throw PlanFileError.unreadable }
      files.append(try await PlanFile.write(data, title: numbered(title, index, of: scans.count), type: .jpeg))
    }
    return files
  }

  static func numbered(_ title: String, _ index: Int, of count: Int) -> String {
    count > 1 ? "\(title) \(index + 1)" : title
  }
}
