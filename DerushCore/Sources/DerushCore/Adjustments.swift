import CoreGraphics

/// Retouche d'une photo. La valeur par défaut ne change rien.
public struct Adjustments: Codable, Hashable, Sendable {
    // Lumière. `exposure` est en IL, les autres vont de -1 à 1.
    public var exposure = 0.0
    public var contrast = 0.0
    public var highlights = 0.0
    public var shadows = 0.0
    public var whites = 0.0
    public var blacks = 0.0
    // Couleur, de -1 à 1.
    public var temperature = 0.0
    public var tint = 0.0
    public var vibrance = 0.0
    public var saturation = 0.0
    public var blackAndWhite = false
    /// De 0 à 1.
    public var sharpness = 0.0
    // Cadre.
    /// Quarts de tour dans le sens des aiguilles d'une montre, de 0 à 3.
    public var rotation = 0
    /// Redressement en degrés, positif dans le sens des aiguilles d'une montre.
    public var straighten = 0.0
    /// Rectangle gardé (0...1, origine en haut à gauche) après rotation et redressement.
    public var crop: CGRect?

    public init() {}

    /// Un champ absent garde sa valeur neutre : un ancien fichier reste lisible.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys) throws -> Double {
            try values.decodeIfPresent(Double.self, forKey: key) ?? 0
        }
        exposure = try number(.exposure)
        contrast = try number(.contrast)
        highlights = try number(.highlights)
        shadows = try number(.shadows)
        whites = try number(.whites)
        blacks = try number(.blacks)
        temperature = try number(.temperature)
        tint = try number(.tint)
        vibrance = try number(.vibrance)
        saturation = try number(.saturation)
        sharpness = try number(.sharpness)
        straighten = try number(.straighten)
        blackAndWhite = try values.decodeIfPresent(Bool.self, forKey: .blackAndWhite) ?? false
        rotation = try values.decodeIfPresent(Int.self, forKey: .rotation) ?? 0
        crop = try values.decodeIfPresent(CGRect.self, forKey: .crop)
    }

    public var isNeutral: Bool { self == Adjustments() }

    /// Le cadre seul : la photo « avant » retouche.
    public var geometry: Adjustments {
        var result = Adjustments()
        result.rotation = rotation
        result.straighten = straighten
        result.crop = crop
        return result
    }

    public var hasGeometry: Bool { !geometry.isNeutral }

    /// Reprend la lumière, la couleur et le détail de `other` en gardant son propre cadre.
    public func withTones(of other: Adjustments) -> Adjustments {
        var result = other
        result.rotation = rotation
        result.straighten = straighten
        result.crop = crop
        return result
    }
}
