precondition(Bundle.main.bundleIdentifier == nil)
let test = Model()
test.paths = ["/Applications/A.app", "|", "/Applications/B.app", "/Applications/C.app"]
test.flags = defaultsOn
test.groups = [:]
test.move(3, 0)
precondition(test.paths[0] == "/Applications/C.app")
test.group(1, 3)
let key = test.paths.last!
test.group(0, 1)
precondition(test.paths[1] == "|")
test.group(0, 2)
precondition(test.groups[key]?.items.count == 3)
let saved = test.layout
let data = try JSONEncoder().encode(saved)
let imported = try JSONDecoder().decode(Layout.self, from: data)
try imported.validate()
test.unpack(key)
precondition(test.groups.isEmpty && test.paths.count == 4)
test.apply(imported)
precondition(test.layout == saved)
var invalid = saved
invalid.theme = -1
precondition((try? invalid.validate()) == nil)
invalid = saved
invalid.flags = []
precondition((try? invalid.validate()) == nil)
invalid = saved
invalid.groups[key]?.items = [key]
precondition((try? invalid.validate()) == nil)
let board = NSPasteboard.withUniqueName()
let h = History()
board.setString("ignored", forType: .string)
h.read(board)
precondition(h.items.isEmpty)
h.change = board.changeCount
for i in 0...16 {
  board.clearContents()
  board.setString(String(i), forType: .string)
  h.read(board)
}
precondition(h.items.count == 15 && h.items.first == "16")
board.clearContents()
board.setString("secret", forType: .string)
board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
h.read(board)
precondition(!h.items.contains("secret"))
h.reset(false)
precondition(h.items.isEmpty)
board.releaseGlobally()
precondition(statusLogo().isTemplate)
print("Layout, import validation, clipboard and status icon passed")
precondition(playerKey(16)?.0 == 40 && playerKey(17)?.0 == 45 && playerKey(18)?.0 == 35)
precondition(playerKey(0) == nil)
let testPreview = Preview()
testPreview.begin("Finder")
testPreview.begin("Safari")
testPreview.leave("Finder")
precondition(testPreview.owner == "Safari" && testPreview.dismissal == nil)
testPreview.leave("Safari")
precondition(testPreview.dismissal != nil)
testPreview.close()
precondition(testPreview.owner == nil)
print("Player shortcuts and hover transitions passed")
