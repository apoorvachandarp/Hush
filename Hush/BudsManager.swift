// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import CoreBluetooth

enum BudSide: String, CaseIterable, Identifiable {
    case left = "Left", right = "Right", chargingCase = "Case"
    var id: String { rawValue }
}

/// How close an earbud is, from its smoothed Bluetooth signal strength (RSSI).
enum Proximity {
    case unknown, veryFar, far, near, here

    init(rssi: Double?) {
        guard let r = rssi else { self = .unknown; return }
        switch r {
        case (-56)...: self = .here
        case (-68)...: self = .near
        case (-80)...: self = .far
        default: self = .veryFar
        }
    }

    var label: String {
        switch self {
        case .unknown: return "Not in range"
        case .veryFar: return "Very far"
        case .far: return "Far away"
        case .near: return "Nearby"
        case .here: return "Right here"
        }
    }

    var hint: String {
        switch self {
        case .unknown: return "Out of range, or in a closed case"
        case .veryFar: return "The signal is very weak. Try another room"
        case .far: return "Keep walking, the signal is weak"
        case .near: return "Warmer. Try the next room"
        case .here: return "Within arm's reach. Play a sound to be sure"
        }
    }
}

/// Talks to Galaxy Buds over Bluetooth Low Energy.
///
/// What works on iPhone (found by testing on an iPhone 13):
/// - iOS hides the Buds' connectable signal from apps while the Buds are paired to the iPhone.
///   So the first connection happens once, during setup, with the Buds forgotten in Settings.
/// - The app saves the Buds' Bluetooth ID. After the Buds are paired for audio again, the app
///   reconnects by that ID without needing to see them advertise.
/// - iOS's own auto-reconnect is slow; touching the peripheral (a small read) makes it retry,
///   so the app nudges every few seconds while reconnecting.
final class BudsManager: NSObject, ObservableObject {
    static let shared = BudsManager()

    static let vendorService = CBUUID(string: "A7A473E9-19C6-491B-AEA6-7EA92B8F043A")
    static let writeChar = CBUUID(string: "A7A48311-19C6-491B-AEA6-7EA92B8F043A")
    static let notifyChar = CBUUID(string: "A7A48322-19C6-491B-AEA6-7EA92B8F043A")
    static let batteryService = CBUUID(string: "180F")
    static let batteryLevelChar = CBUUID(string: "2A19")
    static let presentationFormat = CBUUID(string: "2904")
    static let deviceInfoService = CBUUID(string: "180A")
    static let manufacturerChar = CBUUID(string: "2A29")

    enum Status: Equatable {
        case starting, bluetoothOff, unauthorized, needsSetup, reconnecting, connected

        var text: String {
            switch self {
            case .starting: return "Starting"
            case .bluetoothOff: return "Bluetooth off"
            case .unauthorized: return "Bluetooth not allowed"
            case .needsSetup: return "Set up"
            case .reconnecting: return "Connecting"
            case .connected: return "Connected"
            }
        }
    }

    enum SetupPhase { case idle, searching, found }

    @Published private(set) var status: Status = .starting
    @Published private(set) var setupPhase: SetupPhase = .idle
    @Published private(set) var hasSavedBuds: Bool
    @Published private(set) var battery: [BudSide: Int] = [:]
    /// The last mode the app set. The buds don't report mode changes over this channel yet.
    @Published private(set) var mode: NoiseMode
    @Published private(set) var equalizer: EQPreset
    @Published private(set) var spatialAudio: Bool
    @Published private(set) var signal: [BudSide: Double] = [:]
    @Published private(set) var lastSeen: Date?
    @Published private(set) var isRinging = false
    /// Noise cancelling strength, 0–4 (shown as 1–5).
    @Published private(set) var ancLevel: Int
    /// Ambient sound level, 0–4 (shown as 1–5).
    @Published private(set) var ambientLevel: Int
    /// From the buds' status messages (0x60). Empty until the buds send one.
    @Published private(set) var charging: Set<BudSide> = []
    @Published private(set) var worn: [BudSide: Bool] = [:]
    /// True once the buds have sent a status message over this connection.
    @Published private(set) var hasLiveStatus = false

