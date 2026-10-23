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
            Os históricos de uso das ferramentas de código deste Mac. Para contar as skills, também lê o \
            começo dos arquivos SKILL.md nas pastas de skills e de plugins dessas ferramentas e em ~/.agents, \
            e a lista de pacotes do settings.json do pi e do omp. Os originais só são lidos, nunca alterados. Bancos SQLite são abertos em modo somente leitura; quando um banco está ocupado ou não \
            abre assim, o app lê uma cópia temporária na pasta temporária do sistema e a apaga em seguida. Sem \
            nenhuma ferramenta, os gráficos ficam vazios e nada é registrado como erro.
            """
        ),
        (
            "Onde grava",
            """
            ~/Library/Application Support/TokenGraph (banco de uso, preferências, registro de erros e a \
            última procura de ferramentas) e \
            ~/.tokengraph (cópia de segurança do banco e uso de skills). Fora dessas pastas, só as imagens que \
            você exportar, no lugar que escolher, as cópias temporárias citadas acima e o registro do macOS, \
            que recebe mensagens do app com alguns caminhos de arquivo. Para remover tudo: apague o app e as \
            duas pastas.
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
            o cache e lê tudo de novo. As skills injetadas no início das sessões do Zcode e das conversas do \
            Cursor só são lidas na Leitura completa de skills, nos Ajustes, porque esses arquivos são muito \
            grandes; as chamadas de skill do Zcode entram na leitura normal.
            """
        ),
        (
            "Internet",
            """
            O app só usa a internet em dois casos. Os links GitHub e GitLab da janela Sobre abrem o navegador \
            quando você clica neles. E o Cursor: se houver login do Cursor neste Mac (o banco que o próprio \
            Cursor guarda no computador), o app usa esse login para baixar o histórico de uso direto de \
            cursor.com. Isso acontece na primeira leitura dos dados (sem dados guardados: app recém-instalado \
            ou pasta do app apagada) e quando você usa \
            Atualizar dados ou Reler todas as fontes; nunca na atualização automática, na procura de ferramentas \
            nem ao mudar as origens. \
            Sem login do Cursor, o app não faz conexão nenhuma por conta própria e os dados do Cursor já lidos \
            continuam. Nada é enviado para outro lugar.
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
