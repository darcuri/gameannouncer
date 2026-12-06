import Foundation
import Testing
@testable import GameAnnouncerCore

// Made-up values; nothing here talks to MFL.
private let password = "p@ss w0rd&PASSWORD=x+y/z"

@Test func loginRequestKeepsCredentialsOutOfTheURL() throws {
    let request = MFLLogin.request(year: 2026, username: "fan@example.com", password: password, userAgent: "Test/1")
    let url = try #require(request.url)
    #expect(url.absoluteString == "https://api.myfantasyleague.com/2026/login")
    #expect(url.scheme == "https")
    #expect(url.query == nil)
    #expect(!url.absoluteString.contains("PASSWORD"))
    #expect(!url.absoluteString.contains("w0rd"))
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
    #expect(request.value(forHTTPHeaderField: "User-Agent") == "Test/1")
    #expect(request.httpShouldHandleCookies == false)

    let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
    #expect(body == "USERNAME=fan%40example.com&PASSWORD=p%40ss%20w0rd%26PASSWORD%3Dx%2By%2Fz&XML=1")
}

@Test func loginBodyDecodesBackToTheCredentials() throws {
    let request = MFLLogin.request(year: 2026, username: "fan", password: password, userAgent: "Test/1")
    var components = URLComponents()
    components.percentEncodedQuery = String(decoding: try #require(request.httpBody), as: UTF8.self)
    let fields = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    #expect(fields == ["USERNAME": "fan", "PASSWORD": password, "XML": "1"])
}

@Test func loginResponseGivesTheCookie() throws {
    let xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <status cookie_name="MFL_USER_ID" cookie_value="aBc+dEf/GhI=" user_id="ABCDEF">OK</status>
    """
    #expect(try MFLLogin.cookie(fromResponse: Data(xml.utf8)) == "aBc+dEf/GhI=")
}

@Test func loginErrorIsReported() {
    let xml = #"<?xml version="1.0" encoding="UTF-8"?><error>Invalid Password</error>"#
    #expect(throws: MFLAuthError.loginRejected("Invalid Password")) {
        try MFLLogin.cookie(fromResponse: Data(xml.utf8))
    }
    #expect(throws: MFLAuthError.loginRejected("Sign-in failed.")) {
        try MFLLogin.cookie(fromResponse: Data("<error/>".utf8))
    }
}

@Test func unexpectedLoginResponsesAreRejected() {
    for response in [
        "<html><body>Login</body></html>",
        #"<status cookie_name="OTHER" cookie_value="x">OK</status>"#,
        #"<status cookie_name="MFL_USER_ID" cookie_value="">OK</status>"#,
        "not xml at all",
        "",
    ] {
        #expect(throws: MFLAuthError.unexpectedLoginResponse) {
            try MFLLogin.cookie(fromResponse: Data(response.utf8))
        }
    }
}

@Test func cookieHeaderEscapesBase64AndYieldsToAPIKey() {
    #expect(MFLClient.cookieHeader(apiKey: nil, userCookie: "aBc+dEf/GhI=") == "MFL_USER_ID=aBc%2BdEf%2FGhI%3D")
    #expect(MFLClient.cookieHeader(apiKey: "key", userCookie: "aBc") == nil)
    #expect(MFLClient.cookieHeader(apiKey: nil, userCookie: nil) == nil)
    #expect(MFLClient.cookieHeader(apiKey: nil, userCookie: "") == nil)
}

@Test func requestsCarryTheCookieHeader() throws {
    let url = URL(string: "https://www49.myfantasyleague.com/2026/export?TYPE=league&L=12345&JSON=1")!
    let signedIn = HTTP(userAgent: "Test/1", cookie: "MFL_USER_ID=abc").request(url)
    #expect(signedIn.value(forHTTPHeaderField: "Cookie") == "MFL_USER_ID=abc")
    #expect(signedIn.httpShouldHandleCookies == false)
    #expect(signedIn.url == url)

    let anonymous = HTTP(userAgent: "Test/1").request(url)
    #expect(anonymous.value(forHTTPHeaderField: "Cookie") == nil)
}

@Test func exportErrorsAreRecognized() {
    func data(_ json: String) -> Data { Data(json.utf8) }
    #expect(MFLExportError.message(in: data(#"{"error":{"$t":"Invalid league ID 00001"},"version":"1.0"}"#))
        == "Invalid league ID 00001")
    #expect(MFLExportError.message(in: data(#"{"error":"API requires logged in user"}"#)) == "API requires logged in user")
    #expect(MFLExportError.message(in: data(#"{"league":{"name":"x"},"version":"1.0"}"#)) == nil)
    #expect(MFLExportError.message(in: data("<html></html>")) == nil)

    #expect(throws: MFLExportError(message: "Invalid league ID 00001")) {
        try MFLExportError.check(data(#"{"error":{"$t":"Invalid league ID 00001"}}"#))
    }
    #expect(throws: MFLAuthError.signInRequired("API requires logged in user")) {
        try MFLExportError.check(data(#"{"error":{"$t":"API requires logged in user"}}"#))
    }
    #expect(throws: MFLAuthError.signInRequired("Private league - access restricted to league owners")) {
        try MFLExportError.check(data(#"{"error":{"$t":"Private league - access restricted to league owners"}}"#))
    }
    #expect(throws: Never.self) { try MFLExportError.check(data(#"{"league":{}}"#)) }
}
