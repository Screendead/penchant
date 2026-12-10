import DeviceCheck
import Foundation
let line = { (s: String) in FileHandle.standardOutput.write((s + "\n").data(using: .utf8)!) }
line("bundle \(Bundle.main.bundleIdentifier ?? "nil")")
let d = DCDevice.current
line("DeviceCheck supported \(d.isSupported)")
line("AppAttest supported \(DCAppAttestService.shared.isSupported)")
let start = Date()
let g = DispatchGroup()
g.enter()
d.generateToken { data, error in
  let e = error as NSError?
  line("generateToken bytes \(data?.count ?? 0) error \(e.map { "\($0.domain) \($0.code)" } ?? "none") after \(Date().timeIntervalSince(start)) s")
  g.leave()
}
_ = g.wait(timeout: .now() + 30)
line("done")
