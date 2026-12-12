import CloudKit
import Foundation

enum SyncConfig {
    /// Create this container in your developer account (Xcode: target >
    /// Signing & Capabilities > iCloud > CloudKit > +) before first run.
    static let containerID = "iCloud.com.bsakhuja.nestie"
    static let zoneName = "Nestie"
    /// The owner's zone in their private database. A partner reaches the
    /// same zone through the shared database, with the owner's name.
    static let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
    /// Bumped if a record's meaning changes in a way old builds must not edit.
    static let schemaVersion = 1
}

enum SyncRole: String, Sendable {
    /// Owns the zone in their private database and can invite a partner.
    case owner
    /// Joined a partner's share; syncs through the shared database.
    case participant
}

/// Persisted sync choices (UserDefaults so Settings can bind with AppStorage).
enum SyncSettings {
    static let enabledKey = "syncEnabled"
    static let roleKey = "syncRole"
    static let sharedZoneNameKey = "syncSharedZoneName"
    static let sharedZoneOwnerKey = "syncSharedZoneOwner"
    static let sharedOwnerDisplayKey = "syncSharedOwnerName"

    /// `-enableSync` still forces it on for debugging.
    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: enabledKey)
            || ProcessInfo.processInfo.arguments.contains("-enableSync")
    }

    static var role: SyncRole {
        get { SyncRole(rawValue: UserDefaults.standard.string(forKey: roleKey) ?? "") ?? .owner }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: roleKey) }
    }

    static var sharedZoneID: CKRecordZone.ID? {
        get {
            let defaults = UserDefaults.standard
            guard let name = defaults.string(forKey: sharedZoneNameKey),
                  let owner = defaults.string(forKey: sharedZoneOwnerKey) else { return nil }
            return CKRecordZone.ID(zoneName: name, ownerName: owner)
        }
        set {
            let defaults = UserDefaults.standard
            defaults.set(newValue?.zoneName, forKey: sharedZoneNameKey)
            defaults.set(newValue?.ownerName, forKey: sharedZoneOwnerKey)
        }
    }
}