    /// Turn on while the Find screen is open: reads signal strength every second.
    @Published var tracksProximity = false {
        didSet { if tracksProximity != oldValue { updateRSSITimer() } }
    }

    var isReady: Bool { writableBud != nil }

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var writeChars: [UUID: CBCharacteristic] = [:]
    private var nudgeChars: [UUID: CBCharacteristic] = [:]
    private var batterySides: [ObjectIdentifier: BudSide] = [:]
    private var peripheralSides: [UUID: BudSide] = [:]
    private var reconnectTimers: [UUID: Timer] = [:]
    private var rssiTimer: Timer?
    private var ringTimer: Timer?

    private static let savedKey = "budIDs"

    override init() {
        let d = UserDefaults.standard
        // Bring over the Buds the Debug tab connected to during testing.
        let merged = Array(Set((d.stringArray(forKey: Self.savedKey) ?? []) + (d.stringArray(forKey: "debugIDs") ?? [])))
        d.set(merged, forKey: Self.savedKey)
        hasSavedBuds = !merged.isEmpty
        mode = NoiseMode(rawValue: UInt8(clamping: d.integer(forKey: "mode"))) ?? .off
        equalizer = EQPreset(rawValue: UInt8(clamping: d.integer(forKey: "eq"))) ?? .off
        spatialAudio = d.bool(forKey: "spatial")
        ancLevel = d.object(forKey: "ancLevel") as? Int ?? 2
        ambientLevel = d.object(forKey: "ambientLevel") as? Int ?? 2
        super.init()
        #if targetEnvironment(simulator)
        // Screenshot helper: -fakeSignal "50,85" sets left/right signal strength to -50/-85 dBm.
        if let f = d.string(forKey: "fakeSignal")?.split(separator: ",").compactMap({ Double($0).map { -$0 } }), f.count == 2 {
            signal = [.left: f[0], .right: f[1]]
        }
        // -fakeBattery "82,79c,12": left, right, case; a trailing c marks charging.
        if let parts = d.string(forKey: "fakeBattery")?.split(separator: ","), parts.count == 3 {
            for (side, raw) in zip(BudSide.allCases, parts) {
                if let v = Int(raw.filter(\.isNumber)) { battery[side] = v }
                if raw.hasSuffix("c") { charging.insert(side) }
            }
        }
        #endif
    }

