import XCTest
@testable import AM4RemoteKit

final class AM4NavigationTests: XCTestCase {
    func testPresetIndicesUseFloatWhileScenesUseIntegers() {
        let preset = AM4NavigationCommand(preset: 1, expectedLocation: 96)
        let scene = AM4NavigationCommand(scene: 1, expectedLocation: 96)
        let p = AM4Message(bytes: AM4Message.navigationWrite(preset)!)!
        let s = AM4Message(bytes: AM4Message.navigationWrite(scene)!)!
        XCTAssertEqual(Array(p.payload.prefix(10)), [78,1,10,0,1,0,0,0,4,0])
        XCTAssertEqual(Array(s.payload.prefix(10)), [78,1,13,0,1,0,0,0,4,0])
        XCTAssertEqual(Array(p.payload.dropFirst(10)), [0,0,16,3,120]) // Float32(1)
        XCTAssertEqual(Array(s.payload.dropFirst(10)), [0,64,0,0,0]) // UInt32(1)
        XCTAssertEqual(AM4Message.unpack(Array(p.payload.dropFirst(10)), count: 4), [0,0,128,63])
        XCTAssertEqual(AM4Message.unpack(Array(s.payload.dropFirst(10)), count: 4), [1,0,0,0])
    }
    func testEveryPresetAndSceneIsAddressable() {
        for index in 0..<104 {
            let command = AM4NavigationCommand(preset: index, expectedLocation: 96)
            let message = AM4Message(bytes: AM4Message.navigationWrite(command)!)!
            let raw = AM4Message.unpack(Array(message.payload.dropFirst(10)), count: 4)!
            let bits = (0..<4).reduce(UInt32(0)) { $0 | UInt32(raw[$1]) << ($1 * 8) }
            XCTAssertEqual(Float(bitPattern: bits), Float(index))
        }
        for index in 0..<4 {
            let command = AM4NavigationCommand(scene: index, expectedLocation: 96)
            let message = AM4Message(bytes: AM4Message.navigationWrite(command)!)!
            XCTAssertEqual(AM4Message.unpack(Array(message.payload.dropFirst(10)), count: 4), [UInt8(index),0,0,0])
        }
    }
    func testSceneConfirmationIsScopedToItsOriginalPreset() {
        let command = AM4NavigationCommand(scene: 2, expectedLocation: 96)
        XCTAssertTrue(command.isConfirmed(location: 96, scene: 2))
        XCTAssertFalse(command.isConfirmed(location: 97, scene: 2))
        XCTAssertFalse(command.isConfirmed(location: 96, scene: 1))
    }
    func testPresetConfirmationUsesLocationRatherThanCurrentScene() {
        let command = AM4NavigationCommand(preset: 97, expectedLocation: 96)
        XCTAssertTrue(command.isConfirmed(location: 97, scene: 0))
        XCTAssertTrue(command.isConfirmed(location: 97, scene: 3))
        XCTAssertFalse(command.isConfirmed(location: 96, scene: 0))
    }
    func testFootswitchModeCommandIsScopedToTheConfirmedScene() throws {
        for (mode, bytes) in [(AM4FootswitchMode.scenes, [UInt8(0x49), 0x4B]), (.effects, [0x4A, 0x48])] {
            let command = AM4NavigationCommand(footswitchMode: mode, expectedScene: 2, expectedLocation: 96)
            let data = try XCTUnwrap(AM4Message.navigationWrite(command))
            XCTAssertEqual(data, [0xF0, 0, 1, 0x74, 0x15, 0x12] + bytes + [0xF7])
            XCTAssertTrue(command.isConfirmed(location: 96, scene: 2))
            XCTAssertFalse(command.isConfirmed(location: 96, scene: 1))
            XCTAssertFalse(command.isConfirmed(location: 97, scene: 2))
        }
    }
    @MainActor func testSongCaptureAndModeRecallOnConnectedAM4() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipUnless(environment["MAC_JAMS_AM4_SONG_CHECK"] == "1", "Requires a connected AM4 in Scenes Mode.")
        let remote = AM4RemoteSession()
        defer { remote.stop() }
        let current = try await remote.captureSongSetup()
        let targetPreset = environment["MAC_JAMS_AM4_SONG_TARGET_PRESET"].flatMap(Int.init) ?? current.preset
        let targetScene = environment["MAC_JAMS_AM4_SONG_TARGET_SCENE"].flatMap(Int.init) ?? current.scene
        do {
            try await remote.recallSongSetup(preset: targetPreset, scene: targetScene, mode: .effects)
            let recalled = try await remote.captureSongSetup()
            XCTAssertEqual(recalled.preset, targetPreset)
            XCTAssertEqual(recalled.scene, targetScene)
            try await remote.recallSongSetup(preset: current.preset, scene: current.scene, mode: .scenes)
        } catch {
            try? await remote.recallSongSetup(preset: current.preset, scene: current.scene, mode: .scenes)
            throw error
        }
        let after = try await remote.captureSongSetup()
        XCTAssertEqual(after.preset, current.preset)
        XCTAssertEqual(after.scene, current.scene)
    }
    func testInvalidAndAmbiguousTargetsCannotWrite() {
        for command in [
            AM4NavigationCommand(preset: -1, expectedLocation: 96),
            AM4NavigationCommand(preset: 104, expectedLocation: 96),
            AM4NavigationCommand(scene: -1, expectedLocation: 96),
            AM4NavigationCommand(scene: 4, expectedLocation: 96),
            AM4NavigationCommand(scene: 1, expectedLocation: 104),
            AM4NavigationCommand(preset: 1, scene: 1, expectedLocation: 96),
            AM4NavigationCommand(footswitchMode: .effects, expectedLocation: 96),
            AM4NavigationCommand(footswitchMode: .scenes, expectedScene: 4, expectedLocation: 96),
            AM4NavigationCommand(scene: 2, footswitchMode: .effects, expectedScene: 2, expectedLocation: 96),
            AM4NavigationCommand(expectedLocation: 96)
        ] {
            XCTAssertFalse(command.isValid)
            XCTAssertNil(AM4Message.navigationWrite(command))
            XCTAssertFalse(command.isConfirmed(location: 96, scene: 1))
        }
    }
}
