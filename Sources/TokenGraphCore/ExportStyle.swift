import SwiftUI

/// Como o PNG e exportado: com o tema (fundo do tema) ou sem o tema (fundo
/// transparente, para colar em qualquer superficie).
public enum ExportMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case themed
    case transparent

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .themed: "Com o tema (padrão)"
        case .transparent: "Sem o tema (fundo transparente)"
        }
    }
}

/// Constantes e resolucao de cor do PNG exportado.
///
/// Duas regras que ja quebraram o export:
/// 1. O `ImageRenderer` nao herda o esquema da janela. Sem fixar
///    `\.colorScheme`, todo texto que depende do esquema (`.primary`,
///    `.secondary`, legendas, eixos) sai com a cor do tema CLARO sobre o cartao
///    escuro, e o PNG fica ilegivel. `.system` resolve para o esquema em uso.
/// 2. A largura precisa ser UMA: o desenho dos paineis no modo export e a
///    moldura do PNG usam o mesmo numero. Com dois valores o conteudo passava da
///    moldura e as bordas saiam cortadas (rotulos da esquerda pela metade).
public enum ExportCanvas {
    public static let width: CGFloat = 1400
    public static let padding: CGFloat = 24

    public static func scheme(theme: AppTheme, current: ColorScheme) -> ColorScheme {
        theme.colorScheme ?? current
    }

    /// Fundo do PNG: apenas no modo com tema. No modo transparente o PNG sai com
    /// alfa e nenhuma pintura, para ser colado sobre qualquer fundo.
    public static func background(theme: AppTheme, mode: ExportMode) -> Color? {
        mode == .themed ? theme.background : nil
    }
}
