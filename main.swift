import Cocoa
import IOKit.ps
import ScreenCaptureKit
import ServiceManagement
import Sparkle
import SwiftUI

let prefs = UserDefaults.standard
let ws = NSWorkspace.shared
let home = FileManager.default.homeDirectoryForCurrentUser
let dockDomain =
  Bundle.main.bundleIdentifier == "io.github.akro63.XDock"
  ? "com.apple.dock" : (Bundle.main.bundleIdentifier ?? "test") + ".DockFixture"
var guardedDock = false

func run(_ executable: String, _ args: [String]) -> String {
  let p = Process()
  let pipe = Pipe()
  p.executableURL = URL(fileURLWithPath: executable)
  p.arguments = args
  p.standardOutput = pipe
  p.standardError = FileHandle.nullDevice
  do { try p.run() } catch { return "" }
  let data = pipe.fileHandleForReading.readDataToEndOfFile()
  p.waitUntilExit()
  return String(decoding: data, as: UTF8.self)
}

func pinned() -> [String] {
  let d = prefs.persistentDomain(forName: dockDomain)
  let tiles = d?["persistent-apps"] as? [[String: Any]] ?? []
  return tiles.compactMap { tile in
    guard let data = tile["tile-data"] as? [String: Any],
      let file = data["file-data"] as? [String: Any],
      let path = file["_CFURLString"] as? String
    else { return nil }
    return URL(string: path)?.path
  }
}

// Save only the native Dock values that XDock owns.
func replaceDock(_ enabled: Bool) {
  let enabled = enabled && guardedDock
  let old = prefs.dictionary(forKey: "original")
  if enabled == (old != nil) { return }
  let keys = ["autohide", "autohide-delay"]
  if enabled {
    let d = prefs.persistentDomain(forName: dockDomain) ?? [:]
    prefs.set(d.filter { keys.contains($0.key) }, forKey: "original")
    prefs.synchronize()
  }
  for k in keys {
    let v: Any? = enabled ? (k == "autohide" ? true as Any : 1000.0 as Any) : old?[k]
    CFPreferencesSetAppValue(k as CFString, v as CFPropertyList?, dockDomain as CFString)
  }
  CFPreferencesAppSynchronize(dockDomain as CFString)
  if !enabled {
    prefs.removeObject(forKey: "original")
    prefs.synchronize()
  }
  if dockDomain == "com.apple.dock" { _ = run("/usr/bin/killall", ["-u", NSUserName(), "Dock"]) }
}

// Keep the first observation across restarts. A later manual grant must not
// change the outcome of an earlier update.
func recordAccessTransition() {
  guard let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
    prefs.string(forKey: "checkedAccessBuild") != build
  else { return }
  if let screen = prefs.object(forKey: "canCapture") as? Bool,
    let control = prefs.object(forKey: "canControl") as? Bool
  {
    prefs.set(
      [
        "beforeScreen": screen, "beforeControl": control,
        "afterScreen": CGPreflightScreenCaptureAccess(),
        "afterControl": CGPreflightPostEventAccess(),
      ], forKey: "accessAtUpdate")
  } else {
    prefs.removeObject(forKey: "accessAtUpdate")
  }
  prefs.set(build, forKey: "checkedAccessBuild")
}

func accessChange(_ before: Bool?, _ after: Bool?) -> String {
  switch (before, after) {
  case (true, true): return "Доступ сохранился"
  case (true, false): return "Доступ потерян"
  case (false, true): return "Доступ появился"
  case (false, false): return "Доступа не было"
  default: return "Нет данных"
  }
}

func updateAccess() {
  let capture = CGPreflightScreenCaptureAccess()
  let media = CGPreflightPostEventAccess()
  if m.screenAllowed != capture { m.screenAllowed = capture }
  if m.mediaAllowed != media { m.mediaAllowed = media }
  if prefs.object(forKey: "canCapture") == nil || prefs.bool(forKey: "canCapture") != capture {
    prefs.set(capture, forKey: "canCapture")
  }
  if prefs.object(forKey: "canControl") == nil || prefs.bool(forKey: "canControl") != media {
    prefs.set(media, forKey: "canControl")
  }
}
func media(_ code: Int) {
  if m.yandex {
    yandexMedia(code)
    return
  }
  if !CGPreflightPostEventAccess() {
    CGRequestPostEventAccess()
    return
  }
  for state in [0xa, 0xb] {
    let e = NSEvent.otherEvent(
      with: .systemDefined, location: .zero,
      modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)), timestamp: 0,
      windowNumber: 0, context: nil, subtype: 8, data1: (code << 16) | (state << 8), data2: -1)
    e?.cgEvent?.post(tap: .cghidEventTap)
    if state == 0xb && e != nil { prefs.set(Date(), forKey: "lastMediaEvent") }
  }
}

