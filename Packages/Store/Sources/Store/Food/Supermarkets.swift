import Foundation

extension Supermarket {
    public var label: String {
        switch self {
        case .tesco: "Tesco"
        case .sainsburys: "Sainsbury’s"
        case .asda: "Asda"
        case .morrisons: "Morrisons"
        case .ocado: "Ocado"
        case .waitrose: "Waitrose"
        case .aldi: "Aldi"
        case .lidl: "Lidl"
        case .iceland: "Iceland"
        case .marksAndSpencer: "M&S"
        }
    }

    /// The shop's own product search for `name`: a universal link, so it opens the shop's app where one is installed.
    /// Co-op is left out because its site has no product search to link to.
    public func search(_ name: String) -> URL? {
        // Dart's `Uri.encodeComponent`: everything but these is escaped, "&" and "/" too.
        let kept = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
        guard let q = name.trimmingCharacters(in: .whitespacesAndNewlines).addingPercentEncoding(withAllowedCharacters: kept) else { return nil }
        let address =
            switch self {
            case .tesco: "https://www.tesco.com/shop/en-GB/search?query=\(q)"
            case .sainsburys: "https://www.sainsburys.co.uk/groceries/search?searchTerm=\(q)"
            case .asda: "https://www.asda.com/groceries/search/\(q)"
            case .morrisons: "https://groceries.morrisons.com/search?q=\(q)"
            case .ocado: "https://www.ocado.com/search?q=\(q)"
            case .waitrose: "https://www.waitrose.com/ecom/shop/search?&searchTerm=\(q)"
            case .aldi: "https://www.aldi.co.uk/results?q=\(q)"
            case .lidl: "https://www.lidl.co.uk/q/search?q=\(q)"
            case .iceland: "https://www.iceland.co.uk/search?q=\(q)"
            case .marksAndSpencer: "https://www.marksandspencer.com/food/search?searchTerm=\(q)"
            }
        return URL(string: address)
    }
}
