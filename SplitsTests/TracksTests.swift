import XCTest
@testable import Splits

/// The activity folder: files are saved under their real format, found again, and counted.
final class TracksTests: XCTestCase {
    private let gpx = """
    <?xml version="1.0"?><gpx version="1.1" creator="test"><trk><trkseg>
    <trkpt lat="52.1" lon="5.1"><time>2026-11-30T10:00:00Z</time></trkpt>
    <trkpt lat="52.1005" lon="5.1005"><time>2026-11-30T10:00:10Z</time></trkpt>
    </trkseg></trk></gpx>
    """

    func testFilesAreSavedUnderTheirFormatAndFoundAgain() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A file saved by 0.1: GPX inside, .fit outside.
        try Data(gpx.utf8).write(to: folder.appendingPathComponent("7.fit"))

        let body = gpx
        SyncTests.FakeGarmin.answer = { request in
            switch request.url!.path {
            case GarminClient.tokenPath: (200, "token")
            case "/download-service/files/activity/5": (200, body)
            default: (200, "")
            }
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SyncTests.FakeGarmin.self]
        let tracks = Tracks(client: GarminClient(key: { "key" }, session: URLSession(configuration: config), gap: 0), folder: folder)

        let track = try await tracks.track(for: 5, remember: false)
        XCTAssertEqual(track.points.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("5.gpx").path))
        do {
            _ = try await tracks.track(for: 6)
            XCTFail("an activity without a file should throw")
        } catch ActivityFile.Failure.noFile {}
        let old = try await tracks.track(for: 7)
        XCTAssertEqual(old.points.count, 2)
        let saved = await tracks.savedIDs()
        XCTAssertEqual(saved, [5, 7])
        let size = await tracks.size()
        XCTAssertGreaterThan(size, 0)
    }
}