final class Metrics {
  var lastCPU: [UInt32] = [], bytes: UInt64 = 0, time = Date()
  func sample() -> [String] {
    var ticks = host_cpu_load_info()
    var n = mach_msg_type_number_t(MemoryLayout.size(ofValue: ticks) / 4)
    _ = withUnsafeMutablePointer(to: &ticks) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(n)) {
        host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &n)
      }
    }
    let t = ticks.cpu_ticks
    let a = [t.0, t.1, t.2, t.3]
    let delta = zip(a, lastCPU.isEmpty ? [0, 0, 0, 0] : lastCPU).map { $0 &- $1 }
    lastCPU = a
    let cpu =
      100 - Int(Double(delta[2]) * 100 / Double(max(1, delta.map { UInt64($0) }.reduce(0, +))))
    var vm = vm_statistics64()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / 4)
    _ = withUnsafeMutablePointer(to: &vm) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
      }
    }
    let ram =
      Double(vm.internal_page_count + vm.wire_count + vm.compressor_page_count)
      * Double(vm_kernel_page_size) / 1_073_741_824
    var head: UnsafeMutablePointer<ifaddrs>?
    var total: UInt64 = 0
    if getifaddrs(&head) == 0, let start = head {
      defer { freeifaddrs(start) }
      for p in sequence(first: start, next: { $0.pointee.ifa_next }) {
        let x = p.pointee
        if x.ifa_addr?.pointee.sa_family == UInt8(AF_LINK),
          String(cString: x.ifa_name).hasPrefix("en"), let raw = x.ifa_data
        {
          let s = raw.assumingMemoryBound(to: if_data.self).pointee
          total += UInt64(s.ifi_ibytes) + UInt64(s.ifi_obytes)
        }
      }
    }
    let speed =
      Double(total >= bytes && bytes > 0 ? total - bytes : 0)
      / max(0.1, Date().timeIntervalSince(time)) / 1024
    bytes = total
    time = Date()
    var battery = "—"
    var heat = ["Норма", "Тепло", "Жарко", "Перегрев"][
      min(3, ProcessInfo.processInfo.thermalState.rawValue)]
    if let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
      let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef],
      let item = list.first,
      let d = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
      let value = d["Current Capacity"] as? Int
    {
      battery = "\(value)%" + ((d["Is Charging"] as? Bool) == true ? " ϟ" : "")
    }
    let service = IOServiceGetMatchingService(
      kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
    if service != 0 {
      defer { IOObjectRelease(service) }
      if let v = IORegistryEntryCreateCFProperty(
        service, "Temperature" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
        as? NSNumber, (500...8000).contains(v.intValue)
      {
        heat = String(format: "АКБ %.0f°", v.doubleValue / 100)
      }
    }
    return [
      "\(cpu)%", String(format: "%.1f ГБ", ram),
      speed > 1024 ? String(format: "%.1f МБ/с", speed / 1024) : String(format: "%.0f КБ/с", speed),
      battery, heat,
    ]
  }
}

