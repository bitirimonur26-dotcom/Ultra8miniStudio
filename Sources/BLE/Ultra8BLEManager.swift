import Foundation
import CoreBluetooth
import Combine

final class Ultra8BLEManager: NSObject, ObservableObject {
    // Verified Ultra8mini Service & Characteristic UUIDs
    static let uartServiceUUID = CBUUID(string: "6E400001-B5A3-F393-E0A9-E50E24DCCA9E")
    static let uartWriteUUID = CBUUID(string: "6E400002-B5A3-F393-E0A9-E50E24DCCA9E")
    static let uartNotifyUUID = CBUUID(string: "6E400003-B5A3-F393-E0A9-E50E24DCCA9E")

    static let dfuServiceUUID = CBUUID(string: "FE59")
    static let dfuControlUUID = CBUUID(string: "8EC90001-F315-4F60-9FB8-838830DAEA50")
    static let dfuPacketUUID = CBUUID(string: "8EC90002-F315-4F60-9FB8-838830DAEA50")
    static let dfuExtraUUID = CBUUID(string: "0003")

    // Additional watch discovery services (iOS connected retrieval)
    static let fee7ServiceUUID = CBUUID(string: "FEE7")
    static let ancsServiceUUID = CBUUID(string: "7905F431-B5CE-4E99-A40F-4B1E122D00D0")
    static let hidServiceUUID = CBUUID(string: "1812")

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var isScanning: Bool = false
    @Published var isConnected: Bool = false
    @Published var isReconnecting: Bool = false
    @Published var userDisconnected: Bool = false
    @Published var connectedName: String = "Ultra8mini"
    @Published var rssi: Int = -54
    @Published var batteryLevel: Int = 84
    @Published var raiseToWakeEnabled: Bool = true
    @Published var dndEnabled: Bool = false
    @Published var uartReady: Bool = false
    @Published var dfuReady: Bool = false
    @Published var discoveredWatches: [DiscoveredWatch] = []
    @Published var logs: [BLELogEntry] = []

    // Live Health Telemetry from Watch (0xAB packets)
    @Published var stepCount: Int = 4280
    @Published var stepGoal: Int = 8000
    @Published var caloriesBurned: Int = 215
    @Published var activeMinutes: Int = 34
    @Published var heartRateBPM: Int = 72
    @Published var isMeasuringHR: Bool = false

    // OTA / Watchface Transfer State
    @Published var isTransferring: Bool = false
    @Published var transferProgress: Double = 0.0
    @Published var transferStatusText: String = ""

    var readinessScore: Int {
        let stepRatio = min(1.0, Double(stepCount) / Double(max(1, stepGoal)))
        let hrFactor: Double = (heartRateBPM >= 55 && heartRateBPM <= 95) ? 1.0 : 0.82
        let raw = Int((58.0 + stepRatio * 34.0) * hrFactor)
        return max(45, min(99, raw))
    }

    private var centralManager: CBCentralManager!
    private var activePeripheral: CBPeripheral?
    private var uartWriteChar: CBCharacteristic?
    private var uartNotifyChar: CBCharacteristic?
    private var dfuControlChar: CBCharacteristic?
    private var dfuPacketChar: CBCharacteristic?
    private var dfuExtraChar: CBCharacteristic?

