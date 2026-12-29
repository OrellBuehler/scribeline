#if canImport(CloudKit)
  import Foundation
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
    public private(set) var waitingToUpload: Set<Backup.ID> = []

    public init() {}

    public func follow() async {
      let query = NSMetadataQuery()
      query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
      query.predicate = NSPredicate(format: "%K LIKE %@", NSMetadataItemFSNameKey, "*.\(Backup.fileExtension)")
      query.start()
      defer { query.stop() }
      while !Task.isCancelled {
        show(query)
        try? await Task.sleep(for: .seconds(1))
      }
    }

    private func show(_ query: NSMetadataQuery) {
      query.disableUpdates()
      defer { query.enableUpdates() }
      var found: [Backup] = []
      var waiting: Set<Backup.ID> = []
      for case let item as NSMetadataItem in query.results {
        guard let url = item.value(forAttribute: NSMetadataItemURLKey) as? URL, let backup = Backup(url: url) else { continue }
        found.append(backup)
        if item.value(forAttribute: NSMetadataUbiquitousItemIsUploadedKey) as? Bool == false { waiting.insert(backup.id) }
      }
      found.sort { $0.madeAt > $1.madeAt }
      if found != backups { backups = found }
      if waiting != waitingToUpload { waitingToUpload = waiting }
      if isLoading, !query.isGathering { isLoading = false }
    }
  }
#endif
