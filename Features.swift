import Cocoa
import Security
import SwiftUI
import UniformTypeIdentifiers

struct StackFolder: Codable, Equatable {
  var name: String
  var items: [String]
}
struct Layout: Codable, Equatable {
  var paths: [String], flags: [Bool], size: Double, zoom: Double, duration: Double, theme: Int,
    city: String
  var opacity: Double, groups: [String: StackFolder], yandex: Bool
  func validate() throws {
    guard flags.count == defaultsOn.count, themes.indices.contains(theme), (30...54).contains(size),
      (1...1.5).contains(zoom), (0.08...0.45).contains(duration), (0.15...0.92).contains(opacity),
      city.count <= 256, paths.count <= 256, groups.count <= 64,
      groups.allSatisfy({ key, g in
        key.hasPrefix("stack-") && paths.filter { $0 == key }.count == 1 && !g.items.isEmpty
          && g.items.count <= 128 && g.name.count <= 80
      }),
      paths.allSatisfy({ $0 == "|" || groups[$0] != nil || $0.hasPrefix("/") }),
      groups.values.flatMap({ $0.items }).allSatisfy({ $0.hasPrefix("/") })
    else { throw CocoaError(.fileReadCorruptFile) }
  }
}
let backupFolder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[
  0
].appendingPathComponent(Bundle.main.bundleIdentifier ?? "XDock").appendingPathComponent("Backups")
extension Model {
  var layout: Layout {
    Layout(
      paths: paths, flags: flags, size: size, zoom: zoom, duration: duration, theme: theme,
      city: city, opacity: opacity, groups: groups, yandex: yandex)
  }
  func backup(_ label: String) throws {
    try FileManager.default.createDirectory(
      at: backupFolder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let url = backupFolder.appendingPathComponent(
      label + "-" + String(Int(Date().timeIntervalSince1970)) + ".json")
    try JSONEncoder().encode(layout).write(to: url, options: .atomic)
  }
  func transfer(_ reading: Bool) {
    do {
      if reading {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json]
        guard p.runModal() == .OK, let url = p.url else { return }
        guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? Int.max) <= 1_048_576
        else { throw CocoaError(.fileReadTooLarge) }
        let l = try JSONDecoder().decode(Layout.self, from: Data(contentsOf: url))
        try l.validate()
        let a = NSAlert()
        a.messageText = "Восстановить панель из файла?"
        a.informativeText =
          "Ярлыков и разделителей — \(l.paths.count). Замена Dock — \(l.flags[7] ? "да":"нет"). Погода — \(l.flags[2] ? "город будет отправлен wttr.in":"выключена"). Текущие настройки сохранятся в резервной копии."
        a.addButton(withTitle: "Восстановить")
        a.addButton(withTitle: "Отмена")
        guard a.runModal() == .alertFirstButtonReturn else { return }
        try backup("import")
        apply(l)
        save()
        forecast()
      } else {
        let p = NSSavePanel()
        p.nameFieldStringValue = "XDock.json"
        p.allowedContentTypes = [.json]
        if p.runModal() == .OK, let url = p.url {
          try JSONEncoder().encode(layout).write(to: url, options: .atomic)
        }
      }
    } catch { NSAlert(error: error).runModal() }
  }
  func apply(_ l: Layout) {
    paths = l.paths
    flags = l.flags
    size = l.size
    zoom = l.zoom
    duration = l.duration
    theme = l.theme
    city = l.city
    opacity = l.opacity
    groups = l.groups
    yandex = l.yandex
  }
  func move(_ source: Int, _ target: Int) {
    guard paths.indices.contains(source), paths.indices.contains(target), source != target else {
      return
    }
    let p = paths.remove(at: source)
    paths.insert(p, at: target)
    save()
  }
  func group(_ i: Int, _ j: Int) {
    guard paths.indices.contains(i), paths.indices.contains(j), i != j, paths[i].hasPrefix("/"),
      paths[j].hasPrefix("/") || groups[paths[j]] != nil
    else { return }
    let dest = paths[j]
    if groups[dest] != nil {
      groups[dest]?.items.append(paths[i])
    } else {
      let key = "stack-" + UUID().uuidString
      groups[key] = StackFolder(name: "Подборка", items: [dest, paths[i]])
      paths[j] = key
    }
    paths.remove(at: i)
    save()
  }
  func unpack(_ key: String) {
    guard let i = paths.firstIndex(of: key), let group = groups.removeValue(forKey: key) else {
      return
    }
    paths.replaceSubrange(i...i, with: group.items)
    save()
  }
  func rename(_ key: String) {
    let a = NSAlert()
    a.messageText = "Название папки"
    let field = NSTextField(string: groups[key]?.name ?? "")
    field.frame = NSRect(x: 0, y: 0, width: 260, height: 24)
    a.accessoryView = field
    a.addButton(withTitle: "Сохранить")
    a.addButton(withTitle: "Отмена")
    a.window.initialFirstResponder = field
    NSApp.activate(ignoringOtherApps: true)
    if a.runModal() == .alertFirstButtonReturn, !field.stringValue.isEmpty {
      groups[key]?.name = String(field.stringValue.prefix(80))
      save()
    }
  }
}
final class History {
  var items = [String]()
  var change: Int?
  func reset(_ enabled: Bool) {
    items = []
    change = enabled ? NSPasteboard.general.changeCount : nil
  }
  func read(_ board: NSPasteboard) {
    guard let last = change, last != board.changeCount else { return }
    change = board.changeCount
    let types = board.types ?? []
    guard types.contains(.string), !types.contains(.fileURL),
      !types.contains(where: { type in
        ["concealed", "transient", "autogenerated", "password"].contains(
          where: type.rawValue.lowercased().contains)
      }),
      let s = board.string(forType: .string), !s.isEmpty, s.utf8.count <= 8192
    else { return }
    items.removeAll { $0 == s }
    items.insert(s, at: 0)
    items = Array(items.prefix(15))
  }
  func menu() {
    let menu = NSMenu()
    if items.isEmpty { menu.addItem(withTitle: "История пуста", action: nil, keyEquivalent: "") }
    for (i, s) in items.enumerated() {
      let item = menu.addItem(
        withTitle: String(s.prefix(48)).replacingOccurrences(of: "\n", with: " "),
        action: #selector(copyItem(_:)), keyEquivalent: "")
      item.tag = i
      item.target = self
    }
    menu.addItem(.separator())
    menu.addItem(withTitle: "Очистить историю", action: #selector(clear), keyEquivalent: "")
      .target = self
    menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
  }
  @objc func clear() { items = [] }
  @objc func copyItem(_ item: NSMenuItem) {
    guard items.indices.contains(item.tag) else { return }
    let board = NSPasteboard.general
    board.clearContents()
    board.setString(items[item.tag], forType: .string)
  }
}
let history = History()
let yandexID = "ru.yandex.desktop.music"
final class Checks: ObservableObject {
  @Published var previewStatus = "Наведите курсор на значок открытого приложения."
  @Published var playerStatus = "Команд ещё не было."
}
let checks = Checks()
func playerKey(_ code: Int) -> (CGKeyCode, String)? {
  switch code {
  case 16: return (40, "K")
  case 17: return (45, "N")
  case 18: return (35, "P")
  default: return nil
  }
}
func yandexMedia(_ code: Int) {
  guard let (key, name) = playerKey(code) else { return }
  guard let player = NSRunningApplication.runningApplications(withBundleIdentifier: yandexID).first
  else {
    guard let url = ws.urlForApplication(withBundleIdentifier: yandexID) else {
      checks.playerStatus = "Яндекс Музыка не установлена."
      return
    }
    checks.playerStatus =
      ws.open(url) ? "Плеер запускается. Повторите команду." : "Не удалось открыть плеер."
    return
  }
  guard CGPreflightPostEventAccess(), AXIsProcessTrusted() else {
    checks.playerStatus = "Откройте «Доступ» и разрешите управление Mac."
    return
  }
  let app = AXUIElementCreateApplication(player.processIdentifier)
  AXUIElementSetMessagingTimeout(app, 0.12)
  func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    AXUIElementCopyAttributeValue(node, key as CFString, &value)
    return value
  }
  if let focus = attribute(app, kAXFocusedUIElementAttribute),
    CFGetTypeID(focus) == AXUIElementGetTypeID()
  {
    let node = focus as! AXUIElement
    if let role = attribute(node, kAXRoleAttribute) as? String,
      ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role)
    {
      checks.playerStatus = "Выйдите из поля ввода Яндекс Музыки и повторите."
      return
    }
  }
  guard !player.isTerminated,
    let down = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: true),
    let up = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)
  else {
    checks.playerStatus = "Не удалось создать команду."
    return
  }
  down.flags = []
  up.flags = []
  down.postToPid(player.processIdentifier)
  up.postToPid(player.processIdentifier)
  checks.playerStatus = "Клавиша " + name + " отправлена в Яндекс Музыку. Проверьте реакцию плеера."
}
private let signingLabel: String = {
  var code: SecStaticCode?
  var details: CFDictionary?
  guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess,
    let code,
    SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &details)
      == errSecSuccess,
    let data = details as? [String: Any]
  else { return "Не удалось проверить" }
  guard let certificates = data[kSecCodeInfoCertificates as String] as? [SecCertificate],
    let leaf = certificates.first
  else { return "Ad hoc" }
  return SecCertificateCopySubjectSummary(leaf) as String? ?? "Сертификат"
}()
struct Diagnostics: View {
  @ObservedObject var state = checks
  @ObservedObject var model: Model
  var body: some View {
    Form {
      Section("Миниатюры окон") {
        Text(model.screenAllowed ? "Запись экрана разрешена" : "Нет доступа к записи экрана")
        Text(state.previewStatus)
        Button("Показать окно Finder на 5 секунд") {
          preview.request("com.apple.finder", test: true)
        }
        Text("Откройте окно Finder на текущем рабочем столе перед проверкой.").font(.caption)
      }
      Section("Яндекс Музыка") {
        Text(
          model.mediaAllowed && AXIsProcessTrusted()
            ? "Управление разрешено" : "Проверьте универсальный доступ")
        Text(model.yandex ? "Выбран плеер Яндекс Музыка" : "На панели выбран системный плеер")
        Text(state.playerStatus)
        HStack {
          Button("Назад") { yandexMedia(18) }
          Button("Пауза / старт") { yandexMedia(16) }
          Button("Далее") { yandexMedia(17) }
        }
        Text(
          "Тестовые кнопки обращаются только к Яндекс Музыке. Если команда не сработала, откройте окно плеера и выйдите из поиска."
        ).font(.caption)
      }
      LabeledContent("Подпись сборки", value: signingLabel)
      Button("Обновить статус доступа") {
        updateAccess()
        state.objectWillChange.send()
      }
    }.formStyle(.grouped)
  }
}
func statusLogo() -> NSImage {
  let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
    NSColor.black.set()
    let path = NSBezierPath()
    path.lineWidth = 2.6
    path.lineCapStyle = .round
    for x: CGFloat in [4.5, 13.5] {
      path.move(to: NSPoint(x: x, y: 15.5))
      path.line(to: NSPoint(x: 18 - x, y: 6.5))
    }
    path.stroke()
    NSBezierPath(roundedRect: NSRect(x: 5, y: 1, width: 8, height: 2), xRadius: 1, yRadius: 1)
      .fill()
    return true
  }
  image.isTemplate = true
  image.accessibilityDescription = "XDock"
  return image
}
let pipeToRecovery = Pipe()
func startRecovery() -> Bool {
  let p = Process()
  let token = UUID().uuidString
  p.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/XDockRecovery")
  p.arguments = [Bundle.main.bundleIdentifier!, token]
  p.standardInput = pipeToRecovery
  do { try p.run() } catch { return false }
  prefs.set(token, forKey: "session")
  return prefs.synchronize()
}

