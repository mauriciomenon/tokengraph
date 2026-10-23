import Foundation
@testable import TokenGraphCore

/// Skill falsa para os testes de injecao: nada do home real, so texto montado aqui.
enum SkillInjectionFixtures {
    static let lazyDev = """
        ---
        name: lazy-dev
        description: >
          Forces the simplest solution that works.
        ---

        # Lazy Dev

        You are a careful senior developer who prefers the shortest working change over clever code.
        Read the task and the code it touches first, trace the real flow end to end, then pick the smallest fix.
        - Deletion beats addition, and boring beats clever when someone has to debug it at night.
        """

    /// Corpo do SKILL.md como o hook injeta (sem frontmatter), em uma linha JSON (com \n escapado).
    static let lazyDevBodyJSON =
        #"# Lazy Dev\n\nYou are a careful senior developer who prefers the shortest working change over clever code.\n"#
        + #"Read the task and the code it touches first, trace the real flow end to end, then pick the smallest fix.\n"#
        + #"- Deletion beats addition, and boring beats clever when someone has to debug it at night."#

    static var lazyDevBody: String {
        lazyDevBodyJSON.replacingOccurrences(of: #"\n"#, with: "\n")
    }

    /// SKILL.md com titulos curtos entre frases curtas: o texto injetado traz os titulos, entao o
    /// indice nao pode tira-los (as janelas atravessariam o que foi tirado e nunca casariam).
    static let steps = """
        ---
        name: steps
        description: Step list skill.
        ---
        ## Step 1
        Open the panel.
        ## Step 2
        Pick the period.
        ## Step 3
        Export the chart.
        ## Step 4
        Check the legend.
        ## Step 5
        Compare the totals.
        ## Step 6
        Save the image.
        """

    /// Skill chamada como uma secao do proprio pi (`docs`).
    static let docs = """
        ---
        name: docs
        description: Documentation helper.
        ---
        Write the documentation for every public function with examples and the edge cases that matter.
        Keep the README short, list the commands people really run, and link the changelog at the end.
        """

    static func index(pacotes: Set<String> = []) -> SkillInjectionIndex {
        SkillInjectionIndex.build(
            [("lazy-dev", lazyDev), ("steps", steps), ("docs", docs)].map {
                SkillInjectionIndex.parse($0.1, nome: $0.0)
            }, pacotes: pacotes)
    }
}
