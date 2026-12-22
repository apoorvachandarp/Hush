// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import Foundation
import CoreBluetooth

/// A test bench for finding out how (and whether) an iPhone can reach the Buds' control channel.
/// Every Bluetooth event is logged, on screen and to the console.
final class DebugLab: NSObject, ObservableObject {
    static let shared = DebugLab()

    struct Entry: Identifiable {
        let id = UUID()
        let time: Date
        let kind: Kind
        let text: String
    }

    enum Kind: String {
        case info = "INFO", adv = "SEEN", conn = "CONN", gatt = "GATT", pair = "PAIR", tx = "SENT", rx = "RECV", err = "ERROR"
    }

    enum Method: String, CaseIterable, Identifiable {
        case openScan, filteredScan, savedID, systemConnected, connectionEvents
        var id: String { rawValue }

        var title: String {
            switch self {
            case .openScan: return "1 · Open scan"
            case .filteredScan: return "2 · Scan for Buds services"
            case .savedID: return "3 · Reconnect saved ID"
            case .systemConnected: return "4 · Ask iOS for connected devices"
            case .connectionEvents: return "5 · Watch system connections"
            }
        }

        var detail: String {
            switch self {
            case .openScan: return "Listens to every Bluetooth signal and connects to anything named “Buds” that accepts connections."
            case .filteredScan: return "Asks iOS only for devices advertising the Samsung control, battery or LE Audio services. Also works in the background."
            case .savedID: return "Reconnects to Buds this app connected to before, without needing to see them advertise."
            case .systemConnected: return "Asks iOS for Buds that are already connected to the iPhone (for audio), then connects to them."
            case .connectionEvents: return "Logs whenever iOS itself connects or disconnects a device with the Buds' services."
            }
        }
    }

    static let vendorService = CBUUID(string: "A7A473E9-19C6-491B-AEA6-7EA92B8F043A")
    static let writeChar = CBUUID(string: "A7A48311-19C6-491B-AEA6-7EA92B8F043A")
    static let notifyChar = CBUUID(string: "A7A48322-19C6-491B-AEA6-7EA92B8F043A")
    static let batteryService = CBUUID(string: "180F")
    static let batteryLevel = CBUUID(string: "2A19")
    static let budsServices = [vendorService, batteryService, CBUUID(string: "184E"), CBUUID(string: "1844"),
                               CBUUID(string: "1850"), CBUUID(string: "180A")]

    @Published private(set) var entries: [Entry] = []
    @Published private(set) var state = "Bluetooth not started"
    @Published private(set) var connectedNames: [String] = []
    @Published private(set) var controlReady = 0
    @Published private(set) var scanning = false
    @Published private(set) var watchingEvents = false

    // Head tracking test (sequence from Samsung's plugin: 0x7C [360, head tracking], 0xC3 sub-commands)
    @Published private(set) var headTracking = false
    @Published private(set) var headSamples = 0
    @Published private(set) var headRate = 0
    @Published private(set) var headAngles: (yaw: Double, pitch: Double, roll: Double)? = nil
    @Published private(set) var headWorn: Bool? = nil
    private var headTimer: Timer?
    private var lastHeadSample = Date.distantPast
    private var rateWindowStart = Date()
    private var rateCount = 0

    // Options
    @Published var autoReconnect = true
    @Published var transportBridging = false
    @Published var autoSend: NoiseMode? = nil
    @Published var connectToLEName = true
    @Published var fastReconnect = true

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var writeChars: [UUID: CBCharacteristic] = [:]
    private var readableChars: [UUID: [CBCharacteristic]] = [:]
    private var batteryChars: [UUID: [CBCharacteristic]] = [:]
    private var connectedAt: [UUID: Date] = [:]
    private var seenCount: [UUID: Int] = [:]
    private var pendingMethod: Method?
    private var reconnectTimers: [UUID: Timer] = [:]
    private var lastReadable: [UUID: CBCharacteristic] = [:]

