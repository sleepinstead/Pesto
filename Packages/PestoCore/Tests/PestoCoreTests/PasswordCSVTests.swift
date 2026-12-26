import PestoCore
import Testing

struct PasswordCSVTests {
    private let one = PasswordCSV.Row(url: "https://a.test", username: "me", password: "p,\"w\"\n1")

    /// Firefox's and Safari's own exports: columns by name, quoted fields, either line end.
    @Test(arguments: [
        "\"url\",\"username\",\"password\",\"httpRealm\"\r\n\"https://a.test\",\"me\",\"p,\"\"w\"\"\n1\",\r\n",
        "Title,URL,Username,Password,Notes,OTPAuth\nA,https://a.test,me,\"p,\"\"w\"\"\n1\",,",
    ])
    func readsExports(text: String) {
        #expect(PasswordCSV.rows(in: text) == [one])
    }

    /// Opened and saved again in Excel, the file starts with a byte order mark, and no login came over.
    @Test(.bug(id: "bug-2319"), arguments: ["url,username,password", "\"url\",\"username\",\"password\""])
    func readsAFileThatStartsWithAByteOrderMark(header: String) {
        #expect(PasswordCSV.rows(in: "\u{FEFF}" + header + "\nhttps://a.test,me,pw") == [.init(url: "https://a.test", username: "me", password: "pw")])
    }

    @Test(arguments: ["", "\n\n", "name,note\na,b", "url,username,password", "url,username,password\nhttps://a.test"])
    func takesNothingFromOtherFiles(text: String) {
        #expect(PasswordCSV.rows(in: text).isEmpty)
    }
}
