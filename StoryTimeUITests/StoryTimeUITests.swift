// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import XCTest

final class StoryTimeUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testImportAutomaticallyShowsHistoricalFeedEvidence() throws {
        let quote = "In 1854, Lord Raglan commanded Britain's forces in the Crimean War."
        let evidence = ["quote": quote, "source": "description"]
        let result: [String: Any] = ["topics": [[
            "topic": ["id": "crimean-war", "title": "Crimean War", "context": ""],
            "isPrimary": true,
            "evidence": evidence,
            "period": ["startYear": 1854, "endYear": 1854, "evidence": evidence],
            "people": [["name": "Lord Raglan", "role": "British commander", "evidence": evidence]],
        ]]]
        let items = (1...2).map { number in
            """
            <item>
              <guid isPermaLink="false">campaign-\(number)</guid>
              <title>The Eastern Campaign (Part \(number))</title>
              <description>\(quote)</description>
              <enclosure url="https://example.invalid/episode-\(number).mp3" type="audio/mpeg"/>
            </item>
            """
        }.joined()
        let app = launchIsolatedApp(fixture: [
            "STORYTIME_UI_TEST_ANALYSIS_FEED": "<rss><channel><title>Field Notes</title>\(items)</channel></rss>",
            "STORYTIME_UI_TEST_ANALYSIS_RESULT": String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self),
        ])
        importFeed("https://example.invalid/storytime-analysis-fixture", in: app)

        activate(app.buttons.matching(identifier: "seriesRow").firstMatch)
        verifyCrimeanWarTopic(in: app)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "historicalTopicEvidence").firstMatch
            .waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "historicalPerson").firstMatch
            .waitForExistence(timeout: 10))
    }

    @MainActor
    func testInvalidFeedAddressKeepsLibraryEmpty() {
        let app = launchIsolatedApp()
        let emptyLibrary = app.staticTexts["Add a podcast’s RSS or Atom feed to start listening."]
        XCTAssertTrue(emptyLibrary.waitForExistence(timeout: 10))

        let field = openImport(in: app)
        field.typeText("not-a-feed-address")
        activate(app.buttons["importFeed"])

        let error = app.staticTexts["Enter a valid HTTP or HTTPS feed address."]
        XCTAssertTrue(error.waitForExistence(timeout: 10))
        activate(app.buttons["Cancel"])
        XCTAssertTrue(emptyLibrary.waitForExistence(timeout: 10))
    }

    @MainActor
    func testPublicFeedImportPlaybackAndResume() throws {
        guard let feedAddress = ProcessInfo.processInfo.environment["STORYTIME_PUBLIC_FEED"],
              !feedAddress.isEmpty else {
            throw XCTSkip("Set STORYTIME_PUBLIC_FEED to run the live podcast test.")
        }
        let app = launchIsolatedApp(feedAddress: feedAddress)
        let feedAlias = "https://example.invalid/storytime-ui-test"
        let podcasts = app.staticTexts.matching(identifier: "podcastRow")

        importFeed(feedAlias, in: app)
        XCTAssertTrue(podcasts.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(podcasts.count, 1)

        importFeed(feedAlias, in: app)
        XCTAssertEqual(podcasts.count, 1, "Importing the same feed should reuse its library entry.")

        let unavailable = openImport(in: app)
        unavailable.typeText("https://storytime-feed.invalid/unavailable")
        activate(app.buttons["importFeed"])
        let downloadError = app.staticTexts[
            "The feed could not be downloaded. Check the address and your connection, then try again."
        ]
        XCTAssertTrue(downloadError.waitForExistence(timeout: 50))
        activate(app.buttons["Cancel"])
        XCTAssertEqual(podcasts.count, 1, "The podcast should remain available after a failed import.")

        let historyFeed = podcasts.matching(NSPredicate(format: "label CONTAINS[c] %@", "The Rest Is History"))
        let series = app.buttons.matching(identifier: "seriesRow")
        if historyFeed.firstMatch.exists {
            let crimeanSeries = series.matching(
                NSPredicate(format: "label CONTAINS[c] %@", "The Charge of the Light Brigade")
            ).firstMatch
            activate(crimeanSeries)
        } else {
            activate(series.firstMatch)
        }

        let firstPart = app.buttons["seriesPart-1"].firstMatch
        #if targetEnvironment(macCatalyst)
        if !firstPart.isHittable {
            app.scrollViews.containing(.button, identifier: "seriesPart-1").firstMatch.scroll(byDeltaX: 0, deltaY: 500)
        }
        #endif
        activate(firstPart)

        let toggle = app.buttons["togglePlayback"].firstMatch
        let position = app.staticTexts["playbackPosition"].firstMatch
        waitForLabel("Pause", on: toggle)
        waitForPositionChange(from: "0:00", on: position, timeout: 45)
        XCTAssertGreaterThan(try playbackSeconds(position), 0)

        activate(toggle)
        waitForLabel("Play", on: toggle)
        let pausedLabel = position.label
        let pausedSeconds = try playbackSeconds(position)
        waitForPositionChange(from: pausedLabel, on: position, timeout: 2, inverted: true)

        activate(app.buttons["skipForward"].firstMatch)
        waitForPositionChange(from: pausedLabel, on: position, timeout: 10)
        let skippedSeconds = try playbackSeconds(position)
        XCTAssertLessThanOrEqual(abs(skippedSeconds - pausedSeconds - 30), 1)
        let skippedLabel = position.label

        app.terminate()
        app.launch()
        XCTAssertTrue(podcasts.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(podcasts.count, 1)
        waitForLabel("Play", on: toggle)
        waitForLabel(skippedLabel, on: position)

        activate(toggle)
        waitForLabel("Pause", on: toggle)
        waitForPositionChange(from: skippedLabel, on: position, timeout: 45)
        XCTAssertGreaterThan(try playbackSeconds(position), skippedSeconds)
    }

    @MainActor
    private func launchIsolatedApp(feedAddress: String? = nil, fixture: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = fixture
        app.launchEnvironment["STORYTIME_UI_TEST_PROFILE"] = UUID().uuidString
        app.launchEnvironment["STORYTIME_PUBLIC_FEED"] = feedAddress
        app.launchArguments += ["-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    @MainActor
    private func importFeed(_ address: String, in app: XCUIApplication) {
        let field = openImport(in: app)
        field.typeText(address)
        activate(app.buttons["importFeed"])
        XCTAssertTrue(field.waitForNonExistence(timeout: 55), "The feed import should close the sheet.")
    }

    @MainActor
    private func verifyCrimeanWarTopic(in app: XCUIApplication) {
        activate(app.buttons["openTopic-crimean-war"].firstMatch)
        let period = app.staticTexts["historicalPeriod"].firstMatch
        waitForLabel("1853–1856", on: period)
        let source = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@",
                                                                            "The National Archives"))
        XCTAssertTrue(source.firstMatch.waitForExistence(timeout: 10))

        let topicRows = app.descendants(matching: .any)
        let search = app.searchFields.firstMatch
        activate(search)
        let topic = topicRows.matching(identifier: "topic-crimean-war").firstMatch
        for alias in ["Krimkrieg", "Crimean War", "Crimea"] {
            replaceSearchText(in: search, with: "storytime unmatched topic")
            XCTAssertTrue(topic.waitForNonExistence(timeout: 10))
            replaceSearchText(in: search, with: alias)
            XCTAssertTrue(topic.waitForExistence(timeout: 10), "The topic should match \(alias).")
        }

        for partNumber in 1...2 {
            let part = app.buttons["seriesPart-\(partNumber)"].firstMatch
            if !part.exists || !part.isHittable {
                let detail = app.scrollViews.containing(.staticText, identifier: "historicalPeriod").firstMatch
                #if targetEnvironment(macCatalyst)
                detail.scroll(byDeltaX: 0, deltaY: -300)
                #else
                detail.swipeUp()
                #endif
            }
            XCTAssertTrue(part.waitForExistence(timeout: 10), "Expected to find series part \(partNumber).")
        }
    }

    @MainActor
    private func replaceSearchText(in field: XCUIElement, with text: String) {
        field.typeKey("a", modifierFlags: .command)
        field.typeText(text)
    }

    @MainActor
    private func openImport(in app: XCUIApplication) -> XCUIElement {
        let addFeed = app.buttons["addFeed"]
        if addFeed.exists && addFeed.isHittable {
            activate(addFeed)
        } else {
            activate(app.buttons["Add Feed"].firstMatch)
        }

        let field = app.textFields["feedAddress"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        activate(field)
        return field
    }

    @MainActor
    private func activate(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        #if targetEnvironment(macCatalyst)
        element.click()
        #else
        element.tap()
        #endif
    }

    @MainActor
    private func waitForLabel(_ label: String, on element: XCUIElement) {
        let matches = NSPredicate(format: "exists == TRUE AND label == %@", label)
        let expectation = XCTNSPredicateExpectation(predicate: matches, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed,
                       "Expected the accessibility label to become \(label).")
    }

    @MainActor
    private func waitForPositionChange(
        from previousLabel: String,
        on position: XCUIElement,
        timeout: TimeInterval,
        inverted: Bool = false
    ) {
        let changes = NSPredicate(format: "exists == TRUE AND label MATCHES %@ AND label != %@",
                                  #"[0-9]+:[0-5][0-9]"#, previousLabel)
        let expectation = XCTNSPredicateExpectation(predicate: changes, object: position)
        expectation.isInverted = inverted
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed,
                       inverted ? "Playback advanced while paused." : "Playback position did not advance.")
    }

    @MainActor
    private func playbackSeconds(_ position: XCUIElement) throws -> Int {
        let parts = position.label.split(separator: ":").compactMap { Int($0) }
        XCTAssertEqual(parts.count, 2, "Playback position should be displayed as minutes and seconds.")
        let minutes = try XCTUnwrap(parts.first)
        let seconds = try XCTUnwrap(parts.dropFirst().first)
        return minutes * 60 + seconds
    }
}
