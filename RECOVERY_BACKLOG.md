# Pendencias de recuperacao

- Confirmar esquemas OpenCode suportados antes de alterar o fallback da tabela message para session. Nao esconder erros de consulta com try?.
- Medir custo das series densas recalculadas nas views antes de adicionar memoizacao.
- Validar pico de memoria/CPU com perfil instrumentado e volume real; amostra pontual nao comprova ausencia de vazamento.
- Redesenho semantico dos eixos do heatmap depende de proposta visual aprovada. Grade completa preserva a distribuicao temporal atual, inclusive celulas sem intersecao horaria.
- Migracao e gravacao de settings ainda possuem erros suprimidos; tratar em rodada especifica com testes de caminhos isolados.
- Validacao atual em macOS arm64; Windows/Linux e demais arquiteturas nao validados. SwiftUI permanece especifico de macOS.