let themes = [Color.cyan, Color.mint, Color.purple, Color.orange]
let labels = ["Лёд", "Мята", "Ирис", "Янтарь"]
let switches = [
  "Автоскрытие", "Часы", "Погода", "Мониторинг", "Музыка", "Предпросмотр окон",
  "Открытые приложения", "Заменять Dock",
]
let defaultsOn = [true, true, false, true, true, false, true, true]
final class Model: ObservableObject {
  @Published var screenAllowed = CGPreflightScreenCaptureAccess()
  @Published var mediaAllowed = CGPreflightPostEventAccess()
  @Published var login = SMAppService.mainApp.status == .enabled
  func setLogin(_ enabled: Bool) {
    do {
      if enabled {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch { NSLog("Login item: %@", error.localizedDescription) }
    login = SMAppService.mainApp.status == .enabled
    if SMAppService.mainApp.status == .requiresApproval {
      SMAppService.openSystemSettingsLoginItems()
    }
  }
  @Published var paths = prefs.stringArray(forKey: "paths") ?? pinned()
  // Preserve existing choices when a later version adds new switches.
  @Published var flags: [Bool] = {
    let saved = prefs.array(forKey: "flags") ?? []
    return defaultsOn.enumerated().map { index, fallback in
      saved.indices.contains(index) ? (saved[index] as? Bool ?? fallback) : fallback
    }
  }()
  @Published var size = prefs.object(forKey: "size") as? Double ?? 40
  @Published var zoom = prefs.object(forKey: "zoom") as? Double ?? 1.24
  @Published var duration = prefs.object(forKey: "duration") as? Double ?? 0.18
  @Published var theme = prefs.integer(forKey: "theme")
  @Published var city = prefs.string(forKey: "city") ?? ""
  @Published var groups =
    (try? JSONDecoder().decode(
      [String: StackFolder].self, from: prefs.data(forKey: "groups") ?? Data())) ?? [:]
  @Published var yandex = prefs.bool(forKey: "yandex")
  @Published var clipboard = prefs.bool(forKey: "clipboard") {
    didSet {
      history.reset(clipboard)
      prefs.set(clipboard, forKey: "clipboard")
    }
  }
  @Published var opacity = prefs.object(forKey: "opacity") as? Double ?? 0.55
  @Published var conditions = ""
  @Published var weather = "—"
  @Published var values = ["—", "—", "—", "—", "—"]
  @Published var now = Date()
  @Published var active = Set<String>()
  @Published var extra = [String]()
  var accent: Color { themes[theme] }
  var update: () -> Void = {}
  func save() {
    for (k, v) in [
      "paths": paths as Any, "flags": flags, "size": size, "zoom": zoom, "duration": duration,
      "theme": theme, "city": city,
    ] { prefs.set(v, forKey: k) }
    prefs.set(try? JSONEncoder().encode(groups), forKey: "groups")
    prefs.set(yandex, forKey: "yandex")
    prefs.set(opacity, forKey: "opacity")
    apps()
    update()
  }
  func apps() {
    let apps = ws.runningApplications.filter { $0.activationPolicy == .regular }
    let ids = Set(apps.compactMap { $0.bundleIdentifier })
    if ids != active { active = ids }
    let pinnedIDs = (paths + groups.values.flatMap { $0.items }).compactMap {
      Bundle(path: $0)?.bundleIdentifier
    }
    let rest = apps.filter {
      !pinnedIDs.contains($0.bundleIdentifier ?? "") && $0.bundleIdentifier != "com.apple.finder"
    }.compactMap { $0.bundleURL?.path }
    if rest != extra { extra = rest }
  }
  func forecast() {
    guard flags[2], !city.isEmpty else { return }
    let name = city
    let url = URL(string: "https://wttr.in")!.appendingPathComponent(name).appending(queryItems: [
      URLQueryItem(name: "format", value: "%t|%C · Ветер %w · Влажность %h"),
      URLQueryItem(name: "lang", value: "ru"),
    ])
    URLSession.shared.dataTask(with: url) { data, resp, _ in
      let s = String(decoding: data ?? Data(), as: UTF8.self).trimmingCharacters(
        in: .whitespacesAndNewlines)
      DispatchQueue.main.async {
        if name == self.city {
          let parts = s.components(separatedBy: "|")
          self.weather = parts[0].contains("°") && parts[0].count < 12 ? parts[0] : "—"
          self.conditions = parts.count == 2 ? String(parts[1].prefix(96)) : ""
        }
      }
    }.resume()
  }
  func pick() {
    let p = NSOpenPanel()
    p.canChooseDirectories = true
    p.canChooseFiles = true
    p.allowsMultipleSelection = true
    if p.runModal() == .OK {
      for url in p.urls where !paths.contains(url.path) { paths.append(url.path) }
      save()
    }
  }
}
let m = Model()
var settings: NSWindow?
func showSettings() {
  if settings == nil {
    let w = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 560, height: 620),
      styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
    w.title = "XDock"
    w.isReleasedWhenClosed = false
    w.contentView = NSHostingView(rootView: Options(model: m))
    w.center()
    settings = w
  }
  NSApp.activate(ignoringOtherApps: true)
  settings?.makeKeyAndOrderFront(nil)
}
struct Options: View {
  @ObservedObject var model: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Image(systemName: "square.stack.3d.up.fill").foregroundStyle(model.accent)
        Text("XDock")
        Spacer()
        Text(
          Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "XDock"
        ).font(.caption).foregroundStyle(.secondary)
      }.font(.title.bold())
      TabView {
        Form {
          Picker("Акцент", selection: $model.theme) {
            ForEach(0..<4) { i in Text(labels[i]).tag(i) }
          }.pickerStyle(.segmented)
          HStack {
            ForEach(0..<4) { i in
              Button {
                model.theme = i
                model.opacity = [0.55, 0.36, 0.68, 0.78][i]
                model.zoom = [1.24, 1.14, 1.32, 1.2][i]
              } label: {
                Label(["Север", "Бриз", "Сумерки", "Закат"][i], systemImage: "circle.fill")
                  .foregroundStyle(themes[i])
              }
            }
          }
          Slider(value: $model.opacity, in: 0.15...0.92) { Text("Плотность стекла") }
          Slider(value: $model.size, in: 30...54, step: 1) { Text("Иконки  \(Int(model.size))") }
          Slider(value: $model.zoom, in: 1...1.5) { Text("Увеличение") }
          Slider(value: $model.duration, in: 0.08...0.45) { Text("Длительность") }
          Toggle(
            "Запуск при входе", isOn: Binding(get: { model.login }, set: { model.setLogin($0) }))
          ForEach([0, 6, 7], id: \.self) { i in Toggle(switches[i], isOn: $model.flags[i]) }
          Text("Чтобы вернуть стандартную панель, отключите замену Dock или завершите XDock.").font(
            .callout
          ).foregroundStyle(.secondary)
        }.formStyle(.grouped).tabItem { Label("Стиль", systemImage: "paintpalette") }
        Form {
          ForEach(1..<6) { i in Toggle(switches[i], isOn: $model.flags[i]) }
          Picker("Плеер", selection: $model.yandex) {
            Text("Системный").tag(false)
            Text("Яндекс Музыка").tag(true)
          }
          Toggle("История буфера обмена", isOn: $model.clipboard)
          Text(
            "Последние 15 текстов хранятся в памяти до выхода или отключения. Немаркированные пароли тоже могут попасть в историю."
          ).font(.caption)
          TextField("Город", text: $model.city)
          Text(
            "При включённой погоде название города передаётся wttr.in. Для миниатюр нужна запись экрана, для медиаклавиш — управление Mac."
          ).font(.caption)
          Button("Разрешения на запись экрана") {
            ws.open(
              URL(
                string:
                  "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
          }
        }.formStyle(.grouped).tabItem { Label("Виджеты", systemImage: "square.grid.2x2") }
        Form {
          if let result = prefs.dictionary(forKey: "accessAtUpdate") as? [String: Bool] {
            Section("При первом запуске этой версии") {
              LabeledContent(
                "Запись экрана", value: accessChange(result["beforeScreen"], result["afterScreen"]))
              LabeledContent(
                "Медиаклавиши", value: accessChange(result["beforeControl"], result["afterControl"])
              )
            }
          }
          Section("Миниатюры окон") {
            Text(
              model.screenAllowed
                ? "Запись экрана разрешена" : "Нет доступа к записи экрана")
            Button("Настроить миниатюры") {
              model.flags[5] = true
              model.save()
              if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
              if !CGPreflightScreenCaptureAccess() {
                ws.open(
                  URL(
                    string:
                      "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
                  )!)
              }
            }
          }
          Section("Управление музыкой") {
            Text(
              model.mediaAllowed
                ? "Медиаклавиши доступны" : "Нет доступа к управлению Mac")
            Button("Настроить медиаклавиши") {
              if !CGPreflightPostEventAccess() { CGRequestPostEventAccess() }
              if !CGPreflightPostEventAccess() {
                ws.open(
                  URL(
                    string:
                      "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
                  )!)
              }
            }
          }
          Text(
            "Включите XDock в системных настройках. Если macOS предложит перезапуск, подтвердите его."
          ).font(.callout)
        }.formStyle(.grouped).tabItem { Label("Доступ", systemImage: "lock") }
        VStack {
          List {
            ForEach(model.paths.indices, id: \.self) { i in
              HStack {
                let path = model.paths.indices.contains(i) ? model.paths[i] : ""
                Text(
                  path == "|"
                    ? "Разделитель"
                    : model.groups[path]?.name ?? FileManager.default.displayName(atPath: path))
                Spacer()
                Button("↑") {
                  model.paths.swapAt(i, i - 1)
                  model.save()
                }.disabled(i == 0)
                Button("↓") {
                  model.paths.swapAt(i, i + 1)
                  model.save()
                }.disabled(i + 1 == model.paths.count)
                Button("−") {
                  model.groups.removeValue(forKey: model.paths[i])
                  model.paths.remove(at: i)
                  model.save()
                }
              }.buttonStyle(.borderless)
            }
          }
          HStack {
            Button("Приложение или папка…") { model.pick() }
            Button("Разделитель") {
              model.paths.append("|")
              model.save()
            }
          }
        }.padding().tabItem { Label("Панель", systemImage: "dock.rectangle") }
        Diagnostics(model: model).tabItem { Label("Диагностика", systemImage: "stethoscope") }
      }
      HStack {
        Button("Завершить XDock") { NSApp.terminate(nil) }
        Menu("Копии") {
          Button("Экспорт…") { model.transfer(false) }
          Button("Импорт…") { model.transfer(true) }
          Button("Показать копии") {
            try? FileManager.default.createDirectory(
              at: backupFolder, withIntermediateDirectories: true)
            ws.open(backupFolder)
          }
        }
        Spacer()
        Button("Применить") {
          model.save()
          model.forecast()
          settings?.orderOut(nil)
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(20).frame(width: 560, height: 620).tint(model.accent).preferredColorScheme(.dark)
  }
}

final class Preview {
  var panel: NSPanel?
  var pending: DispatchWorkItem?
  var dismissal: DispatchWorkItem?
  var owner: String?
  var testing = false
  func close() {
    pending?.cancel()
    dismissal?.cancel()
    panel?.orderOut(nil)
    panel = nil
    owner = nil
    testing = false
  }
  func begin(_ id: String) {
    close()
    owner = id
  }
  func leave(_ id: String) {
    guard owner == id, !testing else { return }
    dismissal?.cancel()
    let job = DispatchWorkItem { [weak self] in if self?.owner == id { self?.close() } }
    dismissal = job
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: job)
  }
  func request(_ id: String, test: Bool = false) {
    begin(id)
    testing = test
    guard test || m.flags[5] else {
      checks.previewStatus = "Включите предпросмотр во вкладке «Виджеты»."
      return
    }
    guard !id.isEmpty,
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: id).first
    else {
      checks.previewStatus = "Приложение не запущено."
      return
    }
    let job = DispatchWorkItem { [weak self] in
      guard let self, let current = self.pending else { return }
      guard CGPreflightScreenCaptureAccess() else {
        checks.previewStatus = "Нет доступа к записи экрана."
        return
      }
      let anchor = test ? agent.target.midX : NSEvent.mouseLocation.x
      Task { @MainActor in
        do {
          let content = try await SCShareableContent.excludingDesktopWindows(
            true, onScreenWindowsOnly: true)
          guard !current.isCancelled else { return }
          let candidates = content.windows.filter {
            $0.owningApplication?.processID == app.processIdentifier && $0.windowLayer == 0
              && $0.frame.width > 60 && $0.frame.height > 40
          }
          let list =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
            as? [[String: Any]] ?? []
          let order = list.compactMap { $0[kCGWindowNumber as String] as? UInt32 }
          guard
            let window = order.compactMap({ id in candidates.first { $0.windowID == id } }).first
              ?? candidates.first
          else {
            checks.previewStatus = "Нет видимого окна. Разверните окно на текущем рабочем столе."
            return
          }
          let config = SCStreamConfiguration()
          let scale = min(640 / window.frame.width, 360 / window.frame.height)
          config.width = max(1, Int(window.frame.width * scale))
          config.height = max(1, Int(window.frame.height * scale))
          config.showsCursor = false
          let filter = SCContentFilter(desktopIndependentWindow: window)
          let captured = try await SCScreenshotManager.captureImage(
            contentFilter: filter, configuration: config)
          guard !current.isCancelled, let screen = agent.panel.screen ?? NSScreen.screens.first
          else { return }
          self.show(captured, anchor: anchor, screen: screen)
          prefs.set(Date(), forKey: "lastPreview")
          checks.previewStatus =
            "Миниатюра показана в " + Date().formatted(date: .omitted, time: .standard)
          if test {
            try await Task.sleep(nanoseconds: 5_000_000_000)
            if !current.isCancelled { self.close() }
          }
        } catch {
          if !current.isCancelled {
            checks.previewStatus = "Ошибка захвата — " + error.localizedDescription
          }
        }
      }
    }
    pending = job
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.32, execute: job)
  }
  func show(_ image: CGImage, anchor: CGFloat, screen: NSScreen) {
    let rect = NSRect(
      x: min(max(screen.frame.minX + 8, anchor - 168), screen.frame.maxX - 344),
      y: agent.target.maxY + 5, width: 336, height: 196)
    let w = NSPanel(
      contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    w.hidesOnDeactivate = false
    w.isOpaque = false
    w.backgroundColor = .clear
    w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    w.level = .popUpMenu
    w.ignoresMouseEvents = true
    let view = NSImageView(frame: NSRect(origin: .zero, size: rect.size))
    view.wantsLayer = true
    view.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.86).cgColor
    view.layer?.cornerRadius = 16
    view.layer?.masksToBounds = true
    view.imageScaling = .scaleProportionallyUpOrDown
    view.image = NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
    w.contentView = view
    w.orderFrontRegardless()
    panel = w
  }
}
let preview = Preview()

