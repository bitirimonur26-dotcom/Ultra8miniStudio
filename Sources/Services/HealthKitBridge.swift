import Foundation
import HealthKit

final class HealthKitBridge: ObservableObject {
    @Published var statusText: String = "Apple Sağlık hazır"
    @Published var isSyncing: Bool = false

    private let healthStore = HKHealthStore()

    func syncMetricsToAppleHealth(steps: Int, heartRate: Int) {
        guard HKHealthStore.isHealthDataAvailable() else {
            statusText = "Bu cihazda Apple Sağlık desteklenmiyor."
            return
        }

        guard let stepType = HKQuantityType.quantityType(forIdentifier: .stepCount),
              let hrType = HKQuantityType.quantityType(forIdentifier: .heartRate) else {
            return
        }

        isSyncing = true
        statusText = "Apple Sağlık izni isteniyor..."

        let toShare: Set<HKSampleType> = [stepType, hrType]
        let toRead: Set<HKObjectType> = [stepType, hrType]

        healthStore.requestAuthorization(toShare: toShare, read: toRead) { [weak self] success, error in
            guard let self = self else { return }
            DispatchQueue.main.async {
                if !success {
                    self.isSyncing = false
                    self.statusText = "Yetki alınamadı (Ücretsiz Apple ID Sideloadly imzasında HealthKit kısıtlı olabilir)."
                    AppHaptics.error()
                    return
                }

                let now = Date()
                let hrUnit = HKUnit.count().unitDivided(by: HKUnit.minute())
                let hrSample = HKQuantitySample(
                    type: hrType,
                    quantity: HKQuantity(unit: hrUnit, doubleValue: Double(max(40, heartRate))),
                    start: now,
                    end: now
                )
                let stepSample = HKQuantitySample(
                    type: stepType,
                    quantity: HKQuantity(unit: .count(), doubleValue: Double(max(0, steps))),
                    start: now.addingTimeInterval(-3600),
                    end: now
                )

                self.healthStore.save([hrSample, stepSample]) { saved, saveErr in
                    DispatchQueue.main.async {
                        self.isSyncing = false
                        if saved {
                            self.statusText = "Apple Sağlık'a aktarıldı (\(steps) adım, \(heartRate) bpm)"
                            AppHaptics.success()
                        } else {
                            self.statusText = "Aktarım hatası: \(saveErr?.localizedDescription ?? "İzin gerekli")"
                            AppHaptics.error()
                        }
                    }
                }
            }
        }
    }
}
