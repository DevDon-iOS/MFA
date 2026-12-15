//
//  CommunityUITests.swift
//  MFAUITests
//
//  Created by 이돈혁 on 12/14/26.
//

import XCTest

@MainActor
final class CommunityUITests: XCTestCase {
    func testLoginForm() {
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.textFields["loginEmail"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["authenticate"].isEnabled)
        app.segmentedControls.buttons["회원가입"].tap()
        XCTAssertFalse(app.buttons["authenticate"].isEnabled)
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
        let password = UUID().uuidString
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        defer { app.terminate() }
        func authenticate(_ profile: String, create: Bool) {
            let email = app.textFields["loginEmail"]
            XCTAssertTrue(email.waitForExistence(timeout: 12))
            if create { app.segmentedControls.buttons["회원가입"].tap() }
            email.tap()
            email.typeText("mfa-qa-" + profile.replacingOccurrences(of: " ", with: "").lowercased() + "@example.com")
            let secret = app.secureTextFields["loginPassword"]
            secret.tap()
            if create && app.buttons["강력한 암호 채우기"].waitForExistence(timeout: 3) {
                app.buttons["닫기"].firstMatch.tap()
            }
            secret.typeText(password)
            XCTAssertTrue(app.buttons["authenticate"].isEnabled)
            app.buttons["authenticate"].tap()
            let next = create ? app.secureTextFields["invite"] : app.buttons["compose"]
            XCTAssertTrue(next.waitForExistence(timeout: 25))
            if next.wait(for: \.isHittable, toEqual: false, timeout: 3) {
                // The system password sheet on iOS 26 can be outside both accessibility trees.
                let decline = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["지금 안 함"]
                if app.buttons["지금 안 함"].exists {
                    app.buttons["지금 안 함"].tap()
                } else if decline.exists {
                    decline.tap()
                } else if !next.isHittable {
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.615)).tap()
                }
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
