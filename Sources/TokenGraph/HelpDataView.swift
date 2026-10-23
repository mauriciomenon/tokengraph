import SwiftUI

/// Ajuda > Dados e privacidade: o que o app le, onde grava, quando procura
/// ferramentas e a unica conexao com a internet (Cursor). Texto para quem
/// recebe o DMG e abre o app num Mac sem dados.
struct HelpDataView: View {
    private let secoes: [(titulo: String, texto: String)] = [
        (
            "Primeira abertura",
            """
            O TokenGraph não tem assinatura da Apple, então o macOS bloqueia a primeira abertura. Para liberar: \
            Ajustes do Sistema › Privacidade e Segurança › Abrir Mesmo Assim. Ou, no Terminal: \
            xattr -dr com.apple.quarantine /Applications/TokenGraph.app. Roda em Mac com Apple Silicon ou Intel, \
            macOS 14 ou mais novo.
            """
        ),
        (
            "O que o app lê",
            """
            Só os históricos de uso das ferramentas de código instaladas neste Mac. Os arquivos originais só são \
            lidos, nunca alterados; bancos SQLite são lidos numa cópia temporária, apagada em seguida. Sem nenhuma \
            ferramenta instalada, os gráficos ficam vazios e nada é registrado como erro.
            """
        ),
        (
            "Onde grava",
            """
            ~/Library/Application Support/TokenGraph (banco de uso, preferências, registro de erros e a \
            última procura de ferramentas) e \
            ~/.tokengraph (cópia de segurança do banco). Fora dessas pastas, só as imagens que você exportar, \
            no lugar que escolher. Para remover tudo: apague o app e as duas pastas.
            """
        ),
        (
            "Procura de ferramentas",
            """
            O app procura as ferramentas conhecidas em Aplicativos, nos comandos do Terminal e nas pastas de dados \
            de cada uma. A procura só confere se esses caminhos existem e não estão vazios: não abre históricos e \
            não executa programas. Por padrão ela roda a cada abertura; nos Ajustes dá para fazer uma vez por dia, \
            por semana, a cada 2 semanas, por mês ou a cada 3 meses, e entre uma e outra o app usa a última procura \
            salva. Ela também roda quando você usa Gráfico › Procurar ferramentas instaladas, Gráfico › Reler todas \
            as fontes, Reverificar programas na janela Ferramentas, a seção Detecção dos Ajustes ou adiciona uma \
            origem própria.
            """
        ),
        (
            "Atualização dos dados",
            """
            A atualização automática roda a cada 1 hora; nos Ajustes dá para mudar o intervalo (mínimo de \
            10 minutos) ou desligar. Ela relê só os arquivos que mudaram, não repete a procura de ferramentas e \
            não usa a internet. Gráfico › Atualizar dados relê na hora o que mudou; Reler todas as fontes ignora \
            o cache e lê tudo de novo.
            """
        ),
        (
            "Internet",
            """
            A única conexão é com o Cursor. Se o Cursor estiver instalado e com login neste Mac, o app usa esse \
            login, guardado pelo próprio Cursor no computador, para baixar o histórico de uso direto de cursor.com. \
            Isso acontece na primeira leitura e quando você usa Atualizar dados ou Reler todas as fontes; nunca na \
            atualização automática. Sem Cursor instalado, ou sem login nele, o app não faz conexão nenhuma. Nada é \
            enviado para outro lugar.
            """
        )
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(secoes, id: \.titulo) { secao in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(secao.titulo).font(.headline)
                        Text(secao.texto)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minWidth: 480, idealWidth: 560, minHeight: 420, idealHeight: 560)
    }
}
