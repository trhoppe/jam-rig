import JamDesignKit
import SwiftUI

public struct AM4SongCapture: Sendable {
    public let preset: Int
    public let scene: Int
    public let presetName: String
    public let sceneName: String
}

/// Publishes presentation changes only. Frequent MIDI state updates are observed
/// inside the remote screen, not by the jam workspace or its chord chart.
@MainActor public final class AM4RemoteSession: ObservableObject {
    @Published public private(set) var isPresented = false
    let connection = AM4Connection()
    private let connectAutomatically: Bool
    private var applicationActive = true
    public func setApplicationActive(_ active: Bool) {
        applicationActive = active; connection.pollingEnabled = active && isPresented
        if active && isPresented && connectAutomatically { connection.start() }
    }
    public init(connectAutomatically: Bool = true) {
        self.connectAutomatically = connectAutomatically
        connection.pollingEnabled = false
    }
    private static let preloadCatalogs = Task.detached(priority: .utility) {
        _ = AM4AmpCatalog.shared
        _ = AM4EffectsCatalog.shared
        _ = AM4AmpLibrary.shared
        _ = AM4EffectsLibrary.shared
    }

    public func present() {
        _ = Self.preloadCatalogs
        connection.pollingEnabled = applicationActive
        isPresented = true
        if connectAutomatically && applicationActive { connection.start() }
    }
    public func dismiss() {
        // Do not disconnect: a command already sent must finish its verification.
        connection.pollingEnabled = false
        connection.clearPageSubscriptions()
        isPresented = false
    }
    public func captureSongSetup() async throws -> AM4SongCapture {
        try await connection.prepareSongAccess()
        return try await connection.readSongSetup()
    }

    public func recallSongSetup(preset: Int, scene: Int, mode: AM4FootswitchMode) async throws {
        guard (0..<104).contains(preset), (0..<4).contains(scene) else {
            throw AM4Connection.ConnectionError.message("The song’s AM4 preset or scene is invalid.")
        }
        guard applicationActive else { throw CancellationError() }
        try await connection.prepareSongAccess()
        guard applicationActive else { throw CancellationError() }
        guard let current = connection.location else {
            throw AM4Connection.ConnectionError.message("Connect the AM4 over USB and try again.")
        }
        // Check the live location even when the cached preset matches. A
        // physical footswitch may have changed it while Remote was closed.
        try await connection.navigate(AM4NavigationCommand(preset: preset, expectedLocation: current))
        guard applicationActive else { throw CancellationError() }
        try await connection.navigate(AM4NavigationCommand(scene: scene, expectedLocation: preset))
        guard applicationActive else { throw CancellationError() }
        try await connection.navigate(AM4NavigationCommand(footswitchMode: mode, expectedScene: scene, expectedLocation: preset))
    }

    public func stop() { connection.stop() }
}

/// Full-app overlay, like the song editor. Its Close control is always outside
/// the remote's preset navigation and block editors.
@MainActor public struct AM4RemoteScreen: View {
    @ObservedObject private var session: AM4RemoteSession
    public init(session: AM4RemoteSession) { self.session = session }
    public var body: some View {
        VStack(spacing: 0) {
            JamScreenHeader("AM4 Remote", icon: "slider.horizontal.3", closeOnEscape: false, close: { session.dismiss() })
            Divider()
            AM4RemoteView(midi: session.connection)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(JamDesign.ground)
        .foregroundStyle(JamDesign.text).tint(JamDesign.accent)
        .preferredColorScheme(.dark)
    }
}
