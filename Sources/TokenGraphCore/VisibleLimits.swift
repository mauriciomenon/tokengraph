import Foundation

/// Numero de itens que cada superficie exibe, num lugar so.
///
/// A regressao que este arquivo fecha: o painel e o grafico cortavam em 12
/// enquanto a sidebar, os rodapes e os menus de fixar usavam o valor cru, entao
/// coluna listada como exibida nao aparecia no grafico e coluna desenhada nao
/// era reportada. Agora sidebar, cabecalho, grafico e menu leem o MESMO numero,
/// da mesma familia de ajuste.
///
/// As familias sao as duas que existem hoje no produto:
/// - ferramentas e modelos por barras/verticais usam `toolVisibleCount` e
///   `modelVisibleCount` (o numero da lista da sidebar);
/// - modelos por linha e por empilhamento usam `modelBarLimit` ("Modelos
///   visiveis" em Settings, 5 a 12), porque uma serie por modelo aguenta mais
///   linhas do que colunas.
public enum VisibleLimits {
    /// Teto de itens exibidos, igual em toda superficie.
    public static let maximum = 12
    /// Piso de "Modelos visiveis" (linha e empilhamento por modelo).
    public static let minimumModelSeries = 5

    public static func tools(_ settings: AppSettings) -> Int {
        min(settings.toolVisibleCount, maximum)
    }

    public static func modelBars(_ settings: AppSettings) -> Int {
        min(settings.modelVisibleCount, maximum)
    }

    public static func modelSeries(_ settings: AppSettings) -> Int {
        min(settings.modelBarLimit, maximum)
    }

    /// Limite de modelos do painel pelo tipo: linha e empilhamento desenham por
    /// "Modelos visiveis" (Settings); barras e verticais, pelo numero da
    /// sidebar. Unico lugar dessa regra: grafico, contador "N no grafico" e
    /// menu de fixar leem daqui, senao falavam de listas diferentes.
    public static func models(for kind: ChartKind, _ settings: AppSettings) -> Int {
        min(settings[keyPath: modelSetting(for: kind)], maximum)
    }

    /// Campo do Settings que vale para o tipo: o grafico le, o seletor do
    /// cabecalho escreve, e os dois saem desta mesma escolha.
    public static func modelSetting(for kind: ChartKind) -> WritableKeyPath<AppSettings, Int> {
        switch kind {
        case .modelLines, .stackedModels, .cumulativeModels, .leaderModel: \.modelBarLimit
        default: \.modelVisibleCount
        }
    }

    /// Piso do campo do tipo: "Modelos visiveis" nao desce de 5.
    public static func minimumModels(for kind: ChartKind) -> Int {
        modelSetting(for: kind) == \AppSettings.modelBarLimit ? minimumModelSeries : 0
    }

    /// Linhas dos paineis de skills: o botao "Exibir mais" soma 12 a cada clique,
    /// entao o desenho pode passar do teto. O controle do cabecalho segue esse
    /// numero para nao reportar 12 com 24 linhas na tela.
    public static func skills(_ settings: AppSettings) -> Int {
        max(settings.skillVisibleCount, 0)
    }
}
