import ServiceManagement

/// Opens Perch when you log in. macOS keeps the setting, and lists it in System Settings → General → Login Items.
enum LoginItem {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    static func toggle() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSLog("Perch couldn't change its login item: \(error.localizedDescription)")
        }
        // Switched off in System Settings, which only you can undo there.
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
