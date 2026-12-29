"""Adds Apple PushKit (VoIP push) to the generated iOS AppDelegate so calls ring while the app is closed.

The VoIP push carries {"call_id", "name"}; it is reported to CallKit right away (iOS requires that),
through flutter_callkit_incoming, which then hands "answer" / "decline" to the Flutter side.
Run from the project root after `flutter create --platforms ios`.
"""
import re
import sys

path = "ios/Runner/AppDelegate.swift"
s = open(path, encoding="utf-8").read()
if "PKPushRegistryDelegate" in s:
    sys.exit(0)

s = s.replace("import UIKit", "import UIKit\nimport PushKit\nimport CallKit\nimport flutter_callkit_incoming", 1)

# Classic app-delegate lifecycle instead of UIScene (the build also drops UIApplicationSceneManifest):
# a VoIP push can start the app in the background, and only this way Flutter and its plugins are
# running then, so answering on the lock screen reaches the app and the call connects.
if "FlutterImplicitEngineDelegate" in s:
    s = s.replace(", FlutterImplicitEngineDelegate", "")
    s = re.sub(r"\n\s*func didInitializeImplicitFlutterEngine\([^)]*\)\s*\{[^}]*\}\n", "\n", s)
if "GeneratedPluginRegistrant.register(with: self)" not in s:
    k = s.find("return super.application(")
    ls = s.rfind("\n", 0, k) + 1
    s = s[:ls] + "    GeneratedPluginRegistrant.register(with: self)\n" + s[ls:]

# class AppDelegate: FlutterAppDelegate[, ...] {
m = re.search(r"class AppDelegate\s*:\s*([^{]+)\{", s)
if not m:
    sys.exit("AppDelegate class not found")
s = s[: m.start(1)] + m.group(1).rstrip() + ", PKPushRegistryDelegate " + s[m.end(1):]

setup = """    let voipRegistry = PKPushRegistry(queue: DispatchQueue.main)
    voipRegistry.delegate = self
    voipRegistry.desiredPushTypes = [.voIP]
    self.voip = voipRegistry
"""
i = s.find("return super.application(")
if i < 0:
    sys.exit("didFinishLaunching not found")
line_start = s.rfind("\n", 0, i) + 1
s = s[:line_start] + setup + s[line_start:]

methods = """
  var voip: PKPushRegistry?

  func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
    let token = credentials.token.map { String(format: "%02x", $0) }.joined()
    // Also kept where Flutter's shared_preferences reads it ("flutter." prefix), in case the plugin isn't up yet.
    UserDefaults.standard.set(token, forKey: "flutter.voip_token")
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP(token)
  }

  func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP("")
  }

  func pushRegistry(_ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload,
                    for type: PKPushType, completion: @escaping () -> Void) {
    guard type == .voIP else { completion(); return }
    let p = payload.dictionaryPayload
    let id = (p["call_id"] as? String) ?? UUID().uuidString
    let name = (p["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "قطعتك"
    let data = flutter_callkit_incoming.Data(id: id, nameCaller: name, handle: "مكالمة صوتية من قطعتك", type: 0)
    data.appName = "قطعتك"
    data.duration = 40000
    data.extra = ["call_id": id] as NSDictionary
    if let plugin = SwiftFlutterCallkitIncomingPlugin.sharedInstance {
      plugin.showCallkitIncoming(data, fromPushKit: true) { completion() }
    } else {
      // Flutter isn't up yet (cold start in the background): iOS still needs the call reported now.
      // Ring with a plain CallKit screen; answering opens the app, which shows the call there.
      QetaatakFallbackCall.shared.report(id: id, name: name, completion: completion)
    }
  }
"""
fallback = """

final class QetaatakFallbackCall: NSObject, CXProviderDelegate {
  static let shared = QetaatakFallbackCall()
  private let provider: CXProvider
  override init() {
    let c = CXProviderConfiguration()
    c.supportsVideo = false
    c.maximumCallsPerCallGroup = 1
    c.supportedHandleTypes = [.generic]
    provider = CXProvider(configuration: c)
    super.init()
    provider.setDelegate(self, queue: nil)
  }
  func report(id: String, name: String, completion: @escaping () -> Void) {
    let uuid = UUID(uuidString: id) ?? UUID()
    let u = CXCallUpdate()
    u.remoteHandle = CXHandle(type: .generic, value: name)
    u.localizedCallerName = name
    u.hasVideo = false
    provider.reportNewIncomingCall(with: uuid, update: u) { _ in completion() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
      self.provider.reportCall(with: uuid, endedAt: nil, reason: .unanswered)
    }
  }
  func providerDidReset(_ provider: CXProvider) {}
  func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
    action.fulfill()
    provider.reportCall(with: action.callUUID, endedAt: nil, reason: .answeredElsewhere)
  }
  func provider(_ provider: CXProvider, perform action: CXEndCallAction) { action.fulfill() }
}
"""
j = s.rfind("}")
s = s[:j] + methods + s[j:] + fallback
open(path, "w", encoding="utf-8").write(s)
print(s)
