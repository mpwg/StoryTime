// SPDX-License-Identifier: AGPL-3.0-only

#if DEBUG
import Foundation

nonisolated enum HistoricalAnalysisUITestFixture {
    private static var environment: [String: String] {
        let environment = ProcessInfo.processInfo.environment
        guard environment["STORYTIME_UI_TEST_PROFILE"].flatMap(UUID.init(uuidString:)) != nil else { return [:] }
        return environment
    }

    static func feed(at address: URL) -> Data? {
        guard address.absoluteString == "https://example.invalid/storytime-analysis-fixture",
              let xml = environment["STORYTIME_UI_TEST_ANALYSIS_FEED"] else { return nil }
        return Data(xml.utf8)
    }

    static var client: EpisodeAnalysisClient? {
        guard let fixture = environment["STORYTIME_UI_TEST_ANALYSIS_RESULT"],
              let result = try? JSONDecoder().decode(EpisodeAnalysis.self, from: Data(fixture.utf8)) else { return nil }
        return EpisodeAnalysisClient(availability: { nil }, analyze: { _, _ in result })
    }
}
#endif
