import Foundation
import FilamentLabCore

typealias Measurement = PrintMeasurement

extension PrintMeasurement {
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