    /// Retries the connection straight away and keeps nudging iOS every 4 s until it's back.
    /// In testing, iOS's own auto-reconnect was slow, but touching the peripheral made it retry.
    private func startReconnecting(_ p: CBPeripheral) {
        reconnectTimers[p.identifier]?.invalidate()
        log(.conn, "fast reconnect: retrying \(short(p))")
        connect(p)
        var tries = 0
        reconnectTimers[p.identifier] = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            tries += 1
            if p.state == .connected || tries > 150 { t.invalidate(); self.reconnectTimers[p.identifier] = nil; return }
            if p.state == .disconnected { self.connect(p) }
            if let ch = self.lastReadable[p.identifier] { p.readValue(for: ch) }   // the nudge
        }
    }

    func reconnectNow() {
        let ids = (UserDefaults.standard.stringArray(forKey: "debugIDs") ?? []).compactMap(UUID.init(uuidString:))
        let found = central?.retrievePeripherals(withIdentifiers: ids).filter { ($0.name ?? "").contains("Buds4") } ?? []
        log(.conn, "reconnect now: \(found.map(short))")
        found.forEach(startReconnecting)
    }

    // MARK: Logging

    func log(_ kind: Kind, _ text: String) {
        let e = Entry(time: Date(), kind: kind, text: text)
        print("[Debug] \(e.time.formatted(.dateTime.hour().minute().second())) \(kind.rawValue) \(text)")
        entries.append(e)
        if entries.count > 500 { entries.removeFirst(entries.count - 500) }
    }

    func clear() { entries.removeAll() }

    var exportText: String {
        entries.map { "\($0.time.formatted(.dateTime.hour().minute().second())) \($0.kind.rawValue) \($0.text)" }
            .joined(separator: "\n")
    }

    private func short(_ p: CBPeripheral) -> String { "\(p.name ?? "?") [\(p.identifier.uuidString.prefix(8))]" }
    private func hex(_ d: Data) -> String { d.map { String(format: "%02X", $0) }.joined(separator: " ") }

    // MARK: Methods

    func run(_ m: Method) {
        guard central != nil, central.state == .poweredOn else {
            pendingMethod = m
            start()
            return
        }
        log(.info, "▶︎ \(m.title)")
        switch m {
        case .openScan:
            central.stopScan()
            central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
            scanning = true
        case .filteredScan:
            central.stopScan()
            central.scanForPeripherals(withServices: Self.budsServices, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
            scanning = true
        case .savedID:
            for p in peripherals.values where !(p.name ?? "").contains("Buds4") {
                central.cancelPeripheralConnection(p)
                log(.info, "cancelled connection attempt to \(short(p)) (not Galaxy Buds)")
            }
            let d = UserDefaults.standard
            let raw = Set((d.stringArray(forKey: "debugIDs") ?? []) + (d.stringArray(forKey: "budIDs") ?? []))
            let ids = raw.compactMap(UUID.init(uuidString:))
            let found = central.retrievePeripherals(withIdentifiers: ids)
                .filter { ($0.name ?? "").contains("Buds4") || ($0.name ?? "").localizedCaseInsensitiveContains("galaxy buds") }
            log(.info, "saved IDs: \(ids.count), iOS knows: \(found.map(short))")
            found.forEach(connect)
        case .systemConnected:
            for s in Self.budsServices {
                let found = central.retrieveConnectedPeripherals(withServices: [s])
                log(.info, "connected to iPhone with \(s): \(found.map(short))")
                found.filter { ($0.name ?? "").contains("Buds4") }.forEach(connect)
            }
        case .connectionEvents:
            central.registerForConnectionEvents(options: [.serviceUUIDs: Self.budsServices])
            watchingEvents = true
            log(.info, "watching iOS connection events for the Buds' services")
        }
    }

    func start() {
        guard central == nil else { return }
        log(.info, "starting Bluetooth")
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func stopScan() {
        central?.stopScan()
        scanning = false
        log(.info, "scan stopped")
    }

    func disconnectAll() {
        for p in peripherals.values where p.state != .disconnected { central.cancelPeripheralConnection(p) }
        log(.info, "disconnecting all")
    }

    func forgetSaved() {
        UserDefaults.standard.removeObject(forKey: "debugIDs")
        UserDefaults.standard.removeObject(forKey: "budIDs")
        log(.info, "saved IDs cleared")
    }

    private func connect(_ p: CBPeripheral) {
        if peripherals[p.identifier] == nil {
            peripherals[p.identifier] = p
            p.delegate = self
        }
        guard p.state == .disconnected else {
            if p.state == .connected { p.discoverServices(nil) }
            return
        }
        var options: [String: Any] = [CBConnectPeripheralOptionNotifyOnDisconnectionKey: true]
        if autoReconnect { options[CBConnectPeripheralOptionEnableAutoReconnect] = true }
        if transportBridging { options[CBConnectPeripheralOptionEnableTransportBridgingKey] = true }
        log(.conn, "connecting to \(short(p)) (auto-reconnect \(autoReconnect), bridging \(transportBridging))")
        central.connect(p, options: options)
    }

    // MARK: Commands

    func send(_ id: MsgID, _ payload: [UInt8] = [], label: String) {
        let packet = BudsPacket.encode(id.rawValue, payload)
        guard !writeChars.isEmpty else { log(.err, "\(label): no control channel open"); return }
        for (pid, ch) in writeChars {
            guard let p = peripherals[pid], p.state == .connected else { continue }
            log(.tx, "\(label) → \(short(p)): \(hex(packet))")
            p.writeValue(packet, for: ch, type: ch.properties.contains(.write) ? .withResponse : .withoutResponse)
            return   // one earbud is enough
        }
        log(.err, "\(label): control channel not connected")
    }

    // MARK: Head tracking test

    /// Start: 360 Audio + head tracking on, then ADD (sub 0). Keep alive with ALIVE (sub 4) every 2 s;
    /// if nothing arrives for 2 s, REMOVE (1) + ADD (0), as the plugin does.
    func startHeadTracking() {
        headSamples = 0; headRate = 0; headAngles = nil; headWorn = nil
        rateWindowStart = Date(); rateCount = 0
        lastHeadSample = Date()
        headTracking = true
        send(.spatialAudio, [1, 1], label: "360 Audio + head tracking on")
        send(.spatialSensor, [0], label: "Sensor: add")
        headTimer?.invalidate()
        headTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.send(.spatialSensor, [4], label: "Sensor: alive")
            if Date().timeIntervalSince(self.lastHeadSample) > 2 {
                self.send(.spatialSensor, [1], label: "Sensor: remove (no data)")
                self.send(.spatialSensor, [0], label: "Sensor: add")
            }
            self.headRate = self.rateCount / max(1, Int(Date().timeIntervalSince(self.rateWindowStart)))
        }
    }

    func stopHeadTracking() {
        headTimer?.invalidate(); headTimer = nil
        send(.spatialSensor, [1], label: "Sensor: remove")
        send(.spatialAudio, [0, 0], label: "360 Audio off")
        headTracking = false
    }

    func askWear() { send(.spatialSensor, [5], label: "Sensor: request wear") }

    /// Messages 0xC2/0xC3 from the buds. Sub 0x20 = rotation (w,x,y,z as int16 LE / 10000), 0x21/0x22 = worn/not worn.
    private func handleSensor(_ payload: [UInt8]) -> Bool {
        guard let sub = payload.first else { return false }
        switch sub {
        case 0x20:
            let d = Array(payload.dropFirst())
            guard d.count >= 9 else { return false }
            var q = [Double]()
            if d.count == 37 || d.count == 9 {
                for i in 0..<4 { q.append(Double(Int16(bitPattern: UInt16(d[i*2]) | UInt16(d[i*2+1]) << 8)) / 10000) }
            } else {
                let base = 1 + Int(d[0] - 1) * 8   // last quaternion in a batch
                guard d.count >= base + 8 else { return false }
                for i in 0..<4 { q.append(Double(Int16(bitPattern: UInt16(d[base+i*2]) | UInt16(d[base+i*2+1]) << 8)) / 10000) }
            }
            let (w, x, y, z) = (q[0], q[1], q[2], q[3])
            let deg = 180 / Double.pi
            let roll = atan2(2 * (w*x + y*z), 1 - 2 * (x*x + y*y)) * deg
            let pitch = asin(max(-1, min(1, 2 * (w*y - z*x)))) * deg
            let yaw = atan2(2 * (w*z + x*y), 1 - 2 * (y*y + z*z)) * deg
            headAngles = (yaw, pitch, roll)
            headSamples += 1; rateCount += 1
            lastHeadSample = Date()
            if headSamples <= 3 || headSamples % 100 == 0 {
                log(.rx, String(format: "head #%d  w %.3f x %.3f y %.3f z %.3f  (%d bytes)", headSamples, w, x, y, z, d.count))
            }
            return true
        case 0x21: headWorn = true; log(.rx, "sensor: worn"); return true
        case 0x22: headWorn = false; log(.rx, "sensor: not worn"); return true
        default: return false
        }
    }

    func sendMode(_ m: NoiseMode) { send(.noiseControls, [m.rawValue], label: "Set \(m.short)") }
    func sendHello() {
        let packet = BudsPacket.encode(0x88, [0x01, 0x01, 0x22])
        for (pid, ch) in writeChars {
            guard let p = peripherals[pid], p.state == .connected else { continue }
            log(.tx, "Hello → \(short(p)): \(hex(packet))")
            p.writeValue(packet, for: ch, type: .withResponse)
            return
        }
        log(.err, "Hello: no control channel open")
    }

    func readBattery() {
        let all = batteryChars.flatMap { pid, chars in chars.map { (pid, $0) } }
        guard !all.isEmpty else { log(.err, "battery: not discovered yet"); return }
        for (pid, ch) in all { peripherals[pid]?.readValue(for: ch) }
    }

    /// Reads a characteristic that may need encryption. If it does, iOS shows its pairing prompt.
    func requestPairing() {
        let all = readableChars.flatMap { pid, chars in chars.map { (pid, $0) } }
        guard !all.isEmpty else { log(.err, "pair: connect first"); return }
        for (pid, ch) in all {
            guard let p = peripherals[pid] else { continue }
            log(.pair, "reading \(ch.uuid.uuidString.prefix(8)) on \(short(p)) — iOS asks to pair if it's protected")
            p.readValue(for: ch)
        }
    }

    private func refreshConnected() {
        let live = peripherals.values.filter { $0.state == .connected }
        connectedNames = live.map(short)
        controlReady = live.filter { writeChars[$0.identifier] != nil }.count
    }
}

