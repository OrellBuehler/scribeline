#if canImport(CloudKit)
  import Diagnostics
  import Foundation
  import Observation
  import SQLiteData

  extension Backup {
    @concurrent
    public static func folderInICloud(for device: String) async -> URL? {
      FileManager.default.url(forUbiquityContainerIdentifier: nil)?
        .appending(path: "Backups/\(device)", directoryHint: .isDirectory)
    }

    @concurrent
    public static func freeLocalCopies(in folder: URL) async throws {
      let files = try FileManager.default.contentsOfDirectory(
        at: folder.contentsFolder, includingPropertiesForKeys: [.ubiquitousItemIsUploadedKey])
      for file in files
      where try file.resourceValues(forKeys: [.ubiquitousItemIsUploadedKey]).ubiquitousItemIsUploaded == true {
        try FileManager.default.evictUbiquitousItem(at: file)
      }
    }
  }

  @MainActor @Observable
  public final class BackupsInICloud {
    public private(set) var backups: [Backup] = []
    public private(set) var isLoading = true
    public private(set) var filesToUpload = 0
    public private(set) var uploadProblem: String?

    public init() {}

    public func follow(for device: String) async {
      guard await Backup.folderInICloud(for: device) != nil else { return isLoading = false }
      let query = NSMetadataQuery()
      query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
      query.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
      query.start()
      defer { query.stop() }
      while !Task.isCancelled {
        show(query)
        try? await Task.sleep(for: .seconds(2))
      }
    }

    private func show(_ query: NSMetadataQuery) {
      query.disableUpdates()
      defer { query.enableUpdates() }
      var found: [Backup] = []
      var waiting = 0
      var problem: String?
      for case let item as NSMetadataItem in query.results {
        guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL else { continue }
        if let backup = Backup(url: url) { found.append(backup) }
        if item.value(forAttribute: NSMetadataUbiquitousItemIsUploadedKey) as? Bool == false { waiting += 1 }
        if let error = item.value(forAttribute: NSMetadataUbiquitousItemUploadingErrorKey) as? NSError {
          problem = error.localizedDescription
        }
      }
      found.sort { $0.madeAt > $1.madeAt }
      if found != backups { backups = found }
      if waiting != filesToUpload { filesToUpload = waiting }
      if problem != uploadProblem {
        uploadProblem = problem
        if let problem { Log.iCloud.warning("backup not uploaded: \(problem)") }
      }
      if isLoading, !query.isGathering { isLoading = false }
    }
  }
#endif
