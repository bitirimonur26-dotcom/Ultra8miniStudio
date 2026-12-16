import SwiftUI

enum StudioTab: Int, CaseIterable, Identifiable {
    case device = 0
    case studio = 1
    case workout = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .device: return "Cihaz"
        case .studio: return "Kadran"
        case .workout: return "Spor"
        }
    }

    var icon: String {
        switch self {
        case .device: return "applewatch"
        case .studio: return "sparkles.rectangle.stack"
        case .workout: return "figure.run"
        }
    }
}

struct ContentView: View {
    @StateObject private var ble = Ultra8BLEManager()
    @StateObject private var aiEngine = WatchfaceAIEngine()
    @StateObject private var weatherService = WeatherWorkoutService()
    @StateObject private var healthBridge = HealthKitBridge()

    @State private var selectedTab: StudioTab = .device
    @State private var savedState: SavedStudioState
    @Environment(\.scenePhase) private var scenePhase

    private let store = SafeAtomicStore<SavedStudioState>(fileName: "ultra8mini_studio_state.json")

    init() {
        let initialStore = SafeAtomicStore<SavedStudioState>(fileName: "ultra8mini_studio_state.json")
        _savedState = State(initialValue: initialStore.load(defaultValue: SavedStudioState()))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            backgroundLayer

            Group {
                switch selectedTab {
                case .device:
                    DeviceDashboardView(
                        ble: ble,
                        weatherService: weatherService,
                        savedState: $savedState,
                        onSaveState: persistState
                    )
                case .studio:
                    WatchfaceStudioView(
                        ble: ble,
                        aiEngine: aiEngine,
                        weatherService: weatherService,
                        savedState: $savedState,
                        onSaveState: persistState
                    )
                case .workout:
                    WorkoutHealthView(
                        ble: ble,
                        weatherService: weatherService,
                        aiEngine: aiEngine,
                        healthBridge: healthBridge,
                        savedState: $savedState,
                        onSaveState: persistState
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            floatingTabBar
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                ble.ensurePersistentConnection()
            }
        }
    }

    private var backgroundLayer: some View {
        ZStack {
            StudioTheme.bgPrimary.ignoresSafeArea()
            RadialGradient(
                colors: [StudioTheme.crimson.opacity(0.14), Color.clear],
                center: .top,
                startRadius: 20,
                endRadius: 340
            )
            .ignoresSafeArea()
        }
    }

    private var floatingTabBar: some View {
        HStack(spacing: 8) {
            ForEach(StudioTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    AppHaptics.light()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: .semibold))
                        Text(tab.title)
                            .font(.system(size: 11, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundColor(isSelected ? StudioTheme.crimson : StudioTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(isSelected ? Color.white.opacity(0.08) : Color.clear))
                }
                .buttonStyle(TactileButtonStyle())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color(hex: "#14171F").opacity(0.94)))
        .overlay(Capsule().stroke(StudioTheme.surfaceBorder, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.55), radius: 18, x: 0, y: 8)
        .padding(.horizontal, 26)
        .padding(.bottom, 12)
    }

    private func persistState() {
        store.save(savedState)
    }
}
