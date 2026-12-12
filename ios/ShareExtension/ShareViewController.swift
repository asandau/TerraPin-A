import UIKit
import UniformTypeIdentifiers

class ShareViewController: UIViewController {
  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    forwardShare()
  }

  private func forwardShare() {
    guard let item = extensionContext?.inputItems.first as? NSExtensionItem else {
      finish()
      return
    }
    let providers = item.attachments ?? []
    let group = DispatchGroup()
    var title = item.attributedContentText?.string ?? ""
    var text = ""
    var url = ""

    for provider in providers {
      if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.url.identifier) { item, _ in
          if let shared = item as? URL {
            url = shared.absoluteString
          } else if let shared = item as? String {
            url = shared
          }
          group.leave()
        }
      } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
        group.enter()
        provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) { item, _ in
          if let shared = item as? String {
            text = shared
          }
          group.leave()
        }
      }
    }

    group.notify(queue: .main) {
      self.openApp(title: title, text: text, url: url)
    }
  }

  private func openApp(title: String, text: String, url: String) {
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
    extensionContext?.open(destination) { _ in
      self.finish()
    }
  }

  private func finish() {
    extensionContext?.completeRequest(returningItems: nil)
  }
}
