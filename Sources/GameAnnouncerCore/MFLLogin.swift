import Foundation

/// Signing in to MyFantasyLeague, for private leagues.
///
/// Per MFL's API docs (`api_info`, "Log In And Authorization"): send USERNAME, PASSWORD and
/// XML=1 to `https://api.myfantasyleague.com/{year}/login`, over HTTPS and preferably as a
/// POST (MFL may drop GET). Success answers `<status cookie_name="MFL_USER_ID"
/// cookie_value="…">OK</status>`; failure answers an `<error>` element. Later requests send
/// `Cookie: MFL_USER_ID=<value>`. There's no logout call: discarding the cookie signs out.
public enum MFLLogin {
    public static let cookieName = "MFL_USER_ID"

    /// The login request: a POST with the credentials form-encoded in the body, never in the URL.
    public static func request(year: Int, username: String, password: String, userAgent: String) -> URLRequest {
        var request = URLRequest(url: MFLClient.apiHost.appending(path: "\(year)/login"))
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        // Keep MFL's own Set-Cookie out of the shared cookie store; the app keeps the cookie itself.
        request.httpShouldHandleCookies = false
        request.httpBody = formBody([("USERNAME", username), ("PASSWORD", password), ("XML", "1")])
        return request
    }

    /// `application/x-www-form-urlencoded`, escaping everything but RFC 3986's unreserved
    /// characters, so a password with `&`, `=`, `+` or spaces arrives intact.
    static func formBody(_ fields: [(String, String)]) -> Data {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        func escape(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? "" }
        return Data(fields.map { "\(escape($0.0))=\(escape($0.1))" }.joined(separator: "&").utf8)
    }

    /// The `MFL_USER_ID` cookie value from a login response.
    public static func cookie(fromResponse data: Data) throws -> String {
        let reader = LoginResponseReader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse(), let root = reader.root else { throw MFLAuthError.unexpectedLoginResponse }
        switch root.name {
        case "status":
            guard root.attributes["cookie_name"] == cookieName,
                  let value = root.attributes["cookie_value"], !value.isEmpty
            else { throw MFLAuthError.unexpectedLoginResponse }
            return value
        case "error":
            let message = root.text.trimmingCharacters(in: .whitespacesAndNewlines)
            throw MFLAuthError.loginRejected(message.isEmpty ? "Sign-in failed." : message)
        default:
            throw MFLAuthError.unexpectedLoginResponse
        }
    }
}

public enum MFLAuthError: Error, Equatable, CustomStringConvertible {
    /// MFL's login answered with an error, such as a wrong password.
    case loginRejected(String)
    /// The login response wasn't the XML MFL documents.
    case unexpectedLoginResponse
    /// A league request needs a signed-in league member: the league is private, or the
    /// sign-in cookie has expired.
    case signInRequired(String)

    public var description: String {
        switch self {
        case let .loginRejected(message): "MyFantasyLeague didn't accept the sign-in: \(message)"
        case .unexpectedLoginResponse: "MyFantasyLeague's sign-in response wasn't understood."
        case let .signInRequired(message): "MyFantasyLeague needs you to sign in: \(message)"
        }
    }
}

/// An error MFL reported inside an export's JSON (with HTTP 200), e.g.
/// `{"error":{"$t":"Invalid league ID 00001"},"version":"1.0","encoding":"utf-8"}`.
public struct MFLExportError: Error, Equatable, CustomStringConvertible {
    public let message: String

    public var description: String { "MyFantasyLeague: \(message)" }

    /// MFL's message, if `data` is an error response rather than the export.
    public static func message(in data: Data) -> String? {
        guard data.first == UInt8(ascii: "{"),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = object["error"]
        else { return nil }
        if let text = error as? String { return text }
        if let text = (error as? [String: Any])?["$t"] as? String { return text }
        return "Unknown error"
    }

    /// Whether an MFL error message means "sign in" (private league, or not a member) rather
    /// than something a sign-in wouldn't fix.
    public static func isAuthorization(_ message: String) -> Bool {
        let lower = message.lowercased()
        return ["logged in", "log in", "login", "private", "restricted", "authoriz", "permission", "cookie",
                "owners only", "league owners"].contains { lower.contains($0) }
    }

    /// Throws for an error response: `MFLAuthError.signInRequired` when signing in could fix
    /// it, otherwise `MFLExportError`.
    public static func check(_ data: Data) throws {
        guard let message = message(in: data) else { return }
        if isAuthorization(message) { throw MFLAuthError.signInRequired(message) }
        throw MFLExportError(message: message)
    }
}

/// Reads the root element of MFL's small login response.
private final class LoginResponseReader: NSObject, XMLParserDelegate {
    struct Element {
        var name: String
        var attributes: [String: String]
        var text = ""
    }

    private(set) var root: Element?
    private var depth = 0

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        if depth == 0 { root = Element(name: elementName, attributes: attributeDict) }
        depth += 1
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        depth -= 1
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if depth >= 1 { root?.text += string }
    }
}
