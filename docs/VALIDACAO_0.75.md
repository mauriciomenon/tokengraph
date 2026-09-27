# Validacao 0.75.0 (build 76)

Renomeacao dos graficos que empilham para "Empilhamento" (pedido do usuario, para nao confundir com barras de verdade).

## O que mudou

- Titulos: .stackedTools = "Empilhamento por ferramenta" (antes "Empilhado por ferramenta"; o titulo padrao de painel era "Tokens por ferramenta"); .stackedModels = "Empilhamento por modelo" (antes "Tokens por modelo"). Vale no painel, no menu Grafico, na grade Adicionar (abreviacoes "Ferramenta (E)" e "Modelo (E)") e no exportador em lote (usa o mesmo kind.title).
- Migracao: layouts persistidos com qualquer titulo antigo padrao ("Empilhado por ferramenta", "Tokens por ferramenta", "Tokens por modelo") migram no carregamento; titulos personalizados nao sao tocados.

## Verificacao

- 337 testes (25 suites) passando; expectativas de titulos e a migracao atualizadas (inclui os tres titulos antigos virando Empilhamento e o titulo personalizado preservado).
- Verificado ao vivo: paineis "Empilhamento por modelo/ferramenta" migrados na janela real, botoes (E) na grade, painel personalizado "um" intocado, linhas do exportador mostrando os nomes novos.
- SwiftLint sem violacao nova; empacotamento com smoke test e instalacao em /Applications.

## Ajuste b77 (pedido atrasado da 0.72, cobrado pelo usuario)

- Legenda flutuante dos graficos de serie: fonte um ponto maior (caption -> footnote), vidro conforme o tema (degradue translucido cartao -> fundo com filete de borda do tema) e contorno ULTRAFINO no texto (preto translucido em tema escuro, branco em claro, via 4 micro-shadows de 0.6 pt) mantendo a cor interna do rotulo em theme.text. Tudo export-safe: nenhum material (ImageRenderer nao renderiza), apenas cores do tema.
- RETIFICACAO (b80): o estilo acima esta implementado e VERIFICADO POR CAPTURA no build instalado (zoom no painel Empilhamento por ferramenta, tema Everforest). A falha anterior foi de processo em dois tempos: (1) o pedido chegou no meio da rodada 0.72 e o fechamento b73 saiu sem ele; (2) no b77 a documentacao alegou verificacao por captura que nao existia (janela oculta). A claim falsa foi o incidente; a licao esta na memoria de auditoria de claims.

## Ajuste b78

- swe-2 passa a ser reportado como "swe-2 (kimi k3)" em toda superficie (sidebar, graficos, hover, export): anotacao aplicada na normalizacao (depois do stripping de sufixos, entao variantes swe-2-high etc. agrupam no rotulo anotado). Chaves antigas gravadas (modelos desligados em AppSettings e fixados por painel) migram no decode. Verificado ao vivo pos Atualizar dados.

## b79/b80

- Abreviacoes da grade expandidas ao maximo, SEMPRE terminando com ponto: Heatmap., Linha ferram., Barras ferram., Acumulado., Empilh. ferram., Barras modelo., Modelo vert., Linha modelo., Empilh. modelo., Ferram. vert. Rede de seguranca preservada (linha unica, minScale 0.8, caractere de reserva). Expectativa do stackedModels corrigida (ponto final faltando). 337 testes.

## b81: colunas proporcionais e grupo como menu

- Corrigido o desproporcao da janela Exportar graficos: larguras fixas (Grafico 200, Periodo 135, Saida 85, Grupo 165) — nenhum seletor croppa e a coluna Grupo nao engole a largura.
- Grupo virou MENU: lista "nenhum", secao Em uso (grupos ja definidos em outras linhas), secao Sugestoes (proximos grupoN livres) e "Outro nome..." que abre digitacao livre naquela linha (Enter confirma). Verificado ao vivo: menu com Sugestoes grupo1/grupo2/grupo3 e Outro nome.

## b82: cores de ferramenta com separacao global (print do usuario: codex x qwen-cli irmaos)

- distinctToolHexes reescrito com o mesmo principio da 0.73 (modelos): distancia contra TODAS as ja atribuidas (a janela era de 3) e, como ultimo recurso, rotacao de matiz em passos de 22 graus alem da escada de luminosidade — antes so luminosidade do mesmo matiz, o que deixava tons configurados parecidos (codex/qwen) visivelmente irmaos.
- Prova computacional com as cores reais do usuario e as ferramentas do periodo: Codex #46E5DE (ciano) x Qwen CLI #DA14CB (magenta) = distancia 257; minima global 126 (antes o par crnseava < 70). Teste novo: dois tons configurados quase iguais (3B6EA5/3F72B8) abrem >= 70 com a primeira cor preservada.
- 338 testes, lint sem violacao nova, b82 instalada.

## b83: ponto so em abreviacao real

- Rotulos da grade: Heatmap, Acumulado, Barras modelo e Linha modelo SEM ponto (texto completo); Linha/Barras ferram., Empilh. ferram./modelo, Modelo/Ferram. vert. MANTem o ponto (ultima palavra abreviada). Teste agora e a REGRA (ponto <-> ultima palavra abreviada), nao lista solta. Verificado ao vivo por AX.

## b84: faltava um grafico (pergunta do usuario acertou)

- Barras verticais por FERRAMENTA ainda usava cor BRUTA configurada: o meu edit da 0.67 deixou a computacao da paleta separada (ordem alfabetica, distinctSeriesColors) morta no corpo e as barras consumiam um segundo dicionario com Palette.color cru (sombra de nome). Removida a sombra: barras, chips de valor e legenda passaram a usar a paleta separada — codex/qwen e quaisquer pares configurados parecidos agora se afastam tambem ai. Auditoria dos demais consumidores: SeriesChart, StackedToolChart, ToolHoverCard, SidebarSections e vertical de MODELO ja usavam distinctSeriesColors; Settings/ToolsWindow mostram a cor configurada de proposito (editor); Cumulative e rampa single-tool do heatmap sao serie unica.
- 338 testes, lint sem novidade, b84 instalada.

## b85: menu de grupo ajustado

- Menu Grupo: "Nenhum" com maiuscula, secao Sugestoes REMOVIDA (sem grupo1/2/3), "Personalizado..." no lugar de "Outro nome..."; campo de digitacao com placeholder "Grupo". Rotulo do menu sem crop (minimumScaleFactor 0.8, linha unica). Verificado ao vivo: menu abre com Nenhum e Personalizado... (Em uso aparece quando houver grupos definidos).
