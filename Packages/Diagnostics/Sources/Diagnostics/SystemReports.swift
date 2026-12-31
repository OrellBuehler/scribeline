#if os(iOS)
  import MetricKit

  final class SystemReports: NSObject, MXMetricManagerSubscriber, Sendable {
    func start() {
      MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
      for payload in payloads {
        for crash in payload.crashDiagnostics ?? [] {
          Log.app.error("report from iOS: \(crash.summary)")
        }
        for hang in payload.hangDiagnostics ?? [] {
          Log.app.warning("report from iOS: the screen hung for \(hang.hangDuration), version \(hang.applicationVersion)")
        }
        if payload.crashDiagnostics != nil || payload.hangDiagnostics != nil {
          LogFiles.shared.addReport(payload.jsonRepresentation(), at: payload.timeStampEnd)
        }
      }
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
      for payload in payloads {
        guard let exits = payload.applicationExitMetrics else { continue }
        Log.app.info("report from iOS: how the app ended \(String(decoding: exits.jsonRepresentation(), as: UTF8.self))")
      }
    }
  }

  extension MXCrashDiagnostic {
    fileprivate var summary: String {
      [
        "crash of version \(applicationVersion) (\(metaData.applicationBuildVersion))",
        exceptionType.map { "exception \($0)" },
        exceptionCode.map { "code \($0)" },
        signal.map { "signal \($0)" },
        terminationReason,
        exceptionReason?.composedMessage,
      ].compactMap(\.self).joined(separator: ", ")
    }
  }
#endif