struct WidgetCard: View {
  @ObservedObject var model: Model
  let kind: Int
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text(
        [
          "", "Календарь", model.city.isEmpty ? "Погода" : model.city, "Система",
          model.yandex ? "Яндекс Музыка" : "Медиаклавиши",
        ][kind]
      ).font(.headline).foregroundStyle(model.accent)
      if kind == 3 {
        ForEach(0..<5) { i in
          LabeledContent(
            ["Процессор", "Память", "Сеть", "Заряд", "Температура"][i], value: model.values[i])
        }
      } else if kind == 1 {
        Text(model.now, format: .dateTime.weekday(.wide).day().month(.wide).year()).font(.title3)
        HStack {
          ForEach(-3..<4, id: \.self) { i in
            let d = Calendar.current.date(byAdding: .day, value: i, to: model.now) ?? model.now
            VStack {
              Text(d, format: .dateTime.weekday(.short)).font(.caption)
              Text(d, format: .dateTime.day()).bold()
            }.frame(width: 26, height: 42).background(
              i == 0 ? model.accent.opacity(0.35) : .clear, in: Capsule())
          }
        }
      } else if kind == 2 {
        Text(model.weather).font(.largeTitle.bold())
        Text(model.conditions.isEmpty ? "Нет данных о погоде" : model.conditions).font(.callout)
      } else {
        Text(
          model.mediaAllowed
            ? "Назад  ·  Пауза или старт  ·  Вперёд"
            : "Включите управление Mac во вкладке «Доступ».")
        if model.yandex {
          Text(
            NSRunningApplication.runningApplications(withBundleIdentifier: yandexID).isEmpty
              ? "Первое нажатие откроет плеер" : "Плеер запущен"
          ).foregroundStyle(.secondary)
        }
      }
    }.frame(width: 244, alignment: .leading).padding(16).background(
      .black.opacity(0.58), in: RoundedRectangle(cornerRadius: 20)
    ).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20)).preferredColorScheme(.dark)
      .environment(\.locale, Locale(identifier: "ru_RU"))
  }
}
extension View {
  func card(_ kind: Int) -> some View {
    onHover { inside in
      let owner = "widget-" + String(kind)
      guard inside else {
        preview.leave(owner)
        return
      }
      preview.begin(owner)
      let task = DispatchWorkItem {
        guard let screen = NSScreen.screens.first else { return }
        let host = NSHostingView(rootView: WidgetCard(model: m, kind: kind))
        let size = host.fittingSize
        let rect = NSRect(
          x: min(
            max(screen.frame.minX + 6, NSEvent.mouseLocation.x - size.width / 2),
            screen.frame.maxX - size.width - 6), y: agent.target.maxY + 4, width: size.width,
          height: size.height)
        let panel = NSPanel(
          contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
          defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .popUpMenu
        panel.ignoresMouseEvents = true
        panel.contentView = host
        panel.orderFrontRegardless()
        preview.panel = panel
      }
      preview.pending = task
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: task)
    }
  }
}
final class Wave: ObservableObject { @Published var index: Int? }
let dragID = UUID().uuidString
struct Pin: View {
  let i: Int
  let path: String
  @ObservedObject var wave: Wave
  var body: some View {
    Group {
      if let folder = m.groups[path] {
        Menu {
          ForEach(folder.items, id: \.self) { item in
            Button(FileManager.default.displayName(atPath: item)) {
              ws.open(URL(fileURLWithPath: item))
            }
          }
          Divider()
          Button("Переименовать…") { m.rename(path) }
          Button("Развернуть на панели") { m.unpack(path) }
        } label: {
          Image(systemName: "folder.fill").resizable().scaledToFit().foregroundStyle(
            m.accent.gradient
          ).frame(width: m.size * 0.86, height: m.size).overlay(
            Text(String(folder.items.count)).font(.caption.bold()).foregroundStyle(.black).offset(
              y: 3))
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help(folder.name)
      } else {
        AppTile(
          path: path, size: m.size,
          live: m.active.contains(Bundle(path: path)?.bundleIdentifier ?? ""), slot: i)
      }
    }.scaleEffect(neighbor).offset(y: -12 * (neighbor - 1)).animation(
      .smooth(duration: m.duration), value: neighbor
    )
    .onHover { inside in if inside { wave.index = i } else if wave.index == i { wave.index = nil } }
    .draggable(dragID + String(i))
    .dropDestination(for: String.self) { strings, _ in
      guard let value = strings.first, value.hasPrefix(dragID),
        let from = Int(value.dropFirst(dragID.count))
      else { return false }
      m.move(from, i)
      return true
    }
  }
  var neighbor: Double {
    guard let index = wave.index else { return 1 }
    let distance = abs(index - i)
    if distance == 0 { return m.groups[path] == nil ? 1 : m.zoom }
    return 1 + (m.zoom - 1) * (distance == 1 ? 0.45 : distance == 2 ? 0.14 : 0)
  }
}
