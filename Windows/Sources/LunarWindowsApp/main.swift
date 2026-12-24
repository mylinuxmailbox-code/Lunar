import Foundation
import LunarWindowsCore

#if os(Windows)
import WinSDK

private func wide(_ string: String) -> [WCHAR] {
    Array(string.utf16) + [0]
}

private func detectWebView2Installed() -> Bool {
    let paths = [
        "C:\\Program Files (x86)\\Microsoft\\EdgeWebView\\Application",
        "C:\\Program Files\\Microsoft\\EdgeWebView\\Application"
    ]
    return paths.contains { FileManager.default.fileExists(atPath: $0) }
}

private let windowProc: WNDPROC = { hwnd, msg, wParam, lParam in
    switch msg {
    case UINT(WM_DESTROY):
        PostQuitMessage(0)
        return 0
    default:
        return DefWindowProcW(hwnd, msg, wParam, lParam)
    }
}

let store = LunarWindowsStore()
let hInstance = GetModuleHandleW(nil)
let className = wide("LunarWindowsHost")

var wc = WNDCLASSEXW()
wc.cbSize = UINT(MemoryLayout<WNDCLASSEXW>.size)
wc.style = UINT(CS_HREDRAW | CS_VREDRAW)
wc.lpfnWndProc = windowProc
wc.hInstance = hInstance
wc.hCursor = LoadCursorW(nil, MAKEINTRESOURCEW(32512)) // IDC_ARROW
wc.hbrBackground = GetSysColorBrush(COLOR_WINDOW)
wc.lpszClassName = className.withUnsafeBufferPointer { $0.baseAddress }

RegisterClassExW(&wc)

let titleText = detectWebView2Installed()
    ? "Lunar for Windows — \(store.activeProfile.displayName) (WebView2 Ready)"
    : "Lunar for Windows — Install Microsoft Edge WebView2 Runtime"

let title = wide(titleText)
let hwnd = CreateWindowExW(
    0,
    className,
    title,
    DWORD(WS_OVERLAPPEDWINDOW),
    CW_USEDEFAULT,
    CW_USEDEFAULT,
    1280,
    800,
    nil,
    nil,
    hInstance,
    nil
)

if let hwnd {
    ShowWindow(hwnd, SW_SHOWDEFAULT)
    UpdateWindow(hwnd)
    var msg = MSG()
    while GetMessageW(&msg, nil, 0, 0) {
        TranslateMessage(&msg)
        DispatchMessageW(&msg)
    }
}
#else
let store = LunarWindowsStore()
print("LunarWindows (no Metal / no WebKit) core loaded cleanly. Active profile: \(store.activeProfile.displayName)")
print("Build on Windows 11 with: cd Windows && swift build -c release")
#endif
