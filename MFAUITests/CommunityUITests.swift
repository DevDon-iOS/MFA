//
//  CommunityUITests.swift
//  MFAUITests
//
//  Created by 이돈혁 on 12/14/26.
//

import XCTest

@MainActor
final class CommunityUITests: XCTestCase {
    func testAppleLogin() {
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        let apple = app.buttons["appleLogin"]
        XCTAssertTrue(apple.waitForExistence(timeout: 12))
        XCTAssertTrue(apple.isEnabled)
        XCTAssertFalse(app.textFields["loginEmail"].exists)
        XCTAssertFalse(app.secureTextFields["loginPassword"].exists)
        XCTAssertFalse(app.buttons["회원가입"].exists)
        XCTAssertFalse(app.buttons["compose"].exists)
        capture("Account", app)
    }

    func testWriteSaveAndFindAuthorAfterRelaunch() throws {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().appending(path: ".env.test")
        try XCTSkipUnless(FileManager.default.fileExists(atPath: file.path), "Requires an isolated Firebase test invitation.")
        let invite = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let suffix = String(UUID().uuidString.prefix(8)).lowercased()
        let name = "Rin " + suffix
        let reader = "Sol " + suffix
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        func authenticate(_ profile: String, create: Bool) {
            let apple = app.buttons["appleLogin"]
            XCTAssertTrue(apple.waitForExistence(timeout: 12))
            XCTContext.runActivity(named: "Approve Apple sign-in for " + profile) { _ in
                apple.tap()
                let next = create ? app.secureTextFields["invite"] : app.buttons["compose"]
                XCTAssertTrue(next.waitForExistence(timeout: 120))
            }
            if create {
                let code = app.secureTextFields["invite"]
                XCTAssertTrue(code.waitForExistence(timeout: 18))
                code.tap()
                code.typeText(invite)
                let nickname = app.textFields["nickname"]
                nickname.tap()
                nickname.typeText(profile)
                if profile == name {
                    app.textFields["email"].tap()
                    app.textFields["email"].typeText("rin@example.com")
                }
                app.buttons["saveMember"].tap()
            }
            XCTAssertTrue(app.buttons["compose"].waitForExistence(timeout: 25))
        }
        func logout() {
            app.tabBars.buttons["내 프로필"].tap()
            app.buttons["로그아웃"].tap()
        }
        authenticate(name, create: true)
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
        app.buttons["로그아웃"].tap()
        authenticate(reader, create: true)
        app.tabBars.buttons["게시판"].tap()
        app.buttons["전체"].firstMatch.tap()
        let row = app.buttons["post-MFA Design Team"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        capture("Board", app)
        row.tap()
        app.buttons["toggleBookmark"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["boardSavedPosts"].waitForExistence(timeout: 20))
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
        logout()
        authenticate(name, create: false)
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
        XCTAssertTrue(app.buttons["친구 삭제"].waitForExistence(timeout: 5))
        logout()
        authenticate(reader, create: false)
        app.tabBars.buttons["동문록"].tap()
        app.segmentedControls.buttons["친구"].tap()
        let friend = app.buttons["member-\(name)"]
        XCTAssertTrue(friend.waitForExistence(timeout: 5))
        capture("Friends", app)
        friend.tap()
        XCTAssertTrue(app.buttons["이메일 보내기"].waitForExistence(timeout: 5))
        logout()
    }

    private func enter(_ text: String, in identifier: String, app: XCUIApplication) {
        let field = app.descendants(matching: .any)[identifier].firstMatch
        field.tap()
        field.typeText(text)
    }

    private func capture(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