// MARK: - Central

extension DebugLab: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        let names: [CBManagerState: String] = [.poweredOn: "On", .poweredOff: "Off", .unauthorized: "Not allowed",
                                                .unsupported: "Unsupported", .resetting: "Resetting", .unknown: "Unknown"]
        state = "Bluetooth: \(names[c.state] ?? "?")"
        log(.info, "\(state) · extended scanning \(CBCentralManager.supports(.extendedScanAndConnect))")
        if c.state == .poweredOn, let m = pendingMethod {
            pendingMethod = nil
            run(m)
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData ad: [String: Any], rssi: NSNumber) {
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        let mfg = ad[CBAdvertisementDataManufacturerDataKey] as? Data ?? Data()
        let services = (ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let connectable = (ad[CBAdvertisementDataIsConnectable] as? NSNumber)?.boolValue ?? false
        let samsung = mfg.starts(with: [0x75, 0x00])
        let budsName = name.contains("Buds4") || name.localizedCaseInsensitiveContains("galaxy buds")
        let hasBudsService = services.contains { Self.budsServices.contains($0) }
        guard budsName || samsung || hasBudsService else { return }

        let n = (seenCount[p.identifier] ?? 0) + 1
        seenCount[p.identifier] = n
        if n == 1 || n % 50 == 0 {
            log(.adv, "'\(name)' [\(p.identifier.uuidString.prefix(8))] \(rssi) dBm, connectable \(connectable), "
                + "samsung data \(hex(mfg.prefix(4))), services \(services.map(\.uuidString)), seen \(n)×")
        }
        let isTV = name.localizedCaseInsensitiveContains("tv") || name.contains("Crystal") || name.contains("UHD")
        if connectable, !isTV, (budsName || hasBudsService), peripherals[p.identifier]?.state != .connected,
           connectToLEName || !name.hasSuffix(" LE") {
            connect(p)
        }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        connectedAt[p.identifier] = Date()
        log(.conn, "✅ connected \(short(p))")
        var ids = UserDefaults.standard.stringArray(forKey: "debugIDs") ?? []
        if !ids.contains(p.identifier.uuidString) {
            ids.append(p.identifier.uuidString)
            UserDefaults.standard.set(ids, forKey: "debugIDs")
            log(.info, "saved \(short(p)) for method 3")
        }
        refreshConnected()
        p.discoverServices(nil)
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        log(.err, "connect failed \(short(p)): \(error?.localizedDescription ?? "-")")
        refreshConnected()
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral,
                        timestamp: CFAbsoluteTime, isReconnecting: Bool, error: Error?) {
        let held = connectedAt[p.identifier].map { String(format: "%.1f s", Date().timeIntervalSince($0)) } ?? "?"
        writeChars[p.identifier] = nil
        log(.conn, "❌ disconnected \(short(p)) after \(held), iOS reconnecting: \(isReconnecting), "
            + "reason: \(error?.localizedDescription ?? "we disconnected")")
        refreshConnected()
        if fastReconnect, error != nil { startReconnecting(p) }
    }

    func centralManager(_ c: CBCentralManager, connectionEventDidOccur event: CBConnectionEvent, for p: CBPeripheral) {
        log(.conn, "iOS event: \(event == .peerConnected ? "connected" : "disconnected") \(short(p))")
        if event == .peerConnected, (p.name ?? "").contains("Buds4") { connect(p) }
    }
}

