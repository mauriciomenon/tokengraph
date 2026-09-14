import Foundation

public struct TokenTotals: Sendable, Equatable {
    public var input: Int
    public var output: Int
    public var total: Int
    public var eventCount: Int

    public init(input: Int = 0, output: Int = 0, total: Int = 0, eventCount: Int = 0) {
        self.input = input
        self.output = output
        self.total = total
        self.eventCount = eventCount
    }
}

public struct HeatmapResult: Sendable {
    public var cells: [HeatmapCell]
    public var max: Int
    public var rows: Int
    public var columns: Int
    public var rowLabels: [String]
}