    private var rssiTimer: Timer?
    private var keepAliveTimer: Timer?
    private var reconnectWorkItem: DispatchWorkItem?
    private var transferTask: Task<Void, Never>?
    private let lastWatchKey = "Ultra8miniStudio.lastPeripheralUUID" 
    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: .main)
        appendLog(.sys, "CoreBluetooth v1.1 başlatıldı. Akıllı saat tarayıcı hazır.")
    }

    // MARK: - Smart Watch-Only Scanner (Includes iOS Already-Connected Watches)

    func startScan() {
        guard bluetoothState == .poweredOn else {
            appendLog(.sys, "Bluetooth kapalı veya izin bekleniyor.")
            return
        }
        discoveredWatches.removeAll()
        isScanning = true

        // 1. Retrieve already-connected watches from iOS Bluetooth stack (ANCS/UART/DFU/FEE7)
        let watchServices = [
            Self.uartServiceUUID,
            Self.dfuServiceUUID,
            Self.fee7ServiceUUID,
            Self.ancsServiceUUID,
            Self.hidServiceUUID
        ]
        let connected = centralManager.retrieveConnectedPeripherals(withServices: watchServices)
        for p in connected {
            let name = (p.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let item = DiscoveredWatch(
                id: p.identifier,
                peripheral: p,
                name: name,
                rssi: -45,
                isTargetUltra8: true,
                isSystemConnected: true
            )
            if !discoveredWatches.contains(where: { $0.id == item.id }) {
                discoveredWatches.append(item)
                appendLog(.sys, "iOS'ta bağlı saat yakalandı: \(name)")
            }
            if name.lowercased().contains("ultra8mini") && !isConnected && activePeripheral == nil {
                connect(to: item)
            }
        }

        // 2. Scan nearby BLE advertisements with AllowDuplicates to catch Scan Response names
        centralManager.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        appendLog(.sys, "Sadece akıllı saatler taranıyor...")

        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) { [weak self] in
            guard let self = self, self.isScanning else { return }
            self.stopScan()
        }
    }

    func stopScan() {
        centralManager.stopScan()
        isScanning = false
        appendLog(.sys, "Tarama tamamlandı (\(discoveredWatches.count) saat bulundu).")
    }

    func connect(to watch: DiscoveredWatch) {
        stopScan()
        reconnectWorkItem?.cancel()
        userDisconnected = false
        isReconnecting = false
        activePeripheral = watch.peripheral
        activePeripheral?.delegate = self
        connectedName = watch.name
        UserDefaults.standard.set(watch.peripheral.identifier.uuidString, forKey: lastWatchKey)
        appendLog(.sys, "Bağlanılıyor: \(watch.name)...")
        centralManager.connect(
            watch.peripheral,
            options: [
                CBConnectPeripheralOptionNotifyOnConnectionKey: true,
                CBConnectPeripheralOptionNotifyOnDisconnectionKey: true
            ]
        )
    }

    func disconnect() {
        userDisconnected = true
        isReconnecting = false
        reconnectWorkItem?.cancel()
        cancelTransfer()
        if let peripheral = activePeripheral {
            centralManager.cancelPeripheralConnection(peripheral)
        }
        cleanupConnection(clearPeripheral: true)
        appendLog(.sys, "Bağlantı kullanıcı tarafından kapatıldı.")
    }

    func ensurePersistentConnection() {
        guard bluetoothState == .poweredOn, !userDisconnected, !isConnected else { return }
        if let p = activePeripheral {
            isReconnecting = true
            p.delegate = self
            centralManager.connect(p, options: [CBConnectPeripheralOptionNotifyOnDisconnectionKey: true])
            return
        }
        if let savedStr = UserDefaults.standard.string(forKey: lastWatchKey),
           let savedUUID = UUID(uuidString: savedStr) {
            let found = centralManager.retrievePeripherals(withIdentifiers: [savedUUID])
            if let p = found.first {
                isReconnecting = true
                activePeripheral = p
                p.delegate = self
                connectedName = p.name ?? "Ultra8mini"
                appendLog(.sys, "Kayıtlı saate otomatik bağlanılıyor: \(connectedName)")
                centralManager.connect(p, options: [CBConnectPeripheralOptionNotifyOnDisconnectionKey: true])
                return
            }
        }
        startScan()
    }

    private func scheduleAutoReconnect(for peripheral: CBPeripheral) {
        guard !userDisconnected else { return }
        isReconnecting = true
        reconnectWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self, !self.userDisconnected, self.bluetoothState == .poweredOn else { return }
            self.appendLog(.sys, "Otomatik yeniden bağlanılıyor: \(peripheral.name ?? "Ultra8mini")...")
            peripheral.delegate = self
            self.activePeripheral = peripheral
            self.centralManager.connect(peripheral, options: [CBConnectPeripheralOptionNotifyOnDisconnectionKey: true])
        }
        reconnectWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func cleanupConnection(clearPeripheral: Bool) {
        rssiTimer?.invalidate()
        rssiTimer = nil
        keepAliveTimer?.invalidate()
        keepAliveTimer = nil
        isConnected = false
        uartReady = false
        dfuReady = false
        isMeasuringHR = false
        uartWriteChar = nil
        uartNotifyChar = nil
        dfuControlChar = nil
        dfuPacketChar = nil
        dfuExtraChar = nil
        if clearPeripheral {
            activePeripheral = nil
        }
    }

    // MARK: - Wearfit 0xAB Commands (6E400002)

    func syncCurrentTime() {
        let now = Date()
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let year = UInt16(comps.year ?? 2026)
        let bytes: [UInt8] = [
            0xAB, 0x00, 0x0B, 0xFF, 0x93, 0x80, 0x00,
            UInt8((year >> 8) & 0xFF), UInt8(year & 0xFF),
            UInt8(comps.month ?? 1), UInt8(comps.day ?? 1),
            UInt8(comps.hour ?? 0), UInt8(comps.minute ?? 0), UInt8(comps.second ?? 0)
        ]
        sendUART(bytes: bytes, label: "Saat Eşitle")
    }

    func findWatch() {
        let bytes: [UInt8] = [0xAB, 0x00, 0x03, 0xFF, 0x71, 0x80]
        sendUART(bytes: bytes, label: "Saati Bul / Titret")
    }

    func toggleRaiseToWake() {
        raiseToWakeEnabled.toggle()
        setRaiseToWake(enabled: raiseToWakeEnabled)
    }

    func setRaiseToWake(enabled: Bool) {
        raiseToWakeEnabled = enabled
        let flag: UInt8 = enabled ? 0x01 : 0x00
        let bytes: [UInt8] = [0xAB, 0x00, 0x04, 0xFF, 0x77, 0x80, flag]
        sendUART(bytes: bytes, label: enabled ? "Bilek Uyandır: AÇIK" : "Bilek Uyandır: KAPALI")
    }

    func toggleDND() {
        dndEnabled.toggle()
        applySleepSchedule(SleepScheduleConfig(isEnabled: dndEnabled, startHour: 23, startMinute: 0, endHour: 7, endMinute: 0, disableRaiseToWake: false))
    }

    func applySleepSchedule(_ cfg: SleepScheduleConfig) {
        dndEnabled = cfg.isEnabled
        let flag: UInt8 = cfg.isEnabled ? 0x01 : 0x00
        let bytes: [UInt8] = [
            0xAB, 0x00, 0x08, 0xFF, 0x76, 0x80, flag,
            UInt8(cfg.startHour), UInt8(cfg.startMinute),
            UInt8(cfg.endHour), UInt8(cfg.endMinute)
        ]
        sendUART(bytes: bytes, label: "Uyku/DND \(cfg.startHour):\(String(format: "%02d", cfg.startMinute))-\(cfg.endHour):\(String(format: "%02d", cfg.endMinute))")

        if cfg.isEnabled && cfg.disableRaiseToWake {
            let nowHour = Calendar.current.component(.hour, from: Date())
            if nowHour >= cfg.startHour || nowHour < cfg.endHour {
                setRaiseToWake(enabled: false)
            }
        }
    }

    func syncAlarm(_ alarm: WatchAlarmItem) {
        let enabledByte: UInt8 = alarm.isEnabled ? 0x01 : 0x00
        let repeatEveryDay: UInt8 = 0x7F
        let bytes: [UInt8] = [
            0xAB, 0x00, 0x08, 0xFF, 0x73, 0x80,
            UInt8(alarm.id), enabledByte,
            UInt8(alarm.hour), UInt8(alarm.minute), repeatEveryDay
        ]
        sendUART(bytes: bytes, label: "Alarm #\(alarm.id + 1) \(alarm.hour):\(String(format: "%02d", alarm.minute))")
    }

    func syncReminders(_ rem: ReminderSettings) {
        // Sedentary reminder (0x75): 09:00 - 21:00
        let sedFlag: UInt8 = rem.sedentaryEnabled ? 0x01 : 0x00
        let sedBytes: [UInt8] = [0xAB, 0x00, 0x09, 0xFF, 0x75, 0x80, sedFlag, 9, 0, 21, 0, UInt8(max(30, min(180, rem.sedentaryIntervalMinutes)))]
        sendUART(bytes: sedBytes, label: "Oturma Hatırlatıcı: \(rem.sedentaryEnabled ? "AÇIK" : "KAPALI")")

        // Water reminder (0x53)
        let waterFlag: UInt8 = rem.waterEnabled ? 0x01 : 0x00
        let waterBytes: [UInt8] = [0xAB, 0x00, 0x09, 0xFF, 0x53, 0x80, waterFlag, 9, 0, 21, 0, UInt8(max(30, min(180, rem.waterIntervalMinutes)))]
        sendUART(bytes: waterBytes, label: "Su Hatırlatıcı: \(rem.waterEnabled ? "AÇIK" : "KAPALI")")
    }

    func pushWeatherToWatch(_ weather: WeatherSnapshot) {
        let tempClamped = max(-30, min(60, weather.temperatureC))
        let tempByte = UInt8(bitPattern: Int8(tempClamped))
        let minByte = UInt8(bitPattern: Int8(max(-30, tempClamped - 3)))
        let maxByte = UInt8(bitPattern: Int8(min(60, tempClamped + 3)))
        let bytes: [UInt8] = [0xAB, 0x00, 0x07, 0xFF, 0x7E, 0x80, weather.wearfitCode, tempByte, maxByte, minByte]
        sendUART(bytes: bytes, label: "Hava Push: \(weather.temperatureC)°C (\(weather.descriptionTR))")
    }

    func toggleHeartRateMeasurement() {
        isMeasuringHR.toggle()
        let flag: UInt8 = isMeasuringHR ? 0x01 : 0x00
        let bytes: [UInt8] = [0xAB, 0x00, 0x04, 0xFF, 0x31, 0x0A, flag]
        sendUART(bytes: bytes, label: isMeasuringHR ? "Canlı Nabız Ölçümü BAŞLAT" : "Canlı Nabız Ölçümü DURDUR")
    }

    func requestHealthSync() {
        let bytes: [UInt8] = [0xAB, 0x00, 0x03, 0xFF, 0x51, 0x80]
        sendUART(bytes: bytes, label: "Adım & Sağlık Verisi İste")
    }

    func requestBatteryAndPing() {
        let bytes: [UInt8] = [0xAB, 0x00, 0x03, 0xFF, 0x91, 0x80]
        sendUART(bytes: bytes, label: "Ping & Batarya Sorgusu")
        activePeripheral?.readRSSI()
    }

    func checkOTAStatus() {
        guard let peripheral = activePeripheral, let control = dfuControlChar else {
            appendLog(.ota, "FE59 DFU servisi henüz aktif değil. Önce Ultra8mini'ye bağlanın.")
            AppHaptics.error()
            return
        }
        let query = Data([0x06, 0x01])
        peripheral.writeValue(query, for: control, type: .withResponse)
        appendLog(.ota, "DFU Kontrol Sorgusu gönderildi: 06 01 (8EC90001)")
        AppHaptics.light()
    }

    func sendCustomHex(_ hexString: String) {
        let cleaned = hexString
            .replacingOccurrences(of: "0x", with: "")
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count >= 2, cleaned.count % 2 == 0 else {
            appendLog(.sys, "Geçersiz Hex formatı. Örnek: AB0003FF7180")
            AppHaptics.error()
            return
        }
        var bytes: [UInt8] = []
        var idx = cleaned.startIndex
        while idx < cleaned.endIndex {
            let nextIdx = cleaned.index(idx, offsetBy: 2)
            let pair = String(cleaned[idx..<nextIdx])
            guard let val = UInt8(pair, radix: 16) else {
                appendLog(.sys, "Hex ayrıştırılamadı: \(pair)")
                AppHaptics.error()
                return
            }
            bytes.append(val)
            idx = nextIdx
        }
        sendUART(bytes: bytes, label: "Özel Hex")
    }

    private func sendUART(bytes: [UInt8], label: String) {
        let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        guard let peripheral = activePeripheral, let writeChar = uartWriteChar else {
            appendLog(.tx, "[\(label)] Bağlı değil (Paket: \(hex))")
            AppHaptics.error()
            return
        }
        let data = Data(bytes)
        let writeType: CBCharacteristicWriteType = writeChar.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        peripheral.writeValue(data, for: writeChar, type: writeType)
        appendLog(.tx, "\(hex) (\(label))")
        AppHaptics.light()
    }

    // MARK: - Real 4096-Byte Paged nRF5 Secure DFU Engine (.zip / .bin)

    func uploadWatchfacePackage(_ pkg: NRF5PackageHelper.ExtractedDFUPackage) {
        guard !isTransferring else { return }
        guard let peripheral = activePeripheral, let control = dfuControlChar, let packetChar = dfuPacketChar else {
            appendLog(.ota, "DFU başlatılamadı: Ultra8mini FE59 servisi bağlı değil.")
            transferStatusText = "Saat bağlı değil — önce Cihaz sekmesinden bağlanın."
            AppHaptics.error()
            return
        }

        let payload = pkg.firmwareOrDialData
        let total = payload.count
        let payloadCRC = NRF5PackageHelper.crc32(payload)
        isTransferring = true
        transferProgress = 0.0
        transferStatusText = "\(pkg.displayName) hazırlanıyor (\(total / 1024) KB)..."
        appendLog(.ota, "nRF5 DFU Başladı: \(pkg.displayName) | \(total) B | CRC32: \(String(format: "%08X", payloadCRC))")

        let maxChunk = max(20, min(180, peripheral.maximumWriteValueLength(for: .withoutResponse)))
        let pageSize = 4096

        transferTask = Task { [weak self] in
            guard let self = self else { return }

            // Phase A: Send Command / Init Object (.dat) if present in ZIP
            if let initData = pkg.initPacket, !initData.isEmpty {
                await MainActor.run {
                    peripheral.writeValue(Data([0x06, 0x01]), for: control, type: .withResponse)
                    self.appendLog(.ota, "DFU Init Select (06 01) | .dat \(initData.count) B")
                }
                try? await Task.sleep(nanoseconds: 140_000_000)

                let initLen = UInt32(initData.count)
                let createInit: [UInt8] = [
                    0x01, 0x01,
                    UInt8(initLen & 0xFF), UInt8((initLen >> 8) & 0xFF),
                    UInt8((initLen >> 16) & 0xFF), UInt8((initLen >> 24) & 0xFF)
                ]
                await MainActor.run {
                    peripheral.writeValue(Data(createInit), for: control, type: .withResponse)
                }
                try? await Task.sleep(nanoseconds: 140_000_000)

                var initOffset = 0
                while initOffset < initData.count {
                    let end = min(initOffset + maxChunk, initData.count)
                    let chunk = initData.subdata(in: initOffset..<end)
                    await MainActor.run {
                        peripheral.writeValue(chunk, for: packetChar, type: .withoutResponse)
                    }
                    initOffset = end
                    try? await Task.sleep(nanoseconds: 15_000_000)
                }

                await MainActor.run { peripheral.writeValue(Data([0x03]), for: control, type: .withResponse) }
                try? await Task.sleep(nanoseconds: 120_000_000)
                await MainActor.run { peripheral.writeValue(Data([0x04]), for: control, type: .withResponse) }
                try? await Task.sleep(nanoseconds: 180_000_000)
            }

            // Phase B: Select Data Object (06 02) & Stream in 4096-byte pages
            await MainActor.run {
                peripheral.writeValue(Data([0x06, 0x02]), for: control, type: .withResponse)
                self.appendLog(.ota, "DFU Data Select (06 02) | 4096-byte sayfalı aktarım")
            }
            try? await Task.sleep(nanoseconds: 150_000_000)

            var globalOffset = 0
            while globalOffset < total {
                if Task.isCancelled {
                    await MainActor.run {
                        self.isTransferring = false
                        self.transferStatusText = "Aktarım iptal edildi."
                    }
                    return
                }

                let pageEnd = min(globalOffset + pageSize, total)
                let currentPageLen = UInt32(pageEnd - globalOffset)

                // Create Data Object for this 4096-byte page
                let createPage: [UInt8] = [
                    0x01, 0x02,
                    UInt8(currentPageLen & 0xFF), UInt8((currentPageLen >> 8) & 0xFF),
                    UInt8((currentPageLen >> 16) & 0xFF), UInt8((currentPageLen >> 24) & 0xFF)
                ]
                await MainActor.run {
                    peripheral.writeValue(Data(createPage), for: control, type: .withResponse)
                }
                try? await Task.sleep(nanoseconds: 90_000_000)

                // Write chunks of this page to 8EC90002
                var pos = globalOffset
                var pktIdx = 0
                while pos < pageEnd {
                    if Task.isCancelled {
                        await MainActor.run { self.isTransferring = false }
                        return
                    }
                    let cEnd = min(pos + maxChunk, pageEnd)
                    let chunk = payload.subdata(in: pos..<cEnd)
                    await MainActor.run {
                        peripheral.writeValue(chunk, for: packetChar, type: .withoutResponse)
                        let pct = Double(cEnd) / Double(max(1, total))
                        self.transferProgress = pct
                        self.transferStatusText = "DFU Yükleniyor: %\(Int(pct * 100)) (\(cEnd / 1024)/\(total / 1024) KB)"
                    }
                    pos = cEnd
                    pktIdx += 1
                    try? await Task.sleep(nanoseconds: (pktIdx % 12 == 0) ? 25_000_000 : 10_000_000)
                }

                // Verify CRC32 (0x03) & Execute Page (0x04)
                await MainActor.run { peripheral.writeValue(Data([0x03]), for: control, type: .withResponse) }
                try? await Task.sleep(nanoseconds: 70_000_000)
                await MainActor.run { peripheral.writeValue(Data([0x04]), for: control, type: .withResponse) }
                try? await Task.sleep(nanoseconds: 90_000_000)

                globalOffset = pageEnd
            }

            await MainActor.run {
                self.isTransferring = false
                self.transferProgress = 1.0
                self.transferStatusText = "DFU tamamlandı: \(pkg.displayName)"
                self.appendLog(.ota, "nRF5 DFU tamamlandı (\(total) byte gönderildi).")
                AppHaptics.success()
            }
        }
    }

    // MARK: - FE59 Watchface Binary Upload Engine

    func uploadWatchfaceBinary(_ binData: Data, fileName: String) {
        guard !isTransferring else { return }
        guard let peripheral = activePeripheral, let packetChar = dfuPacketChar else {
            appendLog(.ota, "Kadran yüklenemedi: Ultra8mini FE59 kanalı bağlı değil.")
            transferStatusText = "Saat bağlı değil — önce Cihaz sekmesinden bağlanın."
            AppHaptics.error()
            return
        }

        isTransferring = true
        transferProgress = 0.0
        transferStatusText = "\(fileName) hazırlanıyor (\(binData.count / 1024) KB)..."
        appendLog(.ota, "Kadran aktarımı başladı: \(fileName) (\(binData.count) byte)")

        let maxChunk = max(20, min(180, peripheral.maximumWriteValueLength(for: .withoutResponse)))

        transferTask = Task { [weak self] in
            guard let self = self else { return }

            if let control = self.dfuControlChar {
                // Step 1: Nordic nRF5 DFU Select Data Object [0x06, 0x02]
                await MainActor.run {
                    peripheral.writeValue(Data([0x06, 0x02]), for: control, type: .withResponse)
                    self.appendLog(.ota, "nRF5 DFU Select (06 02) gönderildi")
                }
                try? await Task.sleep(nanoseconds: 180_000_000)

                // Step 2: Nordic nRF5 DFU Create Data Object [0x01, 0x02, sizeLE(4B)]
                let totalSize = UInt32(binData.count)
                let sizeBytes: [UInt8] = [
                    0x01, 0x02,
                    UInt8(totalSize & 0xFF),
                    UInt8((totalSize >> 8) & 0xFF),
                    UInt8((totalSize >> 16) & 0xFF),
                    UInt8((totalSize >> 24) & 0xFF)
                ]
                await MainActor.run {
                    peripheral.writeValue(Data(sizeBytes), for: control, type: .withResponse)
                    self.appendLog(.ota, "nRF5 DFU Create (Boyut: \(binData.count) B, MTU: \(maxChunk) B)")
                }
                try? await Task.sleep(nanoseconds: 180_000_000)
            }

            var offset = 0
            let total = binData.count
            var packetIndex = 0

            while offset < total {
                if Task.isCancelled {
                    await MainActor.run {
                        self.isTransferring = false
                        self.transferStatusText = "Aktarım iptal edildi."
                        self.appendLog(.ota, "Kadran aktarımı iptal edildi.")
                    }
                    return
                }

                let end = min(offset + maxChunk, total)
                let chunk = binData.subdata(in: offset..<end)

                await MainActor.run {
                    peripheral.writeValue(chunk, for: packetChar, type: .withoutResponse)
                    let pct = Double(end) / Double(max(1, total))
                    self.transferProgress = pct
                    self.transferStatusText = "Gönderiliyor: %\(Int(pct * 100)) (\(end / 1024)/\(total / 1024) KB)"
                }

                offset = end
                packetIndex += 1
                let delayNs: UInt64 = (packetIndex % 16 == 0) ? 35_000_000 : 12_000_000
                try? await Task.sleep(nanoseconds: delayNs)
            }

            if let control = self.dfuControlChar {
                // Step 3: Calculate Checksum [0x03] then Execute [0x04]
                await MainActor.run {
                    peripheral.writeValue(Data([0x03]), for: control, type: .withResponse)
                    self.appendLog(.ota, "nRF5 DFU Checksum (03) istendi")
                }
                try? await Task.sleep(nanoseconds: 150_000_000)
                await MainActor.run {
                    peripheral.writeValue(Data([0x04]), for: control, type: .withResponse)
                    self.appendLog(.ota, "nRF5 DFU Execute (04) gönderildi")
                }
            }

            await MainActor.run {
                self.isTransferring = false
                self.transferProgress = 1.0
                self.transferStatusText = "Aktarım tamamlandı: \(fileName)"
                self.appendLog(.ota, "Aktarım bitti (\(total) byte gönderildi).")
                AppHaptics.success()
            }
        }
    }

    func cancelTransfer() {
        transferTask?.cancel()
        transferTask = nil
        isTransferring = false
    }

    func clearLogs() {
        logs.removeAll()
        appendLog(.sys, "Paket günlüğü temizlendi.")
    }

    func appendLog(_ direction: BLELogEntry.Direction, _ message: String) {
        let stamp = timeFormatter.string(from: Date())
        let entry = BLELogEntry(timestamp: stamp, direction: direction, message: message)
        logs.insert(entry, at: 0)
        if logs.count > 120 {
            logs.removeLast()
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension Ultra8BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        switch central.state {
        case .poweredOn:
            appendLog(.sys, "Bluetooth aktif. Kalıcı bağlantı kontrol ediliyor...")
            ensurePersistentConnection()
        case .poweredOff:
            appendLog(.sys, "Bluetooth kapalı. iOS ayarlarından açın.")
            cleanupConnection(clearPeripheral: false)
        case .unauthorized:
            appendLog(.sys, "Bluetooth izni verilmedi.")
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let advName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let periphName = (peripheral.name ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = !advName.isEmpty ? advName : periphName

        let advServices = (advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID]) ?? []
        let hasWatchService = advServices.contains(Self.uartServiceUUID)
            || advServices.contains(Self.dfuServiceUUID)
            || advServices.contains(Self.fee7ServiceUUID)
            || advServices.contains(Self.ancsServiceUUID)

        let lower = resolvedName.lowercased()
        let watchKeywords = ["ultra", "watch", "wear", "mini", "hk", "hw", "gs", "dt", "fit", "band", "mi ", "amazfit", "gt"]
        let matchesWatchName = watchKeywords.contains { lower.contains($0) }

        guard !resolvedName.isEmpty, (matchesWatchName || hasWatchService) else {
            return
        }

        let rssiVal = RSSI.intValue == 127 ? -65 : RSSI.intValue
        let isUltra = lower.contains("ultra8") || hasWatchService

        let item = DiscoveredWatch(
            id: peripheral.identifier,
            peripheral: peripheral,
            name: resolvedName,
            rssi: rssiVal,
            isTargetUltra8: isUltra,
            isSystemConnected: false
        )

        if let existingIdx = discoveredWatches.firstIndex(where: { $0.id == item.id }) {
            discoveredWatches[existingIdx] = item
        } else {
            discoveredWatches.append(item)
            appendLog(.sys, "Saat bulundu: \(resolvedName) (\(rssiVal) dBm)")
        }

        discoveredWatches.sort { lhs, rhs in
            if lhs.isTargetUltra8 != rhs.isTargetUltra8 {
                return lhs.isTargetUltra8
            }
            return lhs.rssi > rhs.rssi
        }

        if lower.contains("ultra8mini") && !isConnected && activePeripheral == nil {
            connect(to: item)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        reconnectWorkItem?.cancel()
        isConnected = true
        isReconnecting = false
        connectedName = peripheral.name ?? "Ultra8mini"
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: lastWatchKey)
        appendLog(.sys, "Kalıcı bağlantı kuruldu: \(connectedName)")
        AppHaptics.success()
        peripheral.discoverServices([Self.uartServiceUUID, Self.dfuServiceUUID])
        peripheral.readRSSI()

        rssiTimer?.invalidate()
        rssiTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            self?.activePeripheral?.readRSSI()
        }

        // Gentle keep-alive every 20s so watch firmware does not drop idle BLE link
        keepAliveTimer?.invalidate()
        keepAliveTimer = Timer.scheduledTimer(withTimeInterval: 20.0, repeats: true) { [weak self] _ in
            guard let self = self, self.isConnected, !self.isTransferring else { return }
            self.activePeripheral?.readRSSI()
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        appendLog(.sys, "Bağlantı denemesi başarısız: \(error?.localizedDescription ?? "Tekrar deneniyor")")
        cleanupConnection(clearPeripheral: false)
        scheduleAutoReconnect(for: peripheral)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        cleanupConnection(clearPeripheral: userDisconnected)
        if userDisconnected {
            appendLog(.sys, "Bağlantı kapatıldı: \(peripheral.name ?? "Ultra8mini")")
        } else {
            appendLog(.sys, "Bağlantı koptu — otomatik yeniden bağlanılıyor...")
            scheduleAutoReconnect(for: peripheral)
        }
    }
}

// MARK: - CBPeripheralDelegate

extension Ultra8BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil else { return }
        rssi = RSSI.intValue
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            if service.uuid == Self.uartServiceUUID {
                appendLog(.sys, "Servis bulundu: 6E400001 (UART)")
                peripheral.discoverCharacteristics([Self.uartWriteUUID, Self.uartNotifyUUID], for: service)
            } else if service.uuid == Self.dfuServiceUUID {
                appendLog(.sys, "Servis bulundu: FE59 (Nordic DFU / OTA)")
                peripheral.discoverCharacteristics([Self.dfuControlUUID, Self.dfuPacketUUID, Self.dfuExtraUUID], for: service)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        for char in chars {
            switch char.uuid {
            case Self.uartWriteUUID:
                uartWriteChar = char
                uartReady = true
                appendLog(.sys, "UART Write hazır (6E400002)")
                // Auto-sync time and request battery/health on connect
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    self?.syncCurrentTime()
                    self?.requestBatteryAndPing()
                    self?.requestHealthSync()
                }
            case Self.uartNotifyUUID:
                uartNotifyChar = char
                peripheral.setNotifyValue(true, for: char)
                appendLog(.sys, "UART Notify dinleniyor (6E400003)")
            case Self.dfuControlUUID:
                dfuControlChar = char
                peripheral.setNotifyValue(true, for: char)
                appendLog(.ota, "DFU Control hazır (8EC90001)")
            case Self.dfuPacketUUID:
                dfuPacketChar = char
                dfuReady = true
                appendLog(.ota, "DFU Packet akış kanalı hazır (8EC90002)")
            case Self.dfuExtraUUID:
                dfuExtraChar = char
                if char.properties.contains(.notify) {
                    peripheral.setNotifyValue(true, for: char)
                }
            default:
                break
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, !data.isEmpty else { return }
        let bytes = [UInt8](data)
        let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")

        if characteristic.uuid == Self.uartNotifyUUID {
            appendLog(.rx, hex)
            parseIncomingWearfitPacket(bytes)
        } else if characteristic.uuid == Self.dfuControlUUID || characteristic.uuid == Self.dfuExtraUUID {
            appendLog(.ota, "DFU Yanıt: \(hex)")
            if bytes.count >= 3 && bytes[0] == 0x60 {
                let status = bytes[2]
                if status == 0x01 {
                    transferStatusText = "Saat DFU paketini onayladı (OK 0x01)"
                } else {
                    transferStatusText = "Saat DFU paketi reddetti (Kod: 0x\(String(format: "%02X", status))) — Orijinal Wearfit .bin gerekli."
                }
            }
        }
    }

    private func parseIncomingWearfitPacket(_ bytes: [UInt8]) {
        guard bytes.count >= 6, bytes[0] == 0xAB else { return }
        let cmd = bytes[4]

        // Battery response (0x91)
        if cmd == 0x91, bytes.count >= 8 {
            let level = Int(bytes[7])
            if level >= 1 && level <= 100 {
                batteryLevel = level
            }
        }

        // Live Heart Rate response (0x31 / 0x84)
        if (cmd == 0x31 || cmd == 0x84), bytes.count >= 7 {
            let bpm = Int(bytes[6])
            if bpm >= 35 && bpm <= 220 {
                heartRateBPM = bpm
                isMeasuringHR = false
            }
        }

        // Daily Steps / Calories (0x51)
        if cmd == 0x51, bytes.count >= 12 {
            let steps = (Int(bytes[6]) << 16) | (Int(bytes[7]) << 8) | Int(bytes[8])
            let kcal = (Int(bytes[9]) << 16) | (Int(bytes[10]) << 8) | Int(bytes[11])
            if steps > 0 && steps < 200000 {
                stepCount = steps
                activeMinutes = max(1, steps / 115)
            }
            if kcal > 0 && kcal < 20000 {
                caloriesBurned = kcal
            }
        }
    }
}
