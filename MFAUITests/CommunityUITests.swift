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
            app.tabBars.buttons["내 프로필"].tap()
            app.buttons["addMember"].tap()
        }
        let name = "Rin " + UUID().uuidString.prefix(4)
        let reader = "Sol " + UUID().uuidString.prefix(4)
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
        app.tabBars.buttons["내 프로필"].tap()
        app.buttons["editMember"].tap()
        app.textFields["role"].tap()
        app.textFields["role"].typeText("iOS Developer")
        app.buttons["saveMember"].tap()
        XCTAssertTrue(app.staticTexts["1기 · iOS Developer"].waitForExistence(timeout: 5))
        capture("MyProfile", app)
        app.buttons["addMember"].tap()
        nickname.tap()
        nickname.typeText(reader)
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
        app.buttons["boardSavedPosts"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(app.buttons["author"].waitForExistence(timeout: 5))
        app.buttons["toggleLike"].tap()
        enter("Can we talk?", in: "commentBody", app: app)
        app.buttons["sendComment"].tap()
        XCTAssertTrue(app.staticTexts["Can we talk?"].waitForExistence(timeout: 5))
        capture("Post", app)
        app.buttons["author"].tap()
        XCTAssertTrue(app.staticTexts["rin@example.com"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["switchMember"].exists)
        XCTAssertTrue(app.buttons["이메일 보내기"].exists)
        capture("Profile", app)
        app.buttons["requestFriend"].tap()
        switchProfile(name, app)
        app.tabBars.buttons["활동"].tap()
        XCTAssertTrue(app.buttons["activity-친구 요청"].waitForExistence(timeout: 5))
        capture("Activity", app)
        app.buttons["activity-내 글에 댓글"].tap()
        app.buttons["reply-Can we talk?"].tap()
        enter("Yes!", in: "commentBody", app: app)
        app.buttons["sendComment"].tap()
        XCTAssertTrue(app.staticTexts["Yes!"].waitForExistence(timeout: 5))
        app.tabBars.buttons["동문록"].tap()
        app.buttons["member-\(reader)"].tap()
        app.buttons["acceptFriend"].tap()
        app.buttons["chatFriend"].tap()
        enter("Hello", in: "messageBody", app: app)
        app.buttons["sendMessage"].tap()
        XCTAssertTrue(app.staticTexts["나, Hello"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        switchProfile(reader, app)
        app.tabBars.buttons["대화"].tap()
        app.buttons["thread-\(name)"].tap()
        XCTAssertTrue(app.staticTexts["\(name), Hello"].waitForExistence(timeout: 5))
        capture("Conversation", app)
    }

    private func enter(_ text: String, in identifier: String, app: XCUIApplication) {
        let field = app.descendants(matching: .any)[identifier].firstMatch
        field.tap()
        field.typeText(text)
    }

    private func switchProfile(_ name: String, _ app: XCUIApplication) {
        app.tabBars.buttons["내 프로필"].tap()
        app.buttons["switchMember"].tap()
        app.buttons["switch-\(name)"].tap()
        XCTAssertTrue(app.buttons["compose"].waitForExistence(timeout: 5))
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