    func startBluetooth() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main,
                                   options: [CBCentralManagerOptionRestoreIdentifierKey: "hush.central"])
    }

    static func isGalaxyBuds(_ name: String?) -> Bool {
        guard let name else { return false }
        return name.range(of: #"Buds\d|Galaxy Buds"#, options: .regularExpression) != nil
    }

    // MARK: Setup

    /// Step 2 of setup: with the Buds forgotten in iOS Settings, look for their connectable signal.
    func beginSetup() {
        startBluetooth()
        setupPhase = .searching
        guard central.state == .poweredOn else { return }
        central.stopScan()
        central.scanForPeripherals(withServices: nil, options: nil)
    }

    func cancelSetup() {
        if setupPhase == .searching { central?.stopScan() }
        setupPhase = .idle
    }

    func forgetSavedBuds() {
        for p in peripherals.values { central.cancelPeripheralConnection(p) }
        reconnectTimers.values.forEach { $0.invalidate() }
        reconnectTimers.removeAll()
        peripherals.removeAll()
        writeChars.removeAll()
        battery.removeAll()
        UserDefaults.standard.removeObject(forKey: Self.savedKey)
        UserDefaults.standard.removeObject(forKey: "debugIDs")
        hasSavedBuds = false
        updateStatus()
    }

    // MARK: Commands

    @discardableResult
    func setMode(_ newMode: NoiseMode) -> Bool {
        guard send(.noiseControls, [newMode.rawValue]) else { return false }
        mode = newMode
        UserDefaults.standard.set(Int(newMode.rawValue), forKey: "mode")
        return true
    }

    @discardableResult
    func setEqualizer(_ preset: EQPreset) -> Bool {
        guard send(.equalizer, [preset.rawValue]) else { return false }
        customSlotSelected = false
        equalizer = preset
        UserDefaults.standard.set(Int(preset.rawValue), forKey: "eq")
        return true
    }

    // MARK: Custom equalizer
    // Samsung's app selects the buds' Custom slot (preset 6), then sends all 9 bands with 0x89:
    // [9, b62, b125, …, b16k], each a signed byte −10…+10, at most every 200 ms while dragging.

    private var customSlotSelected = false
    private var pendingCurve: [Int]?
    private var curveCoolingDown = false

    /// Sends a custom curve to the buds. Returns false when no bud is reachable.
    @discardableResult
    func setCustomEqualizer(_ gains: [Int]) -> Bool {
        guard central != nil, writableBud != nil, gains.count == 9 else { return false }
        if !customSlotSelected {
            guard send(.equalizer, [6]) else { return false }
            customSlotSelected = true
        }
        pendingCurve = gains
        if !curveCoolingDown { flushCurve() }
        return true
    }

    private func flushCurve() {
        guard let g = pendingCurve else { return }
        pendingCurve = nil
        send(.customEqualizer, [9] + g.map { UInt8(bitPattern: Int8(clamping: min(max($0, -10), 10))) })
        curveCoolingDown = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self else { return }
            self.curveCoolingDown = false
            if self.pendingCurve != nil { self.flushCurve() }
        }
    }

    @discardableResult
    func setSpatialAudio(_ on: Bool) -> Bool {
        guard send(.spatialAudio, [on ? 1 : 0, 0]) else { return false }   // [360, head tracking]
        spatialAudio = on
        UserDefaults.standard.set(on, forKey: "spatial")
        return true
    }

    @discardableResult
    func setAncLevel(_ level: Int) -> Bool {
        let l = min(4, max(0, level))
        guard send(.ancLevel, [UInt8(l)]) else { return false }
        ancLevel = l
        UserDefaults.standard.set(l, forKey: "ancLevel")
        return true
    }

    @discardableResult
    func setAmbientLevel(_ level: Int) -> Bool {
        let l = min(4, max(0, level))
        guard send(.ambientLevel, [UInt8(l)]) else { return false }
        ambientLevel = l
        UserDefaults.standard.set(l, forKey: "ambientLevel")
        return true
    }

    /// Plays the loud find sound. Stops by itself after a minute.
    @discardableResult
    func startRinging() -> Bool {
        guard send(.findStart) else { return false }
        isRinging = true
        ringTimer?.invalidate()
        ringTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: false) { [weak self] _ in self?.stopRinging() }
        return true
    }

    func stopRinging() {
        ringTimer?.invalidate()
        ringTimer = nil
        send(.findStop)
        isRinging = false
    }

    /// For Siri / Shortcuts: the app may have just launched, so give Bluetooth a moment.
    func waitUntilReady(timeout: TimeInterval = 10) async -> Bool {
        await MainActor.run { self.startBluetooth() }
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if await MainActor.run(body: { self.isReady }) { return true }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return await MainActor.run { self.isReady }
    }

    // MARK: Connection

    private var writableBud: (CBPeripheral, CBCharacteristic)? {
        for (id, ch) in writeChars {
            if let p = peripherals[id], p.state == .connected { return (p, ch) }
        }
        return nil
    }

    @discardableResult
    private func send(_ id: MsgID, _ payload: [UInt8] = []) -> Bool {
        guard central != nil, let (p, ch) = writableBud else { return false }
        let type: CBCharacteristicWriteType = ch.properties.contains(.write) ? .withResponse : .withoutResponse
        p.writeValue(BudsPacket.encode(id.rawValue, payload), for: ch, type: type)
        return true
    }

    private func save(_ p: CBPeripheral) {
        var ids = UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []
        if !ids.contains(p.identifier.uuidString) {
            ids.append(p.identifier.uuidString)
            UserDefaults.standard.set(ids, forKey: Self.savedKey)
        }
        hasSavedBuds = true
    }

    private func connect(_ p: CBPeripheral) {
        if peripherals[p.identifier] == nil {
            peripherals[p.identifier] = p
            p.delegate = self
        }
        switch p.state {
        case .disconnected:
            central.connect(p, options: [CBConnectPeripheralOptionNotifyOnDisconnectionKey: true,
                                         CBConnectPeripheralOptionEnableAutoReconnect: true])
        case .connected:
            p.discoverServices([Self.vendorService, Self.batteryService, Self.deviceInfoService])
        default:
            break
        }
    }

    private func reconnectSaved() {
        let ids = (UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []).compactMap(UUID.init(uuidString:))
        let buds = central.retrievePeripherals(withIdentifiers: ids).filter { Self.isGalaxyBuds($0.name) }
        UserDefaults.standard.set(buds.map(\.identifier.uuidString), forKey: Self.savedKey)
        hasSavedBuds = !buds.isEmpty
        buds.forEach(startReconnecting)
        updateStatus()
    }

    /// Connect now, and nudge every 4 s until connected.
    private func startReconnecting(_ p: CBPeripheral) {
        reconnectTimers[p.identifier]?.invalidate()
        connect(p)
        var tries = 0
        reconnectTimers[p.identifier] = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            tries += 1
            if p.state == .connected || self.peripherals[p.identifier] == nil {
                t.invalidate()
                self.reconnectTimers[p.identifier] = nil
                return
            }
            if p.state == .disconnected { self.connect(p) }
            if let ch = self.nudgeChars[p.identifier] { p.readValue(for: ch) }
            if tries > 450 { t.invalidate(); self.reconnectTimers[p.identifier] = nil }   // stop after ~30 min
        }
    }

    private func updateStatus() {
        guard central != nil else { status = hasSavedBuds ? .starting : .needsSetup; return }
        switch central.state {
        case .poweredOn:
            if isReady { status = .connected }
            else { status = hasSavedBuds ? .reconnecting : .needsSetup }
        case .poweredOff: status = .bluetoothOff
        case .unauthorized: status = .unauthorized
        default: status = .starting
        }
    }

    private func updateRSSITimer() {
        rssiTimer?.invalidate()
        rssiTimer = nil
        if !tracksProximity { signal = [:]; return }
        rssiTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.peripherals.values.filter { $0.state == .connected }.forEach { $0.readRSSI() }
        }
    }

    private static func side(fromPresentationFormat data: Data) -> BudSide? {
        let b = [UInt8](data)
        guard b.count >= 7 else { return nil }
        switch UInt16(b[5]) | (UInt16(b[6]) << 8) {
        case 0x010D: return .left
        case 0x010E: return .right
        case 0x0110: return .chargingCase
        default: return nil
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BudsManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state == .poweredOn {
            reconnectSaved()
            if setupPhase == .searching { beginSetup() }
        }
        updateStatus()
    }

    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        for p in dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? [] {
            peripherals[p.identifier] = p
            p.delegate = self
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any], rssi: NSNumber) {
        guard setupPhase == .searching, peripherals[p.identifier] == nil else { return }
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        let connectable = (ad[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let services = (ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let mfg = ad[CBAdvertisementDataManufacturerDataKey] as? Data ?? Data()
        let earbudSignal = services.contains(CBUUID(string: "184E")) || name.hasSuffix(" LE")
            || mfg.starts(with: [0x75, 0x00, 0x02, 0x09])
        if connectable, Self.isGalaxyBuds(name), earbudSignal { connect(p) }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        reconnectTimers[p.identifier]?.invalidate()
        reconnectTimers[p.identifier] = nil
        p.discoverServices([Self.vendorService, Self.batteryService, Self.deviceInfoService])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        startReconnecting(p)
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral,
                        timestamp: CFAbsoluteTime, isReconnecting: Bool, error: Error?) {
        writeChars[p.identifier] = nil
        lastSeen = Date()
        if writableBud == nil { hasLiveStatus = false; charging = []; worn = [:] }
        if let side = peripheralSides[p.identifier] { signal[side] = nil }
        updateStatus()
        if peripherals[p.identifier] != nil, error != nil { startReconnecting(p) }
    }
}

// MARK: - CBPeripheralDelegate

extension BudsManager: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] {
            switch s.uuid {
            case Self.vendorService: p.discoverCharacteristics([Self.writeChar, Self.notifyChar], for: s)
            case Self.batteryService: p.discoverCharacteristics([Self.batteryLevelChar], for: s)
            case Self.deviceInfoService: p.discoverCharacteristics([Self.manufacturerChar], for: s)
            default: break
            }
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for ch in s.characteristics ?? [] {
            switch ch.uuid {
            case Self.writeChar:
                writeChars[p.identifier] = ch
                save(p)
                // Introduce ourselves; the buds answer with their full status (0x61).
                p.writeValue(BudsPacket.encode(MsgID.managerInfo.rawValue, [0x01, 0x01, 0x22]), for: ch,
                             type: ch.properties.contains(.write) ? .withResponse : .withoutResponse)
                if setupPhase == .searching {
                    central.stopScan()
                    setupPhase = .found
                }
                updateStatus()
            case Self.notifyChar:
                p.setNotifyValue(true, for: ch)
            case Self.batteryLevelChar:
                p.discoverDescriptors(for: ch)
                p.setNotifyValue(true, for: ch)
                p.readValue(for: ch)
            case Self.manufacturerChar:
                nudgeChars[p.identifier] = ch
            default:
                break
            }
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverDescriptorsFor ch: CBCharacteristic, error: Error?) {
        for d in ch.descriptors ?? [] where d.uuid == Self.presentationFormat { p.readValue(for: d) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor d: CBDescriptor, error: Error?) {
        guard d.uuid == Self.presentationFormat, let ch = d.characteristic,
              let data = d.value as? Data, let side = Self.side(fromPresentationFormat: data) else { return }
        batterySides[ObjectIdentifier(ch)] = side
        if side != .chargingCase { peripheralSides[p.identifier] = side }
        if let v = ch.value?.first { battery[side] = Int(v) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        if ch.uuid == Self.notifyChar, let value = ch.value {
            if let m = BudsPacket.decode(value) { handle(m) }
            return
        }
        guard ch.uuid == Self.batteryLevelChar, !hasLiveStatus, let v = ch.value?.first,
              let side = batterySides[ObjectIdentifier(ch)] else { return }
        battery[side] = Int(v)
    }

    /// Messages the buds send on their own.
    private func handle(_ m: BudsPacket.Message) {
        let b = m.payload
        print("[Hush] recv 0x\(String(format: "%02X", m.id)) \(b.map { String(format: "%02X", $0) }.joined(separator: " "))")
        func level(_ v: UInt8) -> Int? { v <= 100 ? Int(v) : nil }   // 101+ = unknown
        switch m.id {
        case MsgID.statusUpdated.rawValue where b.count >= 8:
            // revision, battery L, battery R, coupled, primary, placement, battery case, charging flags
            applyBattery(left: level(b[1]), right: level(b[2]), case: level(b[6]), placement: b[5])
            charging = Set([(b[7] & 0x10 != 0) ? BudSide.left : nil,
                            (b[7] & 0x04 != 0) ? BudSide.right : nil,
                            (b[7] & 0x01 != 0) ? BudSide.chargingCase : nil].compactMap { $0 })
        case MsgID.extendedStatus.rawValue where b.count >= 8:
            // revision, ear type, battery L, battery R, coupled, primary, placement, battery case, …
            applyBattery(left: level(b[2]), right: level(b[3]), case: level(b[7]), placement: b[6])
        default:
            break
        }
    }

    private func applyBattery(left: Int?, right: Int?, case caseLevel: Int?, placement: UInt8) {
        hasLiveStatus = true
        battery[.left] = left
        battery[.right] = right
        battery[.chargingCase] = caseLevel
        // Placement: high nibble left, low nibble right; 1 = in the ear.
        worn = [.left: placement >> 4 == 1, .right: placement & 0x0F == 1]
    }

    func peripheral(_ p: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil, let side = peripheralSides[p.identifier] else { return }
        let r = RSSI.doubleValue
        guard r < 0, r > -110 else { return }
        signal[side] = (signal[side] ?? r) * 0.7 + r * 0.3
    }
}
