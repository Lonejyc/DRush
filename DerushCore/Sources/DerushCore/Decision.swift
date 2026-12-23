/// Choix de tri fait sur une photo.
public enum Decision: String, Codable, Sendable {
    case keepJPG
    case keepJPGAndRAF
    case delete
}
