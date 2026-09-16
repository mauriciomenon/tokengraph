import Foundation
import os

/// Diagnostico no log unificado do sistema, por area. NSLog nao chega ao log
/// unificado neste macOS; Logger entrega e fica consultavel no Console.
enum AppLog {
    static let refresh = Logger(subsystem: "br.menon.tokengraph", category: "refresh")
    static let cache = Logger(subsystem: "br.menon.tokengraph", category: "cache")
    static let loader = Logger(subsystem: "br.menon.tokengraph", category: "loader")
}
