import Foundation
import FilamentLabCore

enum Measurement: CaseIterable, Identifiable {
    case layer, speed, nozzle, bed, infill, duration, grams, cost

    var id: Self { self }

    var property: WritableKeyPath<PrintAttempt, Double?> {
        switch self {
        case .layer: \.layerHeightMM
        case .speed: \.speedMMPerSecond
        case .nozzle: \.nozzleCelsius
        case .bed: \.bedCelsius
        case .infill: \.infillPercent
        case .duration: \.durationMinutes
        case .grams: \.filamentGrams
        case .cost: \.cost
        }
    }

    var label: InterfaceKey {
        switch self {
        case .layer: .layerHeightMm
        case .speed: .speed
        case .nozzle: .nozzleTemperature
        case .bed: .bedTemperature
        case .infill: .infillPercent
        case .duration: .duration
        case .grams: .filamentWeight
        case .cost: .cost
        }
    }
}
