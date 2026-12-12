import Foundation
import Darwin

// Command-line client for iTERMiNAL's local socket API.
//
//   iterminalctl ping
//   iterminalctl terminal.send text="ls -la" newline=true
//   iterminalctl browser.open url=localhost:3000
//   iterminalctl browser.click selector="#submit"
//   iterminalctl browser.screenshot path=~/shot.png
//   iterminalctl exec web1 uptime
//
// Configure client credentials in iTERMiNAL → Settings → Security.

let supportDirectory = FileManager.default
    .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("iTERMiNAL", isDirectory: true)

var socketPath = supportDirectory.appendingPathComponent("api.sock").path
var tokenPath = supportDirectory.appendingPathComponent("api.token").path
var rawOutput = false
var follow = false

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

func usage() -> Never {
    print("""
    iterminalctl — control a running iTERMiNAL

    Usage:
      iterminalctl <command> [key=value ...] [--raw] [--follow] [--socket PATH] [--client UUID | --keychain | --token-stdin | --token VALUE] [--no-keychain-prompt]

    Read a client credential from Keychain with --client UUID. Use --keychain
    for the shared credential, or --token-stdin to pass a token through a pipe.
    macOS may ask you to allow the installed CLI to read the Keychain item.
    Use --no-keychain-prompt when a script must fail if interaction is needed.
    With no credential option, the CLI tries the optional shared token file
    and then the shared Keychain item. A custom --socket requires an explicit
    credential; use --token-stdin to avoid putting it in the process arguments.

    Run a command on a saved host, with no terminal:
      iterminalctl exec [--timeout SECONDS] HOST COMMAND [ARG ...]
      iterminalctl exec web1 uptime
      iterminalctl exec web1 ls "my folder"        (several words: each is quoted for the host)
      iterminalctl exec web1 "df -h | head -5"     (one word: used as written, so it can be a pipeline)
    The host must be ticked "Allow scripted commands" in Settings → Connections; it is off
    for every host. Output goes to standard output and standard error as the command wrote
    it, and the exit status is the command's (124 if it timed out, 125 if it could not run).

    Examples:
      iterminalctl help
      iterminalctl tab.create directory=~/code
      iterminalctl terminal.send text="git status" newline=true
      iterminalctl browser.open url=localhost:3000
      iterminalctl browser.fill selector="#email" value=me@example.com
      iterminalctl browser.screenshot path=~/shot.png

    Stream events (Ctrl-C to stop):
      iterminalctl subscribe
      iterminalctl subscribe events=session.exited,tab.created

    Run "iterminalctl help" against a running app for the full command list.
    """)
    exit(0)
}

// MARK: - Argument parsing

var arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else { usage() }

var command: String?
var params: [String: Any] = [:]
enum CredentialSource {
    case explicit(String)
    case standardInput
    case keychain(String)
}

var credentialSource: CredentialSource?
var customSocket = false
var allowKeychainPrompt = true

func useCredential(_ source: CredentialSource) {
    guard credentialSource == nil else { fail("Choose one credential option.") }
    credentialSource = source
}

func clientCredential(_ value: String) {
    guard let id = UUID(uuidString: value) else { fail("--client needs a client UUID.") }
    useCredential(.keychain(KeychainStore.apiClientAccount(id)))
}

// `exec` is its own small grammar, not key=value.
var execMode = false
if arguments.first == "exec" {
    execMode = true
    var rest = Array(arguments.dropFirst())
    while let first = rest.first, first.hasPrefix("-"), first != "--" {
        rest.removeFirst()
        switch first {
        case "--help", "-h":
            usage()
        case "--raw":
            rawOutput = true
        case "--timeout":
            guard let value = rest.first, let seconds = Double(value) else { fail("--timeout needs a number of seconds") }
            rest.removeFirst()
            params["timeout"] = seconds
        case "--socket":
            guard let value = rest.first else { fail("--socket needs a path") }
            rest.removeFirst()
            socketPath = value
            customSocket = true
        case "--token":
            guard let value = rest.first else { fail("--token needs a value") }
            rest.removeFirst()
            useCredential(.explicit(value))
        case "--token-stdin":
            useCredential(.standardInput)
        case "--no-keychain-prompt":
            allowKeychainPrompt = false
        case "--keychain":
            useCredential(.keychain(KeychainStore.apiSharedAccount))
        case "--client":
            guard let value = rest.first else { fail("--client needs a client UUID.") }
            rest.removeFirst()
            clientCredential(value)
        default:
            fail("Unknown option \(first) for exec")
        }
    }
    guard !rest.isEmpty else { usage() }
    let host = rest.removeFirst()
    if rest.first == "--" { rest.removeFirst() }
    guard !rest.isEmpty else { fail("exec needs a command: iterminalctl exec HOST COMMAND [ARG ...]") }
    command = "host.exec"
    params["host"] = host
    // One word is a command line as written; several are the words of one
    // command, which the app quotes for the host's shell.
    if rest.count == 1 {
        params["command"] = rest[0]
    } else {
        params["argv"] = rest
    }
    arguments = []
}

