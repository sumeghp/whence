import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "  ok  \(what)" : "FAIL  \(what)"); if !ok { failures += 1 } }
let chrome = "com.google.Chrome"
let now = Date(timeIntervalSince1970: 1_798_140_000)
func clip(_ text: String, _ s: Source, days: Double = 0, star: Bool = false) -> Clip { Clip(text: text, date: now.addingTimeInterval(-days * 86_400), starred: star, source: s) }
let web = Source(app: "Google Chrome", bundleID: chrome, title: "EdTech in Schools", url: "https://www.example.org/a")
let pdf = Source(app: "Preview", bundleID: "com.apple.Preview", title: "report.pdf – Page 3 of 10", file: "/Users/x/My Papers/report.pdf", page: 3)

print("Tidying")
check(Tidy.title("A - B - Google Chrome - Sumegh", bundleID: chrome) == "A - B", "drops the browser and profile, keeps dashes in the title")
check(Tidy.title("Page — Mozilla Firefox", bundleID: "org.mozilla.firefox") == "Page" && Tidy.title("  ", bundleID: "") == nil, "Firefox, and nothing at all")
check(Tidy.url("https://u:p@example.org/a?utm_source=x&id=5&fbclid=z#part") == "https://example.org/a?id=5#part", "drops tracking and passwords, keeps the rest")
check(Tidy.url("https://example.org/a?utm_source=x") == "https://example.org/a", "leaves no lone question mark")
check(Tidy.url("chrome://settings") == nil && Tidy.url("file:///a.pdf") == nil && Tidy.url(nil) == nil && Tidy.url("not a url") == nil, "only web pages")
check(Tidy.url("https://hi.wikipedia.org/wiki/%E0%A4%AD?q=a%20b") == "https://hi.wikipedia.org/wiki/%E0%A4%AD?q=a%20b", "leaves other addresses exactly as they were")
check(Tidy.file("file:///Users/x/My%20Papers/report.pdf") == "/Users/x/My Papers/report.pdf" && Tidy.file("https://a.b/c") == nil, "file paths")
check(Tidy.page("report.pdf – Page 3 of 10") == 3 && Tidy.page("report.pdf (page 12 of 40)") == 12 && Tidy.page("Homepage 3 of 4") == nil && Tidy.page("x") == nil, "page numbers")
check(Tidy.isPrivate("News - Google Chrome (Incognito)") && !Tidy.isPrivate("News") && !Tidy.isPrivate(nil), "spots private windows")

print("Writing out")
check(Write.out(clip(" Hi ", web), as: .text) == " Hi ", "plain text is untouched")
check(Write.out(clip(" Hi ", web), as: .withSource) == "“Hi”\n— EdTech in Schools, https://www.example.org/a", "with a web page")
check(Write.out(clip("Hi", pdf), as: .withSource) == "“Hi”\n— report.pdf, p. 3", "with a file and page")
check(Write.out(clip("Hi", web), as: .reference).hasPrefix("EdTech in Schools. example.org. https://www.example.org/a (accessed "), "a web reference")
check(Write.out(clip("Hi", pdf), as: .reference).hasPrefix("report.pdf, p. 3 (copied "), "a file reference")
check(Write.out(clip("Hi", Source(app: "Notes")), as: .withSource) == "“Hi”\n— Notes", "just the app when that's all there is")
check(Write.day(Date(timeIntervalSince1970: 0), zone: TimeZone(identifier: "UTC")!) == "1 January 1970", "dates")
check(Write.markdown([clip("a\nb", web)]).contains("> a\n> b\n\n— [EdTech in Schools](https://www.example.org/a), "), "Markdown")

check(Write.short(" one\n two ", 20) == "one two" && Write.short("alpha beta gamma", 12) == "alpha beta…" && Write.short(String(repeating: "あ", count: 30), 10) == String(repeating: "あ", count: 10) + "…", "short previews")

print("The list")
let first = clip("same", web, days: 1, star: true)
let again = Shelf.adding(clip("same", web), to: [clip("x", pdf), first])
check(again.count == 2 && again[0].id == first.id && again[0].starred && again[0].date == now, "copying again moves it up and keeps its star")
check(Shelf.adding(clip("same", pdf), to: [first]).count == 2, "the same words from elsewhere are kept separately")
check(Shelf.pruned([clip("a", web), clip("b", web, days: 100), clip("c", web, days: 100, star: true)], days: 90, now: now).map(\.text) == ["a", "c"], "lets old ones go, never starred ones")
check(Shelf.pruned((0..<1200).map { clip("\($0)", web) }, days: 90, now: now).count == 1000, "has a limit")
let some = [clip("Tablets were used for tests", web), clip("Another", pdf)]
check(Shelf.search(some, "example TABLETS").count == 1 && Shelf.search(some, "report.pdf").count == 1 && Shelf.search(some, "zzz").isEmpty && Shelf.search(some, " ").count == 2, "search looks in words and sources")
let data = try! JSONEncoder().encode(some)
check(try! JSONDecoder().decode([Clip].self, from: data) == some, "saves and loads")

print(failures == 0 ? "All passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