final class Hover: ObservableObject { @Published var value = false }
struct AppTile: View {
  let path: String
  let size: Double
  let live: Bool
  var slot: Int? = nil
  @StateObject private var hover = Hover()
  var hovered: Bool { hover.value }
  var body: some View {
    let ident = Bundle(path: path)?.bundleIdentifier ?? ""
    Button {
      ws.open(URL(fileURLWithPath: path))
    } label: {
      Image(nsImage: ws.icon(forFile: path)).resizable().frame(width: size, height: size)
        .scaleEffect(hovered ? m.zoom : 1).offset(y: hovered ? -5 : 0)
        .overlay(alignment: .bottom) {
          if live {
            Capsule().fill(themes[ident.utf8.reduce(0) { ($0 + Int($1)) % themes.count }]).frame(
              width: 10, height: 3
            ).offset(y: 4)
          }
        }
        .animation(.spring(duration: m.duration, bounce: 0.22), value: hovered)
    }.buttonStyle(.plain).help(FileManager.default.displayName(atPath: path))
      .onHover { inside in
        hover.value = inside
        if inside { preview.request(ident) } else { preview.leave(ident) }
      }
      .contextMenu {
        if let slot {
          Menu("Объединить с…") {
            ForEach(m.paths.indices, id: \.self) { i in
              if i != slot && m.paths[i] != "|" {
                Button(
                  m.groups[m.paths[i]]?.name ?? FileManager.default.displayName(atPath: m.paths[i])
                ) { m.group(slot, i) }
              }
            }
          }
        }
        Button("Показать в Finder") { ws.activateFileViewerSelecting([URL(fileURLWithPath: path)]) }
        if !m.paths.contains(path) {
          Button("Закрепить") {
            m.paths.append(path)
            m.save()
          }
        }
        if live && ident != "com.apple.finder" {
          Button("Завершить приложение") {
            NSRunningApplication.runningApplications(withBundleIdentifier: ident).first?.terminate()
          }
        }
      }
  }
}
struct Bar: View {
  @StateObject private var wave = Wave()
  @ObservedObject var model: Model
  var line: some View {
    Capsule().fill(.white.opacity(0.23)).frame(width: 1, height: 30).padding(.horizontal, 4)
  }
  func tile(_ path: String) -> some View {
    AppTile(
      path: path, size: model.size,
      live: model.active.contains(Bundle(path: path)?.bundleIdentifier ?? ""))
  }
  func control(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(
        width: 25, height: 34
      ).contentShape(Rectangle())
    }.buttonStyle(.plain).help(title)
  }
  func metric(_ symbol: String, _ value: String, _ color: Color) -> some View {
    VStack(spacing: 4) {
      Image(systemName: symbol).foregroundStyle(color).font(.system(size: 13, weight: .medium))
      Text(value).font(.system(size: 10, weight: .semibold, design: .rounded)).monospacedDigit()
    }.frame(minWidth: 34)
  }
  var body: some View {
    HStack(spacing: 4) {
      tile("/System/Library/CoreServices/Finder.app")
      ForEach(model.paths.indices, id: \.self) { i in
        let p = model.paths[i]
        if p == "|" { line } else { Pin(i: i, path: p, wave: wave) }
      }
      if model.flags[6] && !model.extra.isEmpty {
        line
        ForEach(model.extra.prefix(4), id: \.self) { p in tile(p) }
      }
      line
      if model.flags[4] {
        HStack(spacing: 6) {
          control("backward.fill", "Предыдущий") { media(18) }
          control("playpause.fill", "Пауза или воспроизведение") { media(16) }
          control("forward.fill", "Следующий") { media(17) }
        }.padding(.horizontal, 5).padding(.vertical, 4).background(
          .white.opacity(0.09), in: Capsule()
        ).card(4)
      }
      if model.flags[3] {
        Button {
          ws.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
        } label: {
          HStack(spacing: 7) {
            metric("cpu", model.values[0], model.accent)
            metric("memorychip", model.values[1], .purple)
            metric("arrow.up.arrow.down", model.values[2], .blue).frame(width: 62)
            metric("battery.75percent", model.values[3], .mint)
            metric("thermometer.medium", model.values[4], .orange)
          }.padding(.horizontal, 10).frame(height: 44).background(
            .black.opacity(0.34), in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain).card(3)
      }
      if model.flags[2] { metric("cloud.sun.fill", model.weather, .yellow).card(2) }
      if model.flags[1] {
        Button {
          ws.open(URL(fileURLWithPath: "/System/Applications/Calendar.app"))
        } label: {
          VStack(spacing: 1) {
            Text(model.now, format: .dateTime.hour().minute()).font(
              .system(size: 17, weight: .semibold, design: .rounded)
            ).monospacedDigit()
            Text(model.now, format: .dateTime.weekday(.abbreviated).day().month(.abbreviated)).font(
              .system(size: 10, weight: .medium)
            ).foregroundStyle(model.accent)
          }.frame(width: 70)
        }.buttonStyle(.plain).card(1)
      }
      line
      if model.clipboard { control("clipboard", "Буфер обмена") { history.menu() } }
      control("folder.fill", "Загрузки") { ws.open(home.appendingPathComponent("Downloads")) }
        .foregroundStyle(model.accent)
      control("trash", "Корзина") { ws.open(URL(string: "trash://")!) }
      control("slider.horizontal.3", "Настройки XDock") { showSettings() }
    }.foregroundStyle(.white).padding(.horizontal, 16).frame(height: model.size + 26)
      .background(
        LinearGradient(
          colors: [model.accent.opacity(0.21), .white.opacity(0.04), model.accent.opacity(0.1)],
          startPoint: .topLeading, endPoint: .bottomTrailing), in: Capsule()
      )
      .background(Color(red: 0.015, green: 0.055, blue: 0.10).opacity(model.opacity), in: Capsule())
      .glassEffect(.clear, in: Capsule())
      .overlay(Capsule().stroke(.white.opacity(0.23), lineWidth: 1))
      .fixedSize().padding(.vertical, 16).padding(.horizontal, 3)
      .environment(\.locale, Locale(identifier: "ru_RU")).preferredColorScheme(.dark)
  }
}

