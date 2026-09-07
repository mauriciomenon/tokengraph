# Pendencias de recuperacao

- Confirmar esquemas OpenCode suportados antes de alterar o fallback da tabela message para session. Nao esconder erros de consulta com try?.
- Series densas agora memoizadas. Perfil instrumentado de memoria/CPU continua pendente: amostra real teve footprint de 255.3 MiB e pico de 1.1 GiB; nao comprova ausencia de vazamento.
- Leitura incremental por arquivo ainda nao implementada; uma fonte local alterada reprocessa sua ferramenta. Vetor de eventos e cache JSON completo ainda custam memoria.
- Redesenho semantico dos eixos do heatmap depende de proposta visual aprovada. Grade completa preserva a distribuicao temporal atual, inclusive celulas sem intersecao horaria.
- Gravacao de settings corrigida e testada. Falhas de leitura/migracao ainda precisam tratamento explicito em rodada especifica.
- SwiftLint tem divida de estilo, incluindo avisos novos de tamanho de arquivo/testes; nao esta limpo. Semgrep teve parsing parcial das macros de testes.
- Conferir visualmente o ultimo ajuste do heatmap em janela estreita e barras logaritmicas; Mac bloqueado impediu a ultima inspecao. Fechar/reabrir/recolher e cartao de detalhe ja verificados na interface.
- Execucao validada em macOS arm64; build x86_64 verificado, execucao Intel pendente. Windows/Linux nao suportados pela interface SwiftUI atual.
