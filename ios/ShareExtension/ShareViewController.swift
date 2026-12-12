import UIKit
import UniformTypeIdentifiers

class ShareViewController: UIViewController {
  private var started = false

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    guard !started else { return }
    started = true
    collectShare()
  }

  private func collectShare() {
    guard let item = extensionContext?.inputItems.first as? NSExtensionItem else {
      finish()
      return
    }
    let title = item.attributedContentText?.string ?? ""
    let providers = item.attachments ?? []
    let group = DispatchGroup()
    let lock = NSLock()
    var text = ""
    var url = ""

    func store(urlValue: String? = nil, textValue: String? = nil) {
      lock.lock()
      defer { lock.unlock() }
      if let urlValue, url.isEmpty, !urlValue.isEmpty { url = urlValue }
      if let textValue, text.isEmpty, !textValue.isEmpty { text = textValue }
    }

    for provider in providers {
      if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.url.identifier) { item, _ in
          store(urlValue: stringValue(item))
          group.leave()
        }
      }
      if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) { item, _ in
          store(textValue: stringValue(item))
          group.leave()
        }
      }
    }

    group.notify(queue: .main) { [weak self] in
      guard let self else { return }
      lock.lock()
      let sharedUrl = url
      var sharedText = text
      lock.unlock()
      if sharedUrl.isEmpty, !sharedText.contains("http"), title.contains("http") {
        sharedText = title
      }
      self.handoff(title: title, text: sharedText, url: sharedUrl)
    }
  }

  /// The sheet has to finish before iOS will open TerraPin. Opening first,
  /// then closing the sheet, cancels the handoff and the card just disappears.
  private func handoff(title: String, text: String, url: String) {
    var components = URLComponents()
    components.scheme = "terrapin"
    components.host = "share"
    components.queryItems = [
      URLQueryItem(name: "title", value: title),
      URLQueryItem(name: "text", value: text),
      URLQueryItem(name: "url", value: url),
    ]
    guard let destination = components.url else {
      finish()
      return
    }
    extensionContext?.completeRequest(returningItems: nil) { [weak self] _ in
      self?.openContainingApp(destination)
    }
  }

  private func openContainingApp(_ url: URL) {
    guard let application = sharedApplication() else { return }
    let modern = NSSelectorFromString("openURL:options:completionHandler:")
    if application.responds(to: modern) {
      let implementation = application.method(for: modern)
      typealias OpenMethod = @convention(c) (
        AnyObject,
        Selector,
        NSURL,
        NSDictionary,
        @convention(block) (Bool) -> Void
      ) -> Void
      let function = unsafeBitCast(implementation, to: OpenMethod.self)
      function(application, modern, url as NSURL, [:] as NSDictionary) { _ in }
      return
    }
    let legacy = NSSelectorFromString("openURL:")
    if application.responds(to: legacy) {
      _ = application.perform(legacy, with: url)
    }
  }

  private func sharedApplication() -> UIApplication? {
    let selector = NSSelectorFromString("sharedApplication")
    guard UIApplication.responds(to: selector) else { return nil }
    return UIApplication.perform(selector)?.takeUnretainedValue() as? UIApplication
  }

  private func finish() {
    extensionContext?.completeRequest(returningItems: nil)
  }
}

private func stringValue(_ item: NSSecureCoding?) -> String? {
  if let url = item as? URL { return url.absoluteString }
  if let text = item as? String { return text }
  if let data = item as? Data { return String(data: data, encoding: .utf8) }
  return nil
}
