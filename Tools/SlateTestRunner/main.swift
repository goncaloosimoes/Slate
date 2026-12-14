import Foundation
import Testing

// The Command Line Tools on this machine ship Swift Testing but not XCTest or
// the `xctest` launcher that `swift test` requires. This runner links the test
// suites directly and uses Swift Testing's own entry point instead, so the
// exact same tests can be executed with `swift run SlateTestRunner`.
//
// With a full Xcode installation, `swift test` works without this tool.
@main
struct SlateTestRunner {
    static func main() async {
        await Testing.__swiftPMEntryPoint() as Never
    }
}
