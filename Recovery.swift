import Foundation

// EOF on the inherited pipe also covers SIGKILL and uncaught exceptions.
let id = CommandLine.arguments[1]
let token = CommandLine.arguments[2]
let domain = (id == "io.github.akro63.XDock" ? "com.apple.dock" : id + ".DockFixture") as CFString
_ = FileHandle.standardInput.readDataToEndOfFile()
CFPreferencesAppSynchronize(id as CFString)
guard CFPreferencesCopyAppValue("session" as CFString, id as CFString) as? String == token,
  let old = CFPreferencesCopyAppValue("original" as CFString, id as CFString) as? [String: Any]
else { exit(0) }
for key in ["autohide", "autohide-delay"] {
  CFPreferencesSetAppValue(key as CFString, old[key] as CFPropertyList?, domain)
}
guard CFPreferencesAppSynchronize(domain) else { exit(1) }
CFPreferencesSetAppValue("original" as CFString, nil, id as CFString)
CFPreferencesAppSynchronize(id as CFString)
if domain as String == "com.apple.dock" {
  let proc = Process()
  proc.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
  proc.arguments = ["-u", NSUserName(), "Dock"]
  try proc.run()
  proc.waitUntilExit()
}
