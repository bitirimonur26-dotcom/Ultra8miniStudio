import Foundation
import CoreBluetooth

enum TimePosition: String, Codable, CaseIterable, Identifiable {
    case top = "Üst"
    case center = "Orta"
    case bottom = "Alt"
    var id: String { rawValue }
}

enum BackgroundPattern: String, Codable, CaseIterable, Identifiable {
    case pureOLED = "Saf Siyah"
    case carbon = "Karbon"
    case crimsonGlow = "Kızıl Halka"
    case radarGrid = "Taktik Radar"
    case kineticWave = "Kinetik Dalga"
    case nebula = "Nebula"

    var id: String { rawValue }
}

enum WatchResolution: String, Codable, CaseIterable, Identifiable {
    case r240x280 = "240×280"
    case r240x296 = "240×296"
    case r320x385 = "320×385"

    var id: String { rawValue }

    var width: Int {
        switch self {
        case .r240x280, .r240x296: return 240
        case .r320x385: return 320
        }
    }

    var height: Int {
        switch self {
        case .r240x280: return 280
        case .r240x296: return 296
        case .r320x385: return 385
        }
    }
}

enum WatchComplication: String, Codable, CaseIterable, Identifiable {
    case none = "Yok"
    case battery = "Batarya"
    case steps = "Adım"
    case weather = "Hava"
    case date = "Tarih"
    case heartRate = "Nabız"

    var id: String { rawValue }
}

struct WatchfaceDesign: Codable, Identifiable, Equatable {
    var id: UUID
    var title: String
    var subtitle: String
    var pattern: BackgroundPattern
    var timePosition: TimePosition
    var accentHex: String
    var secondaryHex: String
    var backgroundHex: String
    var showTicks: Bool
    var showStepsWidget: Bool
    var showBatteryRing: Bool
    var topComplication: WatchComplication
    var bottomComplication: WatchComplication
    var resolution: WatchResolution
    var customImageFilename: String?
    var aiPromptUsed: String?

    init(
        id: UUID = UUID(),
        title: String = "Taktiksel Kırmızı",
        subtitle: String = "ULTRA8MINI",
        pattern: BackgroundPattern = .crimsonGlow,
        timePosition: TimePosition = .center,
        accentHex: String = "#E52521",
        secondaryHex: String = "#FFFFFF",
        backgroundHex: String = "#08090D",
        showTicks: Bool = true,
        showStepsWidget: Bool = true,
        showBatteryRing: Bool = true,
        topComplication: WatchComplication = .weather,
        bottomComplication: WatchComplication = .steps,
        resolution: WatchResolution = .r240x280,
        customImageFilename: String? = nil,
        aiPromptUsed: String? = nil
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.pattern = pattern
        self.timePosition = timePosition
        self.accentHex = accentHex
        self.secondaryHex = secondaryHex
        self.backgroundHex = backgroundHex
        self.showTicks = showTicks
        self.showStepsWidget = showStepsWidget
        self.showBatteryRing = showBatteryRing
        self.topComplication = topComplication
        self.bottomComplication = bottomComplication
        self.resolution = resolution
        self.customImageFilename = customImageFilename
        self.aiPromptUsed = aiPromptUsed
    }

    enum CodingKeys: String, CodingKey {
        case id, title, subtitle, pattern, timePosition, accentHex, secondaryHex
        case backgroundHex, showTicks, showStepsWidget, showBatteryRing
        case topComplication, bottomComplication, resolution
        case customImageFilename, aiPromptUsed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Özel Kadran"
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? "ULTRA8MINI"
        self.pattern = try c.decodeIfPresent(BackgroundPattern.self, forKey: .pattern) ?? .crimsonGlow
        self.timePosition = try c.decodeIfPresent(TimePosition.self, forKey: .timePosition) ?? .center
        self.accentHex = try c.decodeIfPresent(String.self, forKey: .accentHex) ?? "#E52521"
        self.secondaryHex = try c.decodeIfPresent(String.self, forKey: .secondaryHex) ?? "#FFFFFF"
        self.backgroundHex = try c.decodeIfPresent(String.self, forKey: .backgroundHex) ?? "#08090D"
        self.showTicks = try c.decodeIfPresent(Bool.self, forKey: .showTicks) ?? true
        self.showStepsWidget = try c.decodeIfPresent(Bool.self, forKey: .showStepsWidget) ?? true
        self.showBatteryRing = try c.decodeIfPresent(Bool.self, forKey: .showBatteryRing) ?? true
        self.topComplication = try c.decodeIfPresent(WatchComplication.self, forKey: .topComplication) ?? .weather
        self.bottomComplication = try c.decodeIfPresent(WatchComplication.self, forKey: .bottomComplication) ?? .steps
        self.resolution = try c.decodeIfPresent(WatchResolution.self, forKey: .resolution) ?? .r240x280
        self.customImageFilename = try c.decodeIfPresent(String.self, forKey: .customImageFilename)
        self.aiPromptUsed = try c.decodeIfPresent(String.self, forKey: .aiPromptUsed)
    }

