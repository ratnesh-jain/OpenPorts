//
//  OpenPortsUITests.swift
//  OpenPortsUITests
//

import AppKit
import SnapshotTesting
import XCTest

@MainActor
final class OpenPortsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--ui-test-fixtures"]
    }

    override func tearDown() {
        app?.terminate()
        app = nil
        super.tearDown()
    }

    private func openPopover() -> XCUIElement {
        app.launch()
        let statusItem = app.statusItems["openports.statusItem"]
        if statusItem.waitForExistence(timeout: 5) {
            statusItem.click()
        } else {
            let fallback = app.statusItems["OpenPorts"]
            XCTAssertTrue(fallback.waitForExistence(timeout: 5), "Menu bar status item did not appear")
            fallback.click()
        }

        let popover = app.popovers.firstMatch
        XCTAssertTrue(popover.waitForExistence(timeout: 5), "OpenPorts popover did not appear")
        XCTAssertTrue(app.staticTexts["Open Ports"].waitForExistence(timeout: 5))
        return popover
    }

    private func searchField(in popover: XCUIElement) -> XCUIElement {
        let field = popover.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "Search field did not appear")
        return field
    }

    private func typeSearchQuery(_ query: String, in popover: XCUIElement) {
        let field = searchField(in: popover)
        field.click()
        field.typeText(query)
    }

    private func clearSearch(in popover: XCUIElement) {
        let clearButton = popover.buttons["openports.clearSearch"]
        if clearButton.waitForExistence(timeout: 2) {
            clearButton.click()
        } else {
            let fallback = popover.buttons["Clear search"]
            XCTAssertTrue(fallback.waitForExistence(timeout: 2), "Clear search button did not appear")
            fallback.click()
        }
    }

    func testPopoverShowsListeningPortsAndMatchesSnapshot() {
        let popover = openPopover()

        XCTAssertTrue(app.staticTexts["3000"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["5353"].exists)
        XCTAssertTrue(app.staticTexts["5432"].exists)

        assertSnapshot(
            of: popover.screenshot().image,
            as: .image(precision: 0.99, perceptualPrecision: 0.98)
        )
    }

    func testSearchByPortNumberAndClear() {
        let popover = openPopover()
        typeSearchQuery("3000", in: popover)

        XCTAssertTrue(app.staticTexts["3000"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["node"].exists)
        XCTAssertFalse(app.staticTexts["5353"].exists)
        XCTAssertFalse(app.staticTexts["5432"].exists)

        clearSearch(in: popover)

        XCTAssertTrue(app.staticTexts["5353"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["5432"].exists)
        XCTAssertTrue(app.staticTexts["3000"].exists)
    }

    func testSearchByProcessNameIsCaseInsensitive() {
        let popover = openPopover()
        typeSearchQuery("MDNS", in: popover)

        XCTAssertTrue(app.staticTexts["5353"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["mDNSResponder"].exists)
        XCTAssertFalse(app.staticTexts["3000"].exists)
        XCTAssertFalse(app.staticTexts["5432"].exists)

        clearSearch(in: popover)

        XCTAssertTrue(app.staticTexts["3000"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["5432"].exists)
    }

    func testSearchByPID() {
        let popover = openPopover()
        typeSearchQuery("912", in: popover)

        XCTAssertTrue(app.staticTexts["5432"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["postgres"].exists)
        XCTAssertFalse(app.staticTexts["3000"].exists)
        XCTAssertFalse(app.staticTexts["5353"].exists)

        clearSearch(in: popover)

        XCTAssertTrue(app.staticTexts["3000"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["5353"].exists)
    }

    func testSearchByProtocolKeyword() {
        let popover = openPopover()
        typeSearchQuery("udp", in: popover)

        XCTAssertTrue(app.staticTexts["5353"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["3000"].exists)
        XCTAssertFalse(app.staticTexts["5432"].exists)
    }

    func testSearchAndProtocolFilterFlowAndSnapshot() {
        let popover = openPopover()
        typeSearchQuery("postgres", in: popover)

        XCTAssertTrue(app.staticTexts["5432"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["3000"].exists)

        let udpButton = popover.radioButtons["UDP"]
        XCTAssertTrue(udpButton.waitForExistence(timeout: 3))
        udpButton.click()

        XCTAssertTrue(app.staticTexts["No matching ports"].waitForExistence(timeout: 3))

        assertSnapshot(
            of: popover.screenshot().image,
            as: .image(precision: 0.99, perceptualPrecision: 0.98)
        )

        let clearFilters = popover.buttons["Clear Filters"]
        XCTAssertTrue(clearFilters.waitForExistence(timeout: 3))
        clearFilters.click()

        XCTAssertTrue(app.staticTexts["3000"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["5353"].exists)
        XCTAssertTrue(app.staticTexts["5432"].exists)
    }
}
