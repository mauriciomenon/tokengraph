import Testing
@testable import TokenGraphCore

struct AxisLabelLayoutTests {
    @Test func rotulosDoEixoSomamOrigemDoPlotEEvitamColisao() {
        // Posicoes relativas ao plot; o plot comeca em 40 (largura do eixo Y).
        let espalhados = Aggregation.axisLabelCenters(
            positions: [20, 100, 180], widths: [20, 20, 20], plotMinX: 40, plotMaxX: 240)
        #expect(espalhados.map(\.index) == [0, 1, 2])
        #expect(espalhados.map(\.center) == [60, 140, 220])

        let colados = Aggregation.axisLabelCenters(
            positions: [10, 25, 60, 150], widths: [30, 30, 30, 30], plotMinX: 0, plotMaxX: 200)
        #expect(colados.map(\.index) == [0, 2, 3])
        #expect(colados.map(\.center) == [17, 60, 150])  // indice 1 colide com o 0; primeiro preso a borda: 0 + 15 + 2

        let sobrepostos = Aggregation.axisLabelCenters(
            positions: [10, 20], widths: [40, 40], plotMinX: 0, plotMaxX: 200)
        #expect(sobrepostos.map(\.index) == [1])
        #expect(Aggregation.axisLabelCenters(positions: [], widths: [], plotMinX: 0, plotMaxX: 10).isEmpty)
    }
}
