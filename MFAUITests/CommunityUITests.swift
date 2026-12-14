//
//  CommunityUITests.swift
//  MFAUITests
//
//  Created by 이돈혁 on 12/14/26.
//

import XCTest

@MainActor
final class CommunityUITests: XCTestCase {
    func testWriteSaveAndFindAuthorAfterRelaunch() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }

        let nickname = app.textFields["nickname"]
        if !nickname.waitForExistence(timeout: 4) {
            app.tabBars.buttons["동문록"].tap()
            app.buttons["addMember"].tap()
        }
        let name = "Rin " + UUID().uuidString.prefix(4)
        nickname.tap()
        nickname.typeText(name)
        app.textFields["email"].tap()
        app.textFields["email"].typeText("rin@example.com")
        app.buttons["saveMember"].tap()
        app.tabBars.buttons["게시판"].tap()
        app.buttons["팀원 모집"].firstMatch.tap()
        app.buttons["compose"].tap()
        app.textFields["postTitle"].tap()
        app.textFields["postTitle"].typeText("MFA Design Team")
        let body = app.descendants(matching: .any)["postBody"].firstMatch
        body.tap()
        body.typeText("Looking for a product designer to build an alumni app with us.")
        app.buttons["savePost"].tap()
        app.tabBars.buttons["동문록"].tap()
        app.buttons["addMember"].tap()
        nickname.tap()
        nickname.typeText("Sol " + UUID().uuidString.prefix(4))
        app.buttons["saveMember"].tap()
        app.tabBars.buttons["게시판"].tap()
        app.buttons["전체"].firstMatch.tap()
        let row = app.buttons["post-MFA Design Team"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("Board", app)
        row.tap()
        app.buttons["toggleBookmark"].tap()
        app.terminate()
        app.launch()
        app.tabBars.buttons["보관함"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["author"].waitForExistence(timeout: 5))
        capture("Post", app)
        app.buttons["author"].tap()
        XCTAssertTrue(app.staticTexts["rin@example.com"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["switchMember"].exists)
        XCTAssertTrue(app.buttons["이메일 보내기"].exists)
        capture("Profile", app)
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
