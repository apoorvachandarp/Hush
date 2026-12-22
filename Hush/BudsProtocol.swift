// SPDX-FileCopyrightText: 2026 apoorvachandarp
// SPDX-License-Identifier: GPL-3.0-only

import Foundation

/// Noise control modes as the earbuds number them (message 0x78 payload).
enum NoiseMode: UInt8, CaseIterable, Identifiable, Codable, Sendable {
    case anc = 1
    case ambient = 2
    case off = 0

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .anc: return "Noise cancelling"
        case .ambient: return "Ambient sound"
        case .off: return "Off"
        }
    }

    var short: String {
        switch self {
        case .anc: return "ANC"
        case .ambient: return "Ambient"
        case .off: return "Off"
        }
    }

    var symbol: String {
        switch self {
        case .anc: return "shield.lefthalf.filled"
        case .ambient: return "ear"
        case .off: return "circle.slash"
        }
    }
}

/// Samsung's built-in equalizer presets (message 0x86 payload: 0 = off, 1...5 = preset).
enum EQPreset: UInt8, CaseIterable, Identifiable, Codable {
    case off = 0, bassBoost, soft, dynamic, clear, trebleBoost

    var id: UInt8 { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .bassBoost: return "Bass boost"
        case .soft: return "Soft"
        case .dynamic: return "Dynamic"
        case .clear: return "Clear"
        case .trebleBoost: return "Treble boost"
        }
    }
}

/// Message IDs used by the app. Values come from the Galaxy Buds protocol
/// (Buds2 Pro and newer, including Buds4 Pro).
enum MsgID: UInt8 {
    case noiseControls = 0x78
    case spatialAudio = 0x7C
    case spatialSensor = 0xC3
    case ancLevel = 0x83
    case ambientLevel = 0x84
    case managerInfo = 0x88
    case statusUpdated = 0x60
    case extendedStatus = 0x61
    case equalizer = 0x86
    case customEqualizer = 0x89
    case findStart = 0xA0
    case findStop = 0xA1
    case muteEarbudStatus = 0xA3
}

/// Packet framing: [SOM][size lo][size hi | flags][msgId][payload][CRC lo][CRC hi][EOM]
/// size = 1 (msgId) + payload + 2 (CRC). CRC-16/XMODEM over msgId + payload, little-endian.
enum BudsPacket {
    static let som: UInt8 = 0xFD
    static let eom: UInt8 = 0xDD
    static let responseFlag: UInt8 = 0x10
    static let fragmentFlag: UInt8 = 0x20

    struct Message: Equatable {
        let id: UInt8
        let payload: [UInt8]
        let isResponse: Bool
    }

    static func crc16<S: Sequence>(_ bytes: S) -> UInt16 where S.Element == UInt8 {
        var crc: UInt16 = 0
        for byte in bytes {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1
            }
        }
        return crc
    }

    static func encode(_ id: UInt8, _ payload: [UInt8] = []) -> Data {
        let body = [id] + payload
        let size = body.count + 2
        let crc = crc16(body)
        var out: [UInt8] = [som, UInt8(size & 0xFF), UInt8((size >> 8) & 0x03)]
        out += body
        out += [UInt8(crc & 0xFF), UInt8(crc >> 8), eom]
        return Data(out)
    }

    static func decode(_ data: Data) -> Message? {
        let b = [UInt8](data)
        guard b.count >= 7, b[0] == som, b.last == eom else { return nil }
        let size = Int(b[1]) | (Int(b[2] & 0x03) << 8)
        guard size >= 3, b.count == size + 4 else { return nil }
        let body = Array(b[3..<(3 + size - 2)])
        let crc = UInt16(b[3 + size - 2]) | (UInt16(b[3 + size - 1]) << 8)
        guard crc16(body) == crc, let id = body.first else { return nil }
        return Message(id: id, payload: Array(body.dropFirst()), isResponse: (b[2] & responseFlag) != 0)
    }
}