var index = 0
while index < arguments.count {
    let argument = arguments[index]
    switch argument {
    case "--help", "-h":
        usage()
    case "--raw":
        rawOutput = true
    case "--follow":
        follow = true
    case "--socket":
        index += 1
        guard index < arguments.count else { fail("--socket needs a path") }
        socketPath = arguments[index]
        customSocket = true
    case "--token":
        index += 1
        guard index < arguments.count else { fail("--token needs a value") }
        useCredential(.explicit(arguments[index]))
    case "--token-stdin":
        useCredential(.standardInput)
    case "--no-keychain-prompt":
        allowKeychainPrompt = false
    case "--keychain":
        useCredential(.keychain(KeychainStore.apiSharedAccount))
    case "--client":
        index += 1
        guard index < arguments.count else { fail("--client needs a client UUID.") }
        clientCredential(arguments[index])
    default:
        if command == nil {
            command = argument
        } else if let separator = argument.firstIndex(of: "=") {
            let key = String(argument[argument.startIndex..<separator])
            let value = String(argument[argument.index(after: separator)...])
            // Light coercion so "newline=true" and "timeout=5" arrive typed.
            if key == "events" {
                params[key] = value.split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
            } else if value == "true" {
                params[key] = true
            } else if value == "false" {
                params[key] = false
            } else if let number = Double(value) {
                params[key] = number
            } else if value.hasPrefix("~") {
                // Expand here: the app resolves paths relative to its own
                // home, which may not be what the caller meant.
                params[key] = (value as NSString).expandingTildeInPath
            } else {
                params[key] = value
            }
        } else {
            fail("Unexpected argument \"\(argument)\" — parameters look like key=value")
        }
    }
    index += 1
}

guard let command else { usage() }

// MARK: - Token

let token: String
switch credentialSource {
case .explicit(let supplied):
    token = supplied
case .standardInput:
    // The client credential is at most 128 bytes. Keep piped input bounded.
    let input = FileHandle.standardInput.readData(ofLength: 130)
    guard input.count < 130, let value = String(data: input, encoding: .utf8) else {
        fail("Expected one API token on standard input.")
    }
    token = value.trimmingCharacters(in: .whitespacesAndNewlines)
case .keychain(let account):
    let result = KeychainStore.read(account, allowInteraction: allowKeychainPrompt)
    guard let stored = result.value else { fail("macOS did not provide the API credential from Keychain (status \(result.status)).") }
    token = stored
case nil:
    guard !customSocket else { fail("Provide an explicit credential for a custom socket.") }
    if let stored = try? String(contentsOfFile: tokenPath, encoding: .utf8) {
        token = stored.trimmingCharacters(in: .whitespacesAndNewlines)
    } else if let stored = KeychainStore.get(KeychainStore.apiSharedAccount, allowInteraction: allowKeychainPrompt) {
        token = stored
    } else {
        fail("Enable the local API in Settings → Security and choose a credential.")
    }
}
guard !token.isEmpty, token.utf8.count <= 128 else { fail("The API credential has an invalid length.") }

// MARK: - Connect

func connectToSocket(_ path: String) -> Int32 {
    let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else { fail("Could not create a socket (errno \(errno))") }

    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(path.utf8)
    let capacity = MemoryLayout.size(ofValue: address.sun_path)
    guard pathBytes.count < capacity else { fail("Socket path is too long: \(path)") }
    withUnsafeMutablePointer(to: &address.sun_path) { pointer in
        pointer.withMemoryRebound(to: UInt8.self, capacity: capacity) { destination in
            for (offset, byte) in pathBytes.enumerated() {
                destination[offset] = byte
            }
            destination[pathBytes.count] = 0
        }
    }

    let size = socklen_t(MemoryLayout<sockaddr_un>.size)
    let connected = withUnsafePointer(to: &address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
            Darwin.connect(descriptor, sockaddrPointer, size)
        }
    }
    guard connected == 0 else {
        Darwin.close(descriptor)
        fail("""
        Could not reach iTERMiNAL at \(path).
        Is the app running with the local API enabled (Settings → Security)?
        """)
    }
    return descriptor
}

let descriptor = connectToSocket(socketPath)
defer { Darwin.close(descriptor) }

// MARK: - Request / response

