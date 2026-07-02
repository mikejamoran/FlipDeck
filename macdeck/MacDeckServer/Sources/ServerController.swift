import Foundation
import Network
import MacDeckKit

/// Wires the listener, trust store, and per-client session together and
/// reflects everything into `AppState` for the menu-bar UI.
final class ServerController {
    private let appState: AppState
    private let listenerService = ListenerService()
    private let trustStore = TrustStore()
    private let pinManager = PinManager()
    private let inputInjector = InputInjector()
    /// Written from the listener queue (accept) and whatever queue a
    /// session dies on (peer/keepalive/capture) — always via sessionLock.
    private let sessionLock = NSLock()
    private var activeSession: ServerSession?

    init(appState: AppState) {
        self.appState = appState
        listenerService.delegate = self
    }

    func start() {
        // Fire the TCC prompts up front so streaming works when the first
        // client arrives. Screen Recording requires a relaunch after grant.
        if !Permissions.hasScreenRecording {
            Permissions.requestScreenRecording()
        }
        if !Permissions.hasAccessibility {
            Permissions.requestAccessibility()
        }
        listenerService.start()
        DispatchQueue.main.async {
            self.appState.refreshPermissions()
            self.appState.trustedDevices = self.trustStore.devices
        }
    }

    func revokeDevice(_ id: UUID) {
        trustStore.revoke(deviceID: id)
        DispatchQueue.main.async {
            self.appState.trustedDevices = self.trustStore.devices
        }
    }

    func disconnectClient() {
        sessionLock.lock()
        let session = activeSession
        sessionLock.unlock()
        session?.close(sendDisconnect: true, reason: .serverShutdown)
    }
}

extension ServerController: ListenerServiceDelegate {
    func listener(_ service: ListenerService, didAccept connection: NWConnection) {
        let session = ServerSession(connection: connection,
                                    trustStore: trustStore,
                                    pinManager: pinManager,
                                    inputInjector: inputInjector,
                                    serverName: service.serviceName)
        session.delegate = self

        sessionLock.lock()
        let busy = activeSession != nil
        if !busy {
            activeSession = session
        }
        sessionLock.unlock()

        if busy {
            ServerSession.refuse(connection: connection, serverName: service.serviceName)
            return
        }
        session.start()
    }

    func listener(_ service: ListenerService, didChangeState description: String) {
        DispatchQueue.main.async {
            self.appState.listenerStatus = description
        }
    }
}

extension ServerController: ServerSessionDelegate {
    func session(_ session: ServerSession, needsPinDisplay pin: String, deviceName: String) {
        DispatchQueue.main.async {
            self.appState.connection = .pairing(pin: pin, deviceName: deviceName)
        }
    }

    func session(_ session: ServerSession, clientAuthenticated deviceName: String) {
        DispatchQueue.main.async {
            self.appState.connection = .connected(deviceName: deviceName)
            self.appState.trustedDevices = self.trustStore.devices
        }
    }

    func sessionEnded(_ session: ServerSession) {
        sessionLock.lock()
        let wasActive = activeSession === session
        if wasActive {
            activeSession = nil
        }
        sessionLock.unlock()
        guard wasActive else { return }
        DispatchQueue.main.async {
            self.appState.connection = .idle
        }
    }
}
