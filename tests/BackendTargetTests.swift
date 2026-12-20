import XCTest

@testable import Penchant

/// A debug build (the Simulator, these tests) must never reach production, and production must be the Flutter app's
/// own registration or every upgraded phone lands signed out. A release build compiles in no emulator setup, and
/// `tools/archive-device.sh` refuses an archive that carries any of it.
final class BackendTargetTests: XCTestCase {
    func testADebugBuildCarriesNoProductionOptionsAndCallsTheFunctionsEmulator() {
        XCTAssertNil(Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"))
        XCTAssertEqual(LiveCoachCalls.forThisBuild.emulator, LiveCoachCalls.Emulator(host: "127.0.0.1", port: 5001))
    }

    func testProductionIsTheFlutterAppsRegistration() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "App/Live/GoogleService-Info.plist")
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: Any])
        XCTAssertEqual(plist["GOOGLE_APP_ID"] as? String, "1:573818595550:ios:0315b1c6651696bf2cba4f")
        XCTAssertEqual(plist["PROJECT_ID"] as? String, "screendead-vice-tracker")
        XCTAssertEqual(plist["BUNDLE_ID"] as? String, "com.screendead.penchant")
    }
}