    static let galleryPresets: [WatchfaceDesign] = [
        WatchfaceDesign(title: "Taktik Kırmızı", subtitle: "ULTRA8 • PRO", pattern: .crimsonGlow, timePosition: .center, accentHex: "#E52521", secondaryHex: "#FFFFFF", backgroundHex: "#08090D", topComplication: .weather, bottomComplication: .steps),
        WatchfaceDesign(title: "Altın Krono", subtitle: "CHRONO GT", pattern: .carbon, timePosition: .center, accentHex: "#F59E0B", secondaryHex: "#FEF3C7", backgroundHex: "#0B0906", topComplication: .date, bottomComplication: .battery),
        WatchfaceDesign(title: "Cyber Radar", subtitle: "CYBER • OS", pattern: .radarGrid, timePosition: .top, accentHex: "#38BDF8", secondaryHex: "#E0F2FE", backgroundHex: "#060B14", topComplication: .heartRate, bottomComplication: .steps),
        WatchfaceDesign(title: "Minimal OLED", subtitle: "PURE BLACK", pattern: .pureOLED, timePosition: .center, accentHex: "#FFFFFF", secondaryHex: "#FFFFFF", backgroundHex: "#000000", showTicks: false, topComplication: .date, bottomComplication: .battery),
        WatchfaceDesign(title: "Askeri Taktik", subtitle: "TAC-OPS", pattern: .radarGrid, timePosition: .bottom, accentHex: "#22C55E", secondaryHex: "#DCFCE7", backgroundHex: "#050C07", topComplication: .weather, bottomComplication: .heartRate),
        WatchfaceDesign(title: "Nebula Akış", subtitle: "SYNTH • X", pattern: .nebula, timePosition: .center, accentHex: "#A855F7", secondaryHex: "#F3E8FF", backgroundHex: "#0A0712", topComplication: .weather, bottomComplication: .steps)
    ]
}

struct WatchAlarmItem: Codable, Identifiable, Equatable {
    var id: Int
    var hour: Int
    var minute: Int
    var isEnabled: Bool
    var label: String

    init(id: Int, hour: Int = 7, minute: Int = 30, isEnabled: Bool = false, label: String = "Sabah Alarmı") {
        self.id = id
        self.hour = hour
        self.minute = minute
        self.isEnabled = isEnabled
        self.label = label
    }

    enum CodingKeys: String, CodingKey { case id, hour, minute, isEnabled, label }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(Int.self, forKey: .id) ?? 0
        self.hour = try c.decodeIfPresent(Int.self, forKey: .hour) ?? 7
        self.minute = try c.decodeIfPresent(Int.self, forKey: .minute) ?? 30
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? false
        self.label = try c.decodeIfPresent(String.self, forKey: .label) ?? "Alarm"
    }
}

struct SleepScheduleConfig: Codable, Equatable {
    var isEnabled: Bool
    var startHour: Int
    var startMinute: Int
    var endHour: Int
    var endMinute: Int
    var disableRaiseToWake: Bool

    init(isEnabled: Bool = true, startHour: Int = 23, startMinute: Int = 30, endHour: Int = 7, endMinute: Int = 30, disableRaiseToWake: Bool = true) {
        self.isEnabled = isEnabled
        self.startHour = startHour
        self.startMinute = startMinute
        self.endHour = endHour
        self.endMinute = endMinute
        self.disableRaiseToWake = disableRaiseToWake
    }

    enum CodingKeys: String, CodingKey { case isEnabled, startHour, startMinute, endHour, endMinute, disableRaiseToWake }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        self.startHour = try c.decodeIfPresent(Int.self, forKey: .startHour) ?? 23
        self.startMinute = try c.decodeIfPresent(Int.self, forKey: .startMinute) ?? 30
        self.endHour = try c.decodeIfPresent(Int.self, forKey: .endHour) ?? 7
        self.endMinute = try c.decodeIfPresent(Int.self, forKey: .endMinute) ?? 30
        self.disableRaiseToWake = try c.decodeIfPresent(Bool.self, forKey: .disableRaiseToWake) ?? true
    }
}

struct ReminderSettings: Codable, Equatable {
    var sedentaryEnabled: Bool
    var sedentaryIntervalMinutes: Int
    var waterEnabled: Bool
    var waterIntervalMinutes: Int

    init(sedentaryEnabled: Bool = false, sedentaryIntervalMinutes: Int = 60, waterEnabled: Bool = false, waterIntervalMinutes: Int = 90) {
        self.sedentaryEnabled = sedentaryEnabled
        self.sedentaryIntervalMinutes = sedentaryIntervalMinutes
        self.waterEnabled = waterEnabled
        self.waterIntervalMinutes = waterIntervalMinutes
    }

