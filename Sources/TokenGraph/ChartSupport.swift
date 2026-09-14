import Charts
import SwiftUI
import TokenGraphCore

func compact(_ value: Int) -> String {
    TokenFormat.people(value)
}

func nearestDate(to date: Date, in dates: [Date]) -> Date? {
    dates.min { abs($0.timeIntervalSince(date)) < abs($1.timeIntervalSince(date)) }
}

struct TimeHoverOverlay<Card: View>: ViewModifier {
    @Binding var hoverDate: Date?
    var dates: [Date]
    @ViewBuilder var card: (Date) -> Card
    @State private var cardHeight: CGFloat = 0

    func body(content: Content) -> some View {
        content.chartOverlay { proxy in
            GeometryReader { geo in
                let selectAt: (CGPoint) -> Void = { location in
                    guard let plotAnchor = proxy.plotFrame else {
                        hoverDate = nil
                        return
                    }
                    let frame = geo[plotAnchor]
                    guard frame.contains(location),
                          let date = proxy.value(atX: location.x - frame.minX, as: Date.self) else {
                        hoverDate = nil
                        return
                    }
                    let snapped = nearestDate(to: date, in: dates)
                    if snapped != hoverDate { hoverDate = snapped }
                }
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local, perform: selectAt)
                    if let hoverDate, let plotAnchor = proxy.plotFrame, let xPos = proxy.position(forX: hoverDate) {
                        let frame = geo[plotAnchor]
                        let width = min(300, geo.size.width)
                        let height = min(cardHeight, geo.size.height)
                        ScrollView {
                            card(hoverDate)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
                        }
                        .frame(width: width, height: height)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                        .position(
                            x: min(max(frame.minX + xPos, width / 2), geo.size.width - width / 2),
                            y: min(frame.minY + height / 2, geo.size.height - height / 2)
                        )
                    }
                }
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let location):
                        selectAt(location)
                    case .ended:
                        hoverDate = nil
                    }
                }
            }
        }
    }

}

struct ToolHoverCard: View {
    var date: Date
    var points: [TimeBucket]
    var tools: [ToolID]
    var colorMode: ColorMode
    var settings: AppSettings
    var showPercent: Bool
    var range: ClosedRange<Date>
    var scheme: ColorScheme

    var body: some View {
        let rows = points.filter { $0.date == date && $0.tokens > 0 }
        let dayTotal = rows.reduce(0) { $0 + $1.tokens }
        VStack(alignment: .leading, spacing: 3) {
            Text(Aggregation.hoverLabel(date, range: range))
                .font(.caption2.weight(.semibold))
            ForEach(rows) { point in
                HStack(spacing: 6) {
                    Circle()
                        .fill(Palette.seriesColor(
                            for: point.tool,
                            index: tools.firstIndex(of: point.tool) ?? 0,
                            mode: colorMode,
                            settings: settings,
                            scheme: scheme
                        ))
                        .frame(width: 7, height: 7)
                    Text(point.tool.title)
                        .font(.caption2)
                    Text(compact(point.tokens))
                        .font(.caption2.monospacedDigit())
                    if showPercent, dayTotal > 0 {
                        Text(TokenFormat.percent(point.tokens, of: dayTotal))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .shadow(radius: 2)
    }
}

func peopleAxisText(_ value: AxisValue) -> Text {
    if let number = value.as(Int.self) {
        return Text(TokenFormat.people(number))
    }
    if let number = value.as(Double.self) {
        return Text(TokenFormat.people(Int(number.rounded())))
    }
    return Text("")
}

/// Domínio Y com 10% de folga acima do maior valor; log começa em 1.
func chartYDomain(_ maxValue: Int, log: Bool) -> ClosedRange<Double> {
    let upper = max(Double(maxValue) * 1.1, log ? 10.0 : 1.0)
    return log ? 1...upper : 0...upper
}

/// Em escala log, 0 vira 1 (chão do domínio); em linear permanece 0.
func chartYValue(_ tokens: Int, log: Bool) -> Double {
    log ? Double(max(tokens, 1)) : Double(tokens)
}

struct ChartTimeAxis: ViewModifier {
    var range: ClosedRange<Date>

    func body(content: Content) -> some View {
        content.chartXAxis {
            AxisMarks(values: Aggregation.axisTicks(for: range)) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let date = value.as(Date.self) {
                        Text(Aggregation.axisLabel(date, range: range))
                    }
                }
            }
        }
    }
}

func maxDailySum(_ points: [TimeBucket]) -> Int {
    var byDate: [Date: Int] = [:]
    for point in points {
        byDate[point.date, default: 0] += point.tokens
    }
    return byDate.values.max() ?? 0
}
