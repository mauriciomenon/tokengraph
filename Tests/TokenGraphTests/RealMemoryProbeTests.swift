import Darwin
import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda opt-in (TG_MEM_PROBE=1): memoria residente do snapshot do banco e dos eventos das telas.
private func footprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : -1
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["TG_MEM_PROBE"] == "1"))
func realMemoryProbe() throws {
    let base = footprintMB()
    let display = try UsageDisplayHistory().read(at: AppPaths.archiveFile)
    let afterDisplay = footprintMB()
    let snapshot = try #require(try UsageArchive.load(at: AppPaths.archiveFile))
    let afterSnapshot = footprintMB()
    print("MEM|base \(Int(base)) MB|telas (\(display.count) eventos) +\(Int(afterDisplay - base)) MB|snapshot (\(snapshot.events.count) eventos) +\(Int(afterSnapshot - afterDisplay)) MB")
    // O que a 0.248 guardava entre recargas: historico de reconciliacao (com o JSON bruto).
    let reconciliacao = try UsageDisplayHistory { try UsageArchive.reconciliationChanges(at: $0, since: $1) }
        .read(at: AppPaths.archiveFile)
    let afterReconciliation = footprintMB()
    print("MEM|historico de reconciliacao (\(reconciliacao.count) eventos) +\(Int(afterReconciliation - afterSnapshot)) MB")
    withExtendedLifetime((display, snapshot, reconciliacao)) {}
}