    enum CodingKeys: String, CodingKey { case sedentaryEnabled, sedentaryIntervalMinutes, waterEnabled, waterIntervalMinutes }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sedentaryEnabled = try c.decodeIfPresent(Bool.self, forKey: .sedentaryEnabled) ?? false
        self.sedentaryIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .sedentaryIntervalMinutes) ?? 60
        self.waterEnabled = try c.decodeIfPresent(Bool.self, forKey: .waterEnabled) ?? false
        self.waterIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .waterIntervalMinutes) ?? 90
    }
}

struct WorkoutSessionRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var date: Date
    var activityType: String
    var durationSeconds: Int
    var distanceMeters: Double
    var calories: Int

    init(id: UUID = UUID(), date: Date = Date(), activityType: String = "Yürüyüş", durationSeconds: Int, distanceMeters: Double, calories: Int) {
        self.id = id
        self.date = date
        self.activityType = activityType
        self.durationSeconds = durationSeconds
        self.distanceMeters = distanceMeters
        self.calories = calories
    }

    enum CodingKeys: String, CodingKey { case id, date, activityType, durationSeconds, distanceMeters, calories }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        self.date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        self.activityType = try c.decodeIfPresent(String.self, forKey: .activityType) ?? "Yürüyüş"
        self.durationSeconds = try c.decodeIfPresent(Int.self, forKey: .durationSeconds) ?? 0
        self.distanceMeters = try c.decodeIfPresent(Double.self, forKey: .distanceMeters) ?? 0
        self.calories = try c.decodeIfPresent(Int.self, forKey: .calories) ?? 0
    }
}

struct WeatherSnapshot: Equatable {
    var temperatureC: Int
    var weatherCode: Int
    var descriptionTR: String
    var sfSymbol: String
    var wearfitCode: UInt8
    var updatedAt: Date
}

struct BLELogEntry: Identifiable, Equatable {
    enum Direction: String {
        case tx = "TX"
        case rx = "RX"
        case sys = "BLE"
        case ota = "OTA"
    }

    let id = UUID()
    let timestamp: String
    let direction: Direction
    let message: String
}

struct DiscoveredWatch: Identifiable {
    let id: UUID
    let peripheral: CBPeripheral
    let name: String
    let rssi: Int
    let isTargetUltra8: Bool
    let isSystemConnected: Bool
}

struct SavedStudioState: Codable {
    var savedDesigns: [WatchfaceDesign]
    var geminiAPIKey: String
    var useCloudAI: Bool
    var alarms: [WatchAlarmItem]
    var sleepSchedule: SleepScheduleConfig
    var reminders: ReminderSettings
    var workouts: [WorkoutSessionRecord]

    init(
        savedDesigns: [WatchfaceDesign] = [],
        geminiAPIKey: String = "",
        useCloudAI: Bool = false,
        alarms: [WatchAlarmItem] = [
            WatchAlarmItem(id: 0, hour: 7, minute: 30, isEnabled: false, label: "Sabah"),
            WatchAlarmItem(id: 1, hour: 13, minute: 0, isEnabled: false, label: "Öğle"),
            WatchAlarmItem(id: 2, hour: 22, minute: 30, isEnabled: false, label: "Uyku")
        ],
        sleepSchedule: SleepScheduleConfig = SleepScheduleConfig(),
        reminders: ReminderSettings = ReminderSettings(),
        workouts: [WorkoutSessionRecord] = []
    ) {
        self.savedDesigns = savedDesigns
        self.geminiAPIKey = geminiAPIKey
        self.useCloudAI = useCloudAI
        self.alarms = alarms
        self.sleepSchedule = sleepSchedule
        self.reminders = reminders
        self.workouts = workouts
    }

    enum CodingKeys: String, CodingKey {
        case savedDesigns, geminiAPIKey, useCloudAI, alarms, sleepSchedule, reminders, workouts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.savedDesigns = try c.decodeIfPresent([WatchfaceDesign].self, forKey: .savedDesigns) ?? []
        self.geminiAPIKey = try c.decodeIfPresent(String.self, forKey: .geminiAPIKey) ?? ""
        self.useCloudAI = try c.decodeIfPresent(Bool.self, forKey: .useCloudAI) ?? false
        self.alarms = try c.decodeIfPresent([WatchAlarmItem].self, forKey: .alarms) ?? [
            WatchAlarmItem(id: 0, hour: 7, minute: 30, isEnabled: false, label: "Sabah"),
            WatchAlarmItem(id: 1, hour: 13, minute: 0, isEnabled: false, label: "Öğle"),
            WatchAlarmItem(id: 2, hour: 22, minute: 30, isEnabled: false, label: "Uyku")
        ]
        self.sleepSchedule = try c.decodeIfPresent(SleepScheduleConfig.self, forKey: .sleepSchedule) ?? SleepScheduleConfig()
        self.reminders = try c.decodeIfPresent(ReminderSettings.self, forKey: .reminders) ?? ReminderSettings()
        self.workouts = try c.decodeIfPresent([WorkoutSessionRecord].self, forKey: .workouts) ?? []
    }
}
