import Foundation

public enum VTFError: Error, CustomStringConvertible {
    case notVTF
    case truncated(String)
    case unsupportedFormat(String)
    case decodeFailed(String)

    public var description: String {
        switch self {
        case .notVTF:
            return "Not a valid VTF file (bad signature)."
        case .truncated(let detail):
            return "VTF data is truncated: \(detail)"
        case .unsupportedFormat(let detail):
            return "Unsupported VTF image format: \(detail)"
        case .decodeFailed(let detail):
            return "Failed to decode VTF: \(detail)"
        }
    }
}
