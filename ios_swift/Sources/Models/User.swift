import Foundation

/// Benutzerprofil – Felder wie `user` in den Antworten der Alt-App
/// (identisch zu `models/user.dart`).
struct User: Identifiable, Equatable {
    var id: Int?
    var name: String
    var email: String
    var avatar: String?
    var initials: String?
    var role: String
    var createdAt: String?
    var twoFactor: Bool
    var verified: Bool

    init(id: Int? = nil, name: String = "", email: String = "",
         avatar: String? = nil, initials: String? = nil,
         role: String = "customer", createdAt: String? = nil,
         twoFactor: Bool = false, verified: Bool = false) {
        self.id = id
        self.name = name
        self.email = email
        self.avatar = avatar
        self.initials = initials
        self.role = role
        self.createdAt = createdAt
        self.twoFactor = twoFactor
        self.verified = verified
    }

    var isStaff: Bool { role == "admin" || role == "support" }

    init?(json: [String: Any]) {
        id = json["id"] as? Int
        name = json["name"] as? String ?? ""
        email = json["email"] as? String ?? ""
        avatar = json["avatar"] as? String
        initials = json["initials"] as? String
        role = json["role"] as? String ?? "customer"
        createdAt = (json["created_at"] as? String) ?? (json["createdAt"] as? String)
        twoFactor = json["two_factor"] as? Bool == true
        verified = json["verified"] as? Bool == true
    }
}
