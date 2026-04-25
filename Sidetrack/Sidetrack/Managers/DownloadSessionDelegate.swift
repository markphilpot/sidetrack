import Foundation

// Separate NSObject subclass for URLSession delegate — @Observable cannot subclass NSObject cleanly.
final class DownloadSessionDelegate: NSObject, URLSessionDownloadDelegate {
    weak var manager: DownloadManager?

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let taskID = downloadTask.taskIdentifier
        let total = totalBytesExpectedToWrite == NSURLSessionTransferSizeUnknown
            ? nil : totalBytesExpectedToWrite
        let progress = (total ?? 0) > 0
            ? Double(totalBytesWritten) / Double(total!)
            : 0.0

        DispatchQueue.main.async { [weak self] in
            self?.manager?.updateProgress(
                taskIdentifier: taskID,
                bytesReceived: totalBytesWritten,
                totalBytes: total,
                progress: progress
            )
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let taskID = downloadTask.taskIdentifier
        guard let manager else { return }

        let destination = AppSettings.shared.resolvedDownloadFolder()
        guard let itemID = manager.itemID(forTaskIdentifier: taskID),
              let item = manager.items.first(where: { $0.id == itemID }) else { return }

        let destURL = destination.appendingPathComponent(item.filename)

        let fileSize = (try? location.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        if let available = try? destination.resourceValues(forKeys: [.volumeAvailableCapacityKey]).volumeAvailableCapacity,
           available < fileSize {
            DispatchQueue.main.async {
                manager.failItem(id: itemID, message: "Not enough disk space")
            }
            return
        }

        do {
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.moveItem(at: location, to: destURL)
            DispatchQueue.main.async {
                manager.completeItem(id: itemID, localURL: destURL)
            }
        } catch {
            DispatchQueue.main.async {
                manager.failItem(id: itemID, message: error.localizedDescription)
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error, let manager else { return }
        let taskID = task.taskIdentifier
        let message = error.localizedDescription
        DispatchQueue.main.async {
            manager.failItemByTask(taskIdentifier: taskID, message: message)
        }
    }
}