var payload: [String: Any] = ["id": "cli", "command": command, "token": token]
if !params.isEmpty { payload["params"] = params }

guard var requestData = try? JSONSerialization.data(withJSONObject: payload) else {
    fail("Could not encode the request")
}
requestData.append(0x0A)

// The app can close the connection before the whole request is written — it
// does for a request line over its limit, after replying with why. Writing to
// a closed socket raises SIGPIPE, which by default ends this process with no
// message, so it is ignored: the write fails instead, and what the app said,
// if anything, is read below.
signal(SIGPIPE, SIG_IGN)
var sendFailed = false
requestData.withUnsafeBytes { buffer in
    guard var base = buffer.baseAddress else { return }
    var remaining = buffer.count
    while remaining > 0 {
        let written = Darwin.write(descriptor, base, remaining)
        if written <= 0 {
            sendFailed = true
            return
        }
        remaining -= written
        base = base.advanced(by: written)
    }
}

var responseData = Data()
var chunk = [UInt8](repeating: 0, count: 4096)

/// Reads one newline-delimited JSON object, refilling from the socket as
/// needed. Returns nil at end of stream.
func readFrame() -> [String: Any]? {
    while true {
        if let newline = responseData.firstIndex(of: 0x0A) {
            let line = responseData.subdata(in: responseData.startIndex..<newline)
            responseData.removeSubrange(responseData.startIndex...newline)
            if line.isEmpty { continue }
            guard let object = try? JSONSerialization.jsonObject(with: line),
                  let dictionary = object as? [String: Any] else {
                fail("Could not parse the reply: \(String(data: line, encoding: .utf8) ?? "")")
            }
            return dictionary
        }
        let count = chunk.withUnsafeMutableBytes { pointer -> Int in
            guard let base = pointer.baseAddress else { return -1 }
            return Darwin.read(descriptor, base, pointer.count)
        }
        if count <= 0 { return nil }
        responseData.append(contentsOf: chunk[0..<count])
    }
}

/// Passes a finished `exec` through: what the command wrote, where it wrote it,
/// and its own exit status.
func finishExec(_ result: [String: Any]) -> Never {
    if let output = result["stdout"] as? String { FileHandle.standardOutput.write(Data(output.utf8)) }
    if let errors = result["stderr"] as? String { FileHandle.standardError.write(Data(errors.utf8)) }
    if (result["stdoutTruncated"] as? Bool) == true || (result["stderrTruncated"] as? Bool) == true {
        FileHandle.standardError.write(Data("iterminalctl: output was cut short\n".utf8))
    }
    if (result["timedOut"] as? Bool) == true {
        FileHandle.standardError.write(Data("iterminalctl: timed out\n".utf8))
        exit(124)
    }
    exit(Int32(truncatingIfNeeded: (result["exit"] as? Int) ?? 125))
}

func render(_ result: [String: Any]) {
    if result.isEmpty {
        print("ok")
    } else if let text = result["text"] as? String, result.count == 1 {
        print(text)
    } else if let value = result["value"] as? String, result.count == 1 {
        print(value)
    } else if let pretty = try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]),
              let rendered = String(data: pretty, encoding: .utf8) {
        print(rendered)
    } else {
        print("ok")
    }
}

guard let response = readFrame() else {
    fail(sendFailed ? "Could not send the request" : "The app closed the connection without replying")
}

if rawOutput {
    if let data = try? JSONSerialization.data(withJSONObject: response),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    if (response["ok"] as? Bool) != true { exit(execMode ? 125 : 1) }
} else if (response["ok"] as? Bool) == true {
    if execMode { finishExec(response["result"] as? [String: Any] ?? [:]) }
    render(response["result"] as? [String: Any] ?? [:])
} else {
    let message = response["error"] as? String ?? "The command failed"
    if execMode {
        // Not 1: a command can exit 1 itself.
        FileHandle.standardError.write(Data((message + "\n").utf8))
        exit(125)
    }
    fail(message)
}

// Subscriptions keep the socket open and print each pushed event until the
// app goes away or the user interrupts.
if follow || command == "subscribe" {
    setvbuf(stdout, nil, _IOLBF, 0)
    while let frame = readFrame() {
        if rawOutput {
            if let data = try? JSONSerialization.data(withJSONObject: frame),
               let text = String(data: data, encoding: .utf8) {
                print(text)
            }
            continue
        }
        let name = frame["event"] as? String ?? "event"
        let data = frame["data"] as? [String: Any] ?? [:]
        if let encoded = try? JSONSerialization.data(withJSONObject: data, options: [.sortedKeys]),
           let text = String(data: encoded, encoding: .utf8) {
            print("\(name) \(text)")
        } else {
            print(name)
        }
    }
}

exit(0)