// MARK: - Peripheral

extension DebugLab: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        if let error { log(.err, "services on \(short(p)): \(error.localizedDescription)"); return }
        log(.gatt, "services on \(short(p)): \((p.services ?? []).map { $0.uuid.uuidString.prefix(8) }.joined(separator: ", "))")
        for s in p.services ?? [] where s.uuid == Self.vendorService || s.uuid == Self.batteryService
            || s.uuid == CBUUID(string: "180A") {
            p.discoverCharacteristics(nil, for: s)
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        if let error { log(.err, "characteristics in \(s.uuid): \(error.localizedDescription)"); return }
        for ch in s.characteristics ?? [] {
            if ch.properties.contains(.read) {
                readableChars[p.identifier, default: []].append(ch)
                if ch.uuid == CBUUID(string: "2A29") { lastReadable[p.identifier] = ch }
            }
            switch ch.uuid {
            case Self.writeChar:
                writeChars[p.identifier] = ch
                log(.gatt, "🎛 control channel ready on \(short(p))")
                refreshConnected()
                if let m = autoSend { sendMode(m) }
            case Self.notifyChar:
                p.setNotifyValue(true, for: ch)
            case Self.batteryLevel:
                batteryChars[p.identifier, default: []].append(ch)
                p.setNotifyValue(true, for: ch)
                p.readValue(for: ch)
            default:
                break
            }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        if let error {
            log(.err, "subscribe \(ch.uuid.uuidString.prefix(8)) on \(short(p)): \(error.localizedDescription)")
        } else {
            log(.gatt, "subscribed to \(ch.uuid.uuidString.prefix(8)) on \(short(p))")
        }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        if let error { log(.err, "write rejected by \(short(p)): \(error.localizedDescription)") }
        else { log(.tx, "✅ accepted by \(short(p))") }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        if let error {
            let text = error.localizedDescription
            let kind: Kind = text.localizedCaseInsensitiveContains("encrypt") || text.localizedCaseInsensitiveContains("authenticat") ? .pair : .err
            log(kind, "read \(ch.uuid.uuidString.prefix(8)) on \(short(p)): \(text)")
            return
        }
        let value = ch.value ?? Data()
        if ch.uuid == Self.batteryLevel {
            log(.rx, "battery \(value.first.map { "\($0)%" } ?? "?") from \(short(p))")
        } else if ch.uuid == Self.notifyChar {
            if let m = BudsPacket.decode(value) {
                if (m.id == 0xC2 || m.id == 0xC3), handleSensor(m.payload) { return }
                log(.rx, "message \(String(format: "0x%02X", m.id)) payload \(m.payload.map { String(format: "%02X", $0) }.joined(separator: " ")) from \(short(p))")
            } else {
                log(.rx, "raw \(hex(value)) from \(short(p))")
            }
        } else {
            let text = String(data: value, encoding: .utf8).map { "“\($0)”" } ?? hex(value)
            log(.pair, "read \(ch.uuid.uuidString.prefix(8)) OK on \(short(p)): \(text)")
        }
    }

    func peripheralDidUpdateName(_ p: CBPeripheral) { log(.info, "name changed: \(short(p))") }

    func peripheral(_ p: CBPeripheral, didModifyServices invalidated: [CBService]) {
        log(.gatt, "services changed on \(short(p)): \(invalidated.map(\.uuid.uuidString))")
    }
}
