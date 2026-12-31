import Foundation

// MARK: - BatchEngine

public enum BatchEngine {

    // MARK: - Event

    public enum Event: Sendable {
        case progress(done: Int, total: Int)
        case row(BatchRow)
    }

    // MARK: - run

    /// Streams progress + completed rows for an OCR batch run with bounded concurrency.
    /// Cancellation: drop the consumer task or call `.cancel()` on the consuming Task —
    /// `onTermination` cancels the worker pool. Already-yielded rows stay yielded.
    public static func run(
        items: [ImageItem],
        region: RegionRect,
        ocr: OCRService,
        maxConcurrent: Int = min(ProcessInfo.processInfo.activeProcessorCount, 6)
    ) -> AsyncStream<Event> {
        AsyncStream { continuation in
            let total = items.count

            let task = Task.detached(priority: .userInitiated) {
                continuation.yield(.progress(done: 0, total: total))

                guard !items.isEmpty else {
                    continuation.finish()
                    return
                }

                let svc = ocr
                let bound = max(1, min(maxConcurrent, items.count))

                await withTaskGroup(of: BatchRow.self) { group in
                    var index = 0

                    // Seed the pool.
                    while index < bound {
                        let item = items[index]
                        group.addTask {
                            await runOne(item: item, region: region, svc: svc)
                        }
                        index += 1
                    }

                    // Drain-and-refill.
                    var done = 0
                    while let row = await group.next() {
                        if Task.isCancelled { break }

                        continuation.yield(.row(row))
                        done += 1
                        continuation.yield(.progress(done: done, total: total))

                        if index < items.count {
                            let item = items[index]
                            index += 1
                            group.addTask {
                                await runOne(item: item, region: region, svc: svc)
                            }
                        }
                    }
                }

                continuation.finish()
            }

            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Worker

    private static func runOne(
        item: ImageItem,
        region: RegionRect,
        svc: OCRService
    ) async -> BatchRow {
        do {
            let result = try await svc.process(url: item.url, region: region)
            return BatchRow(item: item, region: region, outcome: .success(result))
        } catch {
            return BatchRow(item: item, region: region, outcome: .failure(error.localizedDescription))
        }
    }
}
