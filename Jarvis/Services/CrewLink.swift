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

/// What an invitation carries: a new workout, or "reconnect us" during a workout already started together.
private struct CrewInvite: Codable {
    var plan: CrewPlan?
    var rejoin = false
}

/// Two iPhones side by side, no internet needed (Wi-Fi / Bluetooth via MultipeerConnectivity).
///
/// iOS cuts the link as soon as an iPhone is locked or Titan goes to the background (between two sets, often).
/// So during a workout together, each phone searches again when Titan comes back, and the two phones reconnect
/// by themselves, without a new invitation.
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

    enum PeerState: Equatable { case inviting, connecting, connected, declined, lost }

    private(set) var running = false
    /// Titan phones nearby, by name.
    private(set) var nearby: [String] = []
    private(set) var connected: [String] = []
    /// Live progress of each friend, by the name their phone shows.
    private(set) var statuses: [String: CrewStatus] = [:]
    private(set) var states: [String: PeerState] = [:]
    /// Why nothing is found (local network refused…), in plain French.
    private(set) var problem: String?
    var invitation: Invitation?
    /// Plan the user accepted: the workout tab starts it.
    var acceptedPlan: CrewPlan?
    var lastEvent: String?
    /// The friends of the workout in progress: reconnected automatically.
    private(set) var partners: Set<String> = []

    /// The name this phone shows to the others.
    private(set) var myName = ""

    @ObservationIgnored private var peer: MCPeerID?
    @ObservationIgnored private var session: MCSession?
    @ObservationIgnored private var advertiser: MCNearbyServiceAdvertiser?
    @ObservationIgnored private var browser: MCNearbyServiceBrowser?
    @ObservationIgnored private var peers: [String: MCPeerID] = [:]
    @ObservationIgnored private var lastStatus: CrewStatus?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    var isConnected: Bool { !connected.isEmpty }

    override init() {
        super.init()
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            self?.comeBack()
        })
    }

    /// The name shown to the other phone: the profile name, or a stable "Athlète 1234" (iOS hides the iPhone's own name).
    static func displayName(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return String(trimmed.prefix(30)) }
        let key = "titan.crew.anonymous"
        if let saved = UserDefaults.standard.string(forKey: key) { return saved }
        let made = "Athlète \(Int.random(in: 1000...9999))"
        UserDefaults.standard.set(made, forKey: key)
        return made
    }

    func start(name: String) {
        let display = Self.displayName(for: name)
        if running {
            if display == myName { return }
            tearDown()
        }
        myName = display
        UserDefaults.standard.set(display, forKey: "titan.crew.myName")
        let p = MCPeerID(displayName: display)
        // No encryption: nothing sensitive goes through, and the "required" mode makes some connections fail.
        let s = MCSession(peer: p, securityIdentity: nil, encryptionPreference: .none)
        s.delegate = self
        let adv = MCNearbyServiceAdvertiser(peer: p, discoveryInfo: ["app": "titan"], serviceType: Self.serviceType)
        adv.delegate = self
        let br = MCNearbyServiceBrowser(peer: p, serviceType: Self.serviceType)
        br.delegate = self
        peer = p; session = s; advertiser = adv; browser = br
        adv.startAdvertisingPeer()
        br.startBrowsingForPeers()
        running = true
        problem = nil
    }

    /// Stops everything (end of the workout, or leaving the screen).
    func stop() {
        tearDown()
        nearby = []
        connected = []
        statuses = [:]
        states = [:]
        partners = []
        invitation = nil
        problem = nil
        lastStatus = nil
    }

    /// A workout together has started (or Titan relaunched in the middle of one): keep these friends connected.
    func keepConnected(with names: [String], myName name: String?) {
        partners = Set(names)
        guard !names.isEmpty else { return }
        start(name: name ?? UserDefaults.standard.string(forKey: "titan.crew.myName") ?? "")
        for n in names where !connected.contains(n) { reconnect(n) }
    }

    private func tearDown() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil; browser = nil; session = nil; peer = nil
        peers = [:]
        running = false
    }

    /// New session, same friends and same progress shown.
    private func restart() {
        let name = myName
        tearDown()
        nearby = []
        connected = []
        start(name: name)
    }

    /// Back from the lock screen: the old link is dead, search again and reconnect.
    private func comeBack() {
        guard !partners.isEmpty else { return }
        restart()
    }

    func invite(_ name: String, plan: CrewPlan) {
        guard let session, let browser, let p = peers[name] else { return }
        states[name] = .inviting
        let context = try? JSONEncoder().encode(CrewInvite(plan: plan))
        browser.invitePeer(p, to: session, withContext: context, timeout: 60)
    }

    /// Only one of the two phones invites (the one whose name comes first), so they don't invite each other at once.
    private func reconnect(_ name: String) {
        guard partners.contains(name), !connected.contains(name), myName < name || myName == name,
              let session, let browser, let p = peers[name] else { return }
        states[name] = .connecting
        browser.invitePeer(p, to: session, withContext: try? JSONEncoder().encode(CrewInvite(rejoin: true)), timeout: 20)
    }

    func broadcast(_ status: CrewStatus) {
        lastStatus = status
        send(.status(status))
    }

    func announce(_ text: String) {
        send(.event(text))
    }

    private func send(_ message: CrewMessage, to targets: [MCPeerID]? = nil) {
        guard let session, !session.connectedPeers.isEmpty, let data = try? JSONEncoder().encode(message) else { return }
        try? session.send(data, toPeers: targets ?? session.connectedPeers, with: .reliable)
    }

    // MARK: MCSessionDelegate

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        let names = session.connectedPeers.map(\.displayName)
        let name = peerID.displayName
        DispatchQueue.main.async {
            guard session === self.session else { return }
            self.connected = names
            switch state {
            case .connected:
                self.states[name] = .connected
                // Bring the friend up to date at once.
                if let s = self.lastStatus { self.send(.status(s), to: [peerID]) }
            case .connecting:
                if self.states[name] != .inviting { self.states[name] = .connecting }
            case .notConnected:
                let was = self.states[name]
                self.states[name] = was == .inviting ? .declined : .lost
                if self.partners.contains(name) {
                    // Try again a little later (the friend may just be locking their phone).
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.reconnect(name) }
                }
            @unknown default: break
            }
        }
    }

    /// Accept the other phone's certificate (without it, some connections never finish).
    func session(_ session: MCSession, didReceiveCertificate certificate: [Any]?, fromPeer peerID: MCPeerID,
                 certificateHandler: @escaping (Bool) -> Void) {
        certificateHandler(true)
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let message = try? JSONDecoder().decode(CrewMessage.self, from: data) else { return }
        let name = peerID.displayName
        DispatchQueue.main.async {
            switch message {
            case .status(var s):
                s.name = name
                self.statuses[name] = s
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
        let invite = context.flatMap { try? JSONDecoder().decode(CrewInvite.self, from: $0) }
        let name = peerID.displayName
        DispatchQueue.main.async {
            guard let invite, let session = self.session else {
                invitationHandler(false, nil)
                return
            }
            if invite.rejoin {
                // A friend of the workout in progress: reconnect without asking.
                let ok = self.partners.contains(name)
                invitationHandler(ok, ok ? session : nil)
                return
            }
            guard let plan = invite.plan else {
                invitationHandler(false, nil)
                return
            }
            self.invitation = Invitation(from: name, plan: plan) { [weak self] ok in
                invitationHandler(ok, ok ? self?.session : nil)
                if ok {
                    self?.acceptedPlan = plan
                    self?.partners.insert(name)
                }
                self?.invitation = nil
            }
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        DispatchQueue.main.async { self.problem = Self.localNetworkHelp }
    }

    // MARK: Browser

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        let name = peerID.displayName
        DispatchQueue.main.async {
            guard browser === self.browser else { return }
            self.peers[name] = peerID
            if !self.nearby.contains(name) { self.nearby.append(name) }
            self.problem = nil
            self.reconnect(name)
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        let name = peerID.displayName
        DispatchQueue.main.async {
            guard browser === self.browser, self.peers[name] == peerID else { return }
            self.peers[name] = nil
            self.nearby.removeAll { $0 == name }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        DispatchQueue.main.async { self.problem = Self.localNetworkHelp }
    }

    static let localNetworkHelp = "Titan n'a pas accès au réseau local. Sur les deux iPhone : Réglages › Titan › active « Réseau local », avec le Wi-Fi et le Bluetooth allumés."
}
