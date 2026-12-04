import Foundation
import MultipeerConnectivity
import Observation
import UIKit

/// Workout sent by the friend who hosts a two-phone session.
struct CrewPlan: Codable, Equatable {
    var hostName: String
    var workoutName: String
    var isOptional: Bool
    var exercises: [PlannedExercise]
    var targetMinutes: Int?
}

/// Live progress of a friend training on their own iPhone.
struct CrewStatus: Codable, Equatable, Identifiable {
    var name: String
    var doneSets: Int
    var allSets: Int
    var volume: Double
    var exercise: String
    var lastSet: String
    var prs: Int
    var finished: Bool
    var updated: Date
    var id: String { name }
}

private enum CrewMessage: Codable {
    case status(CrewStatus)
    case event(String)
}

/// Two iPhones side by side, no internet needed (Wi-Fi / Bluetooth via MultipeerConnectivity).
@Observable
final class CrewLink: NSObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    static let shared = CrewLink()
    static let serviceType = "jarvis-crew"

    struct Invitation: Identifiable {
        let id = UUID()
        let from: String
        let plan: CrewPlan
        let respond: (Bool) -> Void
    }

    private(set) var running = false
    private(set) var nearby: [MCPeerID] = []
    private(set) var connected: [String] = []
    private(set) var statuses: [String: CrewStatus] = [:]
    var invitation: Invitation?
    /// Plan the user accepted: the workout tab starts it.
    var acceptedPlan: CrewPlan?
    var lastEvent: String?

    @ObservationIgnored private var peer: MCPeerID?
    @ObservationIgnored private var session: MCSession?
    @ObservationIgnored private var advertiser: MCNearbyServiceAdvertiser?
    @ObservationIgnored private var browser: MCNearbyServiceBrowser?

    var isConnected: Bool { !connected.isEmpty }

    func start(name: String) {
        guard !running else { return }
        let display = String((name.isEmpty ? UIDevice.current.name : name).prefix(40))
        let p = MCPeerID(displayName: display)
        let s = MCSession(peer: p, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        let adv = MCNearbyServiceAdvertiser(peer: p, discoveryInfo: ["app": "jarvis"], serviceType: Self.serviceType)
        adv.delegate = self
        let br = MCNearbyServiceBrowser(peer: p, serviceType: Self.serviceType)
        br.delegate = self
        peer = p; session = s; advertiser = adv; browser = br
        adv.startAdvertisingPeer()
        br.startBrowsingForPeers()
        running = true
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil; browser = nil; session = nil; peer = nil
        running = false
        nearby = []
        connected = []
        statuses = [:]
        invitation = nil
    }

    func invite(_ peer: MCPeerID, plan: CrewPlan) {
        guard let session, let browser else { return }
        browser.invitePeer(peer, to: session, withContext: try? JSONEncoder().encode(plan), timeout: 45)
    }

    func broadcast(_ status: CrewStatus) {
        send(.status(status))
    }

    func announce(_ text: String) {
        send(.event(text))
    }

    private func send(_ message: CrewMessage) {
        guard let session, !session.connectedPeers.isEmpty, let data = try? JSONEncoder().encode(message) else { return }
        try? session.send(data, toPeers: session.connectedPeers, with: .reliable)
    }

    // MARK: MCSessionDelegate

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let names = session.connectedPeers.map(\.displayName)
        DispatchQueue.main.async {
            self.connected = names
            if state == .notConnected { self.statuses[peerID.displayName]?.updated = .distantPast }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let message = try? JSONDecoder().decode(CrewMessage.self, from: data) else { return }
        DispatchQueue.main.async {
            switch message {
            case .status(let s): self.statuses[s.name] = s
            case .event(let text):
                self.lastEvent = text
                VoiceCoach.shared.say(text)
            }
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    // MARK: Advertiser (someone invites us)

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        guard let context, let plan = try? JSONDecoder().decode(CrewPlan.self, from: context) else {
            invitationHandler(false, nil)
            return
        }
        DispatchQueue.main.async {
            self.invitation = Invitation(from: peerID.displayName, plan: plan) { [weak self] ok in
                invitationHandler(ok, ok ? self?.session : nil)
                if ok { self?.acceptedPlan = plan }
                self?.invitation = nil
            }
        }
    }

    // MARK: Browser

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            if !self.nearby.contains(peerID) { self.nearby.append(peerID) }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.nearby.removeAll { $0 == peerID } }
    }
}