final class Agent: NSObject, NSApplicationDelegate, SPUUpdaterDelegate {
  func updater(_ updater: SPUUpdater, willInstallUpdate item: SUAppcastItem) {
    do { try m.backup("before-update") } catch {
      NSLog("Backup failed %@", error.localizedDescription)
    }
  }
  private var updater: SPUStandardUpdaterController!
  @objc func checkUpdates() { updater.checkForUpdates(nil) }
  @objc func toggleUpdates(_ item: NSMenuItem) {
    let enabled = !updater.updater.automaticallyChecksForUpdates
    updater.updater.automaticallyChecksForUpdates = enabled
    updater.updater.automaticallyDownloadsUpdates = enabled
    item.state = enabled ? .on : .off
  }
  let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let panel = NSPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  let metrics = Metrics()
  var shown = true, until = Date().addingTimeInterval(6), last = Date.distantPast
  var host: NSHostingView<AnyView>!
  var target = NSRect.zero
  func applicationDidFinishLaunching(_ n: Notification) {
    if NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier!)
      .count > 1
    {
      exit(0)
    }
    status.button?.image = statusLogo()
    status.button?.toolTip = "XDock"
    if let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
      prefs.string(forKey: "checkedAccessBuild") != build, prefs.object(forKey: "paths") != nil
    {
      try? m.backup("startup")
    }
    guardedDock = startRecovery()
    history.reset(m.clipboard)
    updater = SPUStandardUpdaterController(
      startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
    let menu = NSMenu()
    for (title, action) in [
      ("Настройки XDock…", #selector(options)), ("Показать панель", #selector(reveal)),
      ("Проверить обновления…", #selector(checkUpdates)),
      ("Автообновления", #selector(toggleUpdates(_:))),
      ("Завершить XDock", #selector(quit)),
    ] {
      let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
      item.target = self
      if action == #selector(toggleUpdates(_:)) {
        item.state = updater.updater.automaticallyChecksForUpdates ? .on : .off
      }
    }
    status.menu = menu
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.level = .statusBar
    panel.hasShadow = false
    panel.collectionBehavior = [
      .canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle,
    ]
    if CommandLine.arguments.contains("--login") && !m.login { m.setLogin(true) }
    panel.hidesOnDeactivate = false
    panel.isFloatingPanel = true
    panel.becomesKeyOnlyIfNeeded = true
    if prefs.object(forKey: "paths") == nil { prefs.set(m.paths, forKey: "paths") }
    m.apps()
    if m.flags[3] { m.values = metrics.sample() }
    m.update = { [weak self] in
      replaceDock(m.flags[7])
      self?.rebuild()

    }
    rebuild()
    panel.orderFrontRegardless()
    replaceDock(m.flags[7])
    m.forecast()
    recordAccessTransition()
    let lostScreen = prefs.bool(forKey: "canCapture") && !CGPreflightScreenCaptureAccess()
    let lostMedia = prefs.bool(forKey: "canControl") && !CGPreflightPostEventAccess()
    updateAccess()
    if lostScreen || lostMedia {
      DispatchQueue.main.async {
        let alert = NSAlert()
        alert.messageText = "Проверьте доступ XDock"
        let names = [lostScreen ? "запись экрана" : nil, lostMedia ? "управление Mac" : nil]
          .compactMap { $0 }
        alert.informativeText =
          "Ранее были доступны: " + names.joined(separator: ", ")
          + ". Параметры панели сохранены. Чтобы вернуть доступ, откройте вкладку «Доступ» в настройках XDock."
        alert.addButton(withTitle: "Настройки XDock")
        alert.addButton(withTitle: "Позже")
        if alert.runModal() == .alertFirstButtonReturn { showSettings() }
      }
    }
    if CommandLine.arguments.contains("--setup-access") {
      m.flags[5] = true
      prefs.set(m.flags, forKey: "flags")
      DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess() }
        if !CGPreflightPostEventAccess() { CGRequestPostEventAccess() }
      }
    }
    Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { _ in m.forecast() }
    Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      guard let self else { return }
      if settings?.isVisible == true { updateAccess() }
      if m.clipboard { history.read(.general) }
      guard self.shown else { return }
      if m.flags[1] { m.now = Date() }
      if m.flags[3] { m.values = self.metrics.sample() }
    }
    for event in [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
    ] {
      ws.notificationCenter.addObserver(forName: event, object: nil, queue: .main) {
        [weak self] _ in
        let prior = m.extra
        m.apps()
        if prior != m.extra && m.flags[6] { self?.rebuild() }
      }
    }
    Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in self?.tick() }
  }
  func rebuild() {
    guard let screen = NSScreen.screens.first else { return }
    let view = Bar(model: m)
    let measured = NSHostingView(rootView: view).fittingSize
    let ratio = min(1, (screen.frame.width - 18) / max(1, measured.width))
    let w = ceil(measured.width * ratio)
    let h = ceil(measured.height * ratio)
    host = NSHostingView(rootView: AnyView(view.scaleEffect(ratio).frame(width: w, height: h)))
    panel.contentView = host
    target = NSRect(
      x: round(screen.frame.midX - w / 2), y: screen.frame.minY - 9, width: w, height: h)
    panel.setFrame(target, display: true)
    shown = true
    until = Date().addingTimeInterval(4)
  }
  @objc func reveal() {
    until = Date().addingTimeInterval(8)
    tick()
  }
  @objc func options() { showSettings() }
  @objc func quit() { NSApp.terminate(nil) }
  func applicationDidChangeScreenParameters(_ n: Notification) { if host != nil { rebuild() } }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showSettings()
    return true
  }
  func applicationWillTerminate(_ n: Notification) {
    updateAccess()
    replaceDock(false)
    pipeToRecovery.fileHandleForWriting.closeFile()
  }
  func tick() {
    if shown && !m.flags[0] { return }
    let point = NSEvent.mouseLocation
    let inside =
      point.x >= target.minX && point.x <= target.maxX && point.y >= target.minY + 9
      && point.y <= (shown ? target.maxY : target.minY + 13)
    if inside { last = Date() }
    let want = !m.flags[0] || Date() < until || Date().timeIntervalSince(last) < 0.42
    guard want != shown else { return }
    shown = want
    if !shown {
      if !preview.testing { preview.close() }
    } else {
      m.now = Date()
      if m.flags[3] { m.values = metrics.sample() }
    }
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = m.duration
      panel.animator().setFrame(
        want ? target : target.offsetBy(dx: 0, dy: -target.height), display: true)
    }
  }
}
let app = NSApplication.shared
let agent = Agent()
app.setActivationPolicy(.accessory)
app.delegate = agent
if CommandLine.arguments.contains("--settings") {
  DispatchQueue.main.asyncAfter(deadline: .now() + 1) { showSettings() }
}
app.run()
