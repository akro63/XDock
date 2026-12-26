import Cocoa
import ScreenCaptureKit
import SwiftUI

func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
  var result: CFTypeRef?
  guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else {
    return nil
  }
  return result
}
func accessibilityWindows(_ pid: pid_t) -> [AXUIElement] {
  guard AXIsProcessTrusted() else { return [] }
  let app = AXUIElementCreateApplication(pid)
  AXUIElementSetMessagingTimeout(app, 0.15)
  return attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? []
}
func windowBounds(_ element: AXUIElement) -> CGRect? {
  guard let position = attribute(element, kAXPositionAttribute),
    let size = attribute(element, kAXSizeAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
    CFGetTypeID(size) == AXValueGetTypeID()
  else { return nil }
  var p = CGPoint.zero
  var s = CGSize.zero
  guard AXValueGetValue(position as! AXValue, .cgPoint, &p),
    AXValueGetValue(size as! AXValue, .cgSize, &s)
  else { return nil }
  return CGRect(origin: p, size: s)
}
struct WindowInfo {
  let title: String
  let bounds: CGRect?
  let minimized: Bool
}
func matchWindow(_ title: String, _ frame: CGRect, _ list: [WindowInfo]) -> Int? {
  let named = list.indices.filter { !title.isEmpty && list[$0].title == title }
  if named.count == 1 { return named.first }
  let aligned = list.indices.filter { i in
    guard let b = list[i].bounds, title.isEmpty || list[i].title.isEmpty || list[i].title == title
    else { return false }
    return abs(b.minX - frame.minX) < 2 && abs(b.minY - frame.minY) < 2
      && abs(b.width - frame.width) < 2 && abs(b.height - frame.height) < 2
  }
  return aligned.count == 1 ? aligned.first : nil
}
struct WindowCard: Identifiable {
  let id: Int
  let title: String
  let element: AXUIElement?
  var picture: NSImage?
  var detail: String
}
final class Gallery: ObservableObject {
  @Published var cards: [WindowCard]
  let app: NSRunningApplication
  init(_ app: NSRunningApplication, _ cards: [WindowCard]) {
    self.app = app
    self.cards = cards
  }
  func perform(_ card: WindowCard, closing: Bool) {
    guard !app.isTerminated else {
      preview.close()
      return
    }
    guard let element = card.element,
      accessibilityWindows(app.processIdentifier).contains(where: { CFEqual($0, element) })
    else {
      if !closing { app.activate() }
      checks.previewStatus =
        "Не удалось однозначно определить окно. Проверьте универсальный доступ."
      preview.close()
      return
    }
    if closing {
      guard let button = attribute(element, kAXCloseButtonAttribute),
        CFGetTypeID(button) == AXUIElementGetTypeID(),
        AXUIElementPerformAction(button as! AXUIElement, kAXPressAction as CFString) == .success
      else {
        checks.previewStatus = "Закрытие недоступно для этого окна."
        NSSound.beep()
        return
      }
    } else {
      if attribute(element, kAXMinimizedAttribute) as? Bool == true {
        AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
      }
      app.activate()
      if AXUIElementPerformAction(element, kAXRaiseAction as CFString) != .success {
        checks.previewStatus = "Приложение открыто. Выбор окна не подтверждён."
      }
    }
    preview.close()
  }
}
struct WindowStrip: View {
  @ObservedObject var gallery: Gallery
  let width: CGFloat
  var body: some View {
    ScrollView(.horizontal, showsIndicators: true) {
      HStack(spacing: 10) {
        ForEach(gallery.cards) { card in
          VStack(spacing: 6) {
            HStack(spacing: 7) {
              if let icon = gallery.app.icon {
                Image(nsImage: icon).resizable().frame(width: 18, height: 18)
              }
              Text(card.title).lineLimit(1).truncationMode(.middle).font(
                .system(size: 12, weight: .semibold))
              Spacer(minLength: 0)
              if card.element != nil {
                Button {
                  gallery.perform(card, closing: true)
                } label: {
                  Image(systemName: "xmark.circle.fill").font(.system(size: 16)).foregroundStyle(
                    .white.opacity(0.8))
                }.buttonStyle(.plain).help("Закрыть окно")
              }
            }.padding(.horizontal, 6)
            Button {
              gallery.perform(card, closing: false)
            } label: {
              VStack(spacing: 5) {
                ZStack {
                  RoundedRectangle(cornerRadius: 12).fill(
                    LinearGradient(
                      colors: [Color.cyan.opacity(0.14), Color.indigo.opacity(0.19)],
                      startPoint: .topLeading, endPoint: .bottomTrailing))
                  if let picture = card.picture {
                    Image(nsImage: picture).resizable().scaledToFit()
                  } else if let icon = gallery.app.icon {
                    Image(nsImage: icon).resizable().frame(width: 60, height: 60).shadow(radius: 8)
                  }
                }.frame(width: 260, height: 146).clipShape(RoundedRectangle(cornerRadius: 12))
                Text(card.detail).font(.caption).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
              }.contentShape(Rectangle())
            }.buttonStyle(.plain)
          }.frame(width: 260).padding(8).background(
            .white.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
        }
      }.padding(9)
    }.frame(width: width, height: 236).background(
      .black.opacity(0.75), in: RoundedRectangle(cornerRadius: 22)
    ).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22)).foregroundStyle(.white)
      .environment(\.colorScheme, .dark).preferredColorScheme(.dark)
      .onHover { inside in
        if inside {
          preview.dismissal?.cancel()
        } else if let owner = preview.owner {
          preview.leave(owner)
        }
      }
  }
}
final class ThumbnailStore {
  let images = NSCache<NSString, NSImage>()
  init() {
    images.countLimit = 24
    images.totalCostLimit = 20 * 1024 * 1024
  }
  private var links: [(AXUIElement, NSString)] = []
  func link(_ element: AXUIElement, key: NSString) {
    links.removeAll { CFEqual($0.0, element) || $0.1 == key }
    links.append((element, key))
    if links.count > 24 { links.removeFirst() }
  }
  func saved(_ element: AXUIElement) -> NSImage? {
    guard let key = links.first(where: { CFEqual($0.0, element) })?.1 else { return nil }
    return images.object(forKey: key)
  }
  func clear() {
    links.removeAll()
    images.removeAllObjects()
  }
}
let thumbnails = ThumbnailStore()
extension Preview {
  var underPointer: Bool {
    guard let panel, !panel.ignoresMouseEvents else { return false }
    return panel.frame.contains(NSEvent.mouseLocation)
  }
  func present(_ gallery: Gallery, anchor: CGFloat, screen: NSScreen) {
    let width = min(CGFloat(gallery.cards.count * 286 + 8), screen.frame.width - 16)
    let rect = NSRect(
      x: min(max(screen.frame.minX + 8, anchor - width / 2), screen.frame.maxX - width - 8),
      y: agent.target.maxY + 2, width: width, height: 236)
    let w = NSPanel(
      contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    w.hidesOnDeactivate = false
    w.isOpaque = false
    w.backgroundColor = .clear
    w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    w.level = .popUpMenu
    w.appearance = NSAppearance(named: .darkAqua)
    w.contentView = NSHostingView(rootView: WindowStrip(gallery: gallery, width: width))
    panel = w
    w.orderFrontRegardless()
  }
  @MainActor func loadWindows(
    _ app: NSRunningApplication, anchor: CGFloat, current: DispatchWorkItem
  ) async {
    let allowed = CGPreflightScreenCaptureAccess()
    if !allowed { thumbnails.clear() }
    var windows = [SCWindow]()
    if allowed {
      let content = try? await SCShareableContent.excludingDesktopWindows(
        true, onScreenWindowsOnly: false)
      windows =
        content?.windows.filter {
          $0.owningApplication?.processID == app.processIdentifier && $0.windowLayer == 0
            && $0.frame.width > 60 && $0.frame.height > 40
        }.sorted { $0.isOnScreen && !$1.isOnScreen } ?? []
    }
    guard !current.isCancelled, !app.isTerminated,
      let screen = agent.panel.screen ?? NSScreen.screens.first
    else { return }
    let elements = accessibilityWindows(app.processIdentifier)
    let info = elements.map {
      WindowInfo(
        title: attribute($0, kAXTitleAttribute) as? String ?? "", bounds: windowBounds($0),
        minimized: attribute($0, kAXMinimizedAttribute) as? Bool ?? false)
    }
    let matches = windows.map { matchWindow($0.title ?? "", $0.frame, info) }
    let name = app.localizedName ?? "Окно"
    var cards = [WindowCard]()
    var used = Set<Int>()
    var jobs = [(Int, SCWindow, NSString)]()
    for (i, window) in windows.enumerated() {
      let match = matches[i].flatMap { index in
        matches.filter { $0 == index }.count == 1 ? index : nil
      }
      if let match { used.insert(match) }
      let title = window.title ?? ""
      let key = "\(app.processIdentifier)-\(window.windowID)" as NSString
      let image = thumbnails.images.object(forKey: key)
      let minimized = match.map { info[$0].minimized } ?? false
      let caption = minimized ? "Свёрнуто" : "Другое пространство"
      cards.append(
        WindowCard(
          id: i, title: title.isEmpty ? name : title, element: match.map { elements[$0] },
          picture: image, detail: image == nil ? caption : "Последний снимок"))
      if window.isOnScreen && !minimized {
        cards[i].detail = "Получение снимка…"
        jobs.append((i, window, key))
      } else if image == nil {
        jobs.append((i, window, key))
      }
    }
    for i in elements.indices where !used.contains(i) && (info[i].minimized || windows.isEmpty) {
      cards.append(
        WindowCard(
          id: cards.count, title: info[i].title.isEmpty ? name : info[i].title,
          element: elements[i], picture: thumbnails.saved(elements[i]),
          detail: thumbnails.saved(elements[i]) != nil
            ? "Последний снимок"
            : info[i].minimized ? "Свёрнуто · нажмите для открытия" : "Снимок недоступен"))
    }
    if cards.isEmpty {
      cards.append(
        WindowCard(
          id: 0, title: name, element: nil,
          detail: allowed ? "Открыть приложение" : "Нет доступа к записи экрана"))
    }
    let gallery = Gallery(app, cards)
    present(gallery, anchor: anchor, screen: screen)
    checks.previewStatus =
      allowed ? "Карточек — " + String(cards.count) : "Нет доступа к записи экрана."
    var count = 0
    for (i, window, key) in jobs {
      guard !current.isCancelled, !app.isTerminated else { return }
      let config = SCStreamConfiguration()
      let scale = min(520 / window.frame.width, 292 / window.frame.height)
      config.width = max(1, Int(window.frame.width * scale))
      config.height = max(1, Int(window.frame.height * scale))
      config.showsCursor = false
      let filter = SCContentFilter(desktopIndependentWindow: window)
      let shot = try? await SCScreenshotManager.captureImage(
        contentFilter: filter, configuration: config)
      guard !current.isCancelled else { return }
      if let shot {
        let image = NSImage(cgImage: shot, size: NSSize(width: shot.width, height: shot.height))
        thumbnails.images.setObject(image, forKey: key, cost: shot.bytesPerRow * shot.height)
        if let ax = gallery.cards[i].element { thumbnails.link(ax, key: key) }
        gallery.cards[i].picture = image
        gallery.cards[i].detail = window.isOnScreen ? "Открыть окно" : "Снимок вне экрана"
        count += 1
        prefs.set(Date(), forKey: "lastPreview")
      } else {
        gallery.cards[i].detail =
          gallery.cards[i].picture == nil ? "Снимок недоступен" : "Последний снимок"
      }
    }
    if allowed { checks.previewStatus = "Карточек — \(cards.count), новых снимков — \(count)." }
  }
}
