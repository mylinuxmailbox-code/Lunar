#include "lunar_core.hpp"

#include <iostream>
#include <string>

#ifdef _WIN32
#include <windows.h>
#include <shellapi.h>
#include <dwmapi.h>

namespace {

constexpr int kIdBack = 101;
constexpr int kIdForward = 102;
constexpr int kIdReload = 103;
constexpr int kIdAddress = 104;
constexpr int kIdGo = 105;
constexpr int kIdStar = 106;
constexpr int kIdExtensions = 107;

lunar::LunarStore* g_store = nullptr;
HWND g_address_bar = nullptr;
HWND g_status_label = nullptr;
std::string g_current_url;

std::wstring utf8_to_wide(const std::string& s) {
    if (s.empty()) return L"";
    const int size = MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), nullptr, 0);
    std::wstring out(static_cast<std::size_t>(size), L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.c_str(), static_cast<int>(s.size()), out.data(), size);
    return out;
}

std::string wide_to_utf8(const std::wstring& w) {
    if (w.empty()) return "";
    const int size = WideCharToMultiByte(CP_UTF8, 0, w.c_str(), static_cast<int>(w.size()), nullptr, 0, nullptr, nullptr);
    std::string out(static_cast<std::size_t>(size), '\0');
    WideCharToMultiByte(CP_UTF8, 0, w.c_str(), static_cast<int>(w.size()), out.data(), size, nullptr, nullptr);
    return out;
}

bool detect_webview2_runtime() {
    return GetFileAttributesW(L"C:\\Program Files (x86)\\Microsoft\\EdgeWebView\\Application") != INVALID_FILE_ATTRIBUTES
        || GetFileAttributesW(L"C:\\Program Files\\Microsoft\\EdgeWebView\\Application") != INVALID_FILE_ATTRIBUTES;
}

void update_status(const std::string& text) {
    if (g_status_label) {
        const std::wstring wide = utf8_to_wide(text);
        SetWindowTextW(g_status_label, wide.c_str());
    }
}

void navigate_from_address_bar(HWND hwnd) {
    if (!g_store || !g_address_bar) return;
    wchar_t buf[2048]{};
    GetWindowTextW(g_address_bar, buf, 2048);
    const std::string raw = wide_to_utf8(buf);
    const std::string resolved = lunar::url_utils::strip_tracking_parameters(
        lunar::url_utils::resolve_url(raw, g_store->search_engine())
    );
    if (resolved.empty()) return;

    g_current_url = resolved;
    g_store->record_visit(resolved, lunar::url_utils::extract_host(resolved), false);
    const std::wstring wide_url = utf8_to_wide(resolved);
    SetWindowTextW(g_address_bar, wide_url.c_str());
    update_status("Opened: " + resolved + "  (WebView2 embed hook ready)");
    ShellExecuteW(hwnd, L"open", wide_url.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
}

void layout_controls(HWND hwnd) {
    RECT rc{};
    GetClientRect(hwnd, &rc);
    const int width = rc.right - rc.left;
    const int bar_y = 10;
    const int h = 30;
    int x = 10;

    const auto mode = g_store ? g_store->operating_mode() : lunar::OperatingMode::Balanced;
    const bool show_nav = (mode != lunar::OperatingMode::LitePro);
    const bool show_full = !lunar::is_lite_ui(mode);

    ShowWindow(GetDlgItem(hwnd, kIdBack), show_nav ? SW_SHOW : SW_HIDE);
    ShowWindow(GetDlgItem(hwnd, kIdForward), show_nav ? SW_SHOW : SW_HIDE);
    ShowWindow(GetDlgItem(hwnd, kIdReload), SW_SHOW);
    ShowWindow(GetDlgItem(hwnd, kIdExtensions), show_full ? SW_SHOW : SW_HIDE);
    ShowWindow(GetDlgItem(hwnd, kIdStar), show_full ? SW_SHOW : SW_HIDE);

    if (show_nav) {
        MoveWindow(GetDlgItem(hwnd, kIdBack), x, bar_y, 34, h, TRUE); x += 40;
        MoveWindow(GetDlgItem(hwnd, kIdForward), x, bar_y, 34, h, TRUE); x += 40;
    }
    MoveWindow(GetDlgItem(hwnd, kIdReload), x, bar_y, 34, h, TRUE); x += 40;

    // Extensions button placed immediately left of the address bar (opens Chrome Web Store)
    if (show_full) {
        MoveWindow(GetDlgItem(hwnd, kIdExtensions), x, bar_y, 44, h, TRUE); x += 50;
    }

    const int right_reserved = show_full ? (10 + 48 + 6 + 38 + 10) : (10 + 48 + 10);
    const int addr_w = width - x - right_reserved;
    MoveWindow(g_address_bar, x, bar_y, addr_w > 120 ? addr_w : 120, h, TRUE);
    x += (addr_w > 120 ? addr_w : 120) + 6;
    if (show_full) {
        MoveWindow(GetDlgItem(hwnd, kIdStar), x, bar_y, 38, h, TRUE); x += 44;
    }
    MoveWindow(GetDlgItem(hwnd, kIdGo), x, bar_y, 48, h, TRUE);

    if (g_status_label) {
        MoveWindow(g_status_label, 16, 62, width - 32, 36, TRUE);
    }
}

LRESULT CALLBACK wnd_proc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    switch (msg) {
    case WM_CREATE: {
        HFONT font = CreateFontW(15, 0, 0, 0, FW_NORMAL, FALSE, FALSE, FALSE, DEFAULT_CHARSET,
                                 OUT_DEFAULT_PRECIS, CLIP_DEFAULT_PRECIS, CLEARTYPE_QUALITY,
                                 DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
        auto make_btn = [&](const wchar_t* label, int id) {
            HWND b = CreateWindowW(L"BUTTON", label, WS_CHILD | WS_VISIBLE | BS_PUSHBUTTON,
                                   0, 0, 34, 30, hwnd, reinterpret_cast<HMENU>(static_cast<INT_PTR>(id)),
                                   GetModuleHandleW(nullptr), nullptr);
            SendMessageW(b, WM_SETFONT, reinterpret_cast<WPARAM>(font), TRUE);
            return b;
        };

        make_btn(L"<", kIdBack);
        make_btn(L">", kIdForward);
        make_btn(L"R", kIdReload);
        make_btn(L"Ext", kIdExtensions);
        g_address_bar = CreateWindowExW(WS_EX_CLIENTEDGE, L"EDIT", L"",
                                        WS_CHILD | WS_VISIBLE | ES_AUTOHSCROLL,
                                        0, 0, 400, 30, hwnd,
                                        reinterpret_cast<HMENU>(static_cast<INT_PTR>(kIdAddress)),
                                        GetModuleHandleW(nullptr), nullptr);
        SendMessageW(g_address_bar, WM_SETFONT, reinterpret_cast<WPARAM>(font), TRUE);
        SendMessageW(g_address_bar, 0x1501 /* EM_SETCUEBANNER */, TRUE,
                     reinterpret_cast<LPARAM>(L"Search anything or enter website"));
        make_btn(L"*", kIdStar);
        make_btn(L"Go", kIdGo);

        const std::string banner =
            "Lunar for Windows (C++20, zero Metal) · Profile: " + g_store->active_profile().display_name +
            " · WebView2 Runtime: " + (detect_webview2_runtime() ? "Detected" : "Not installed");
        g_status_label = CreateWindowW(L"STATIC", utf8_to_wide(banner).c_str(),
                                       WS_CHILD | WS_VISIBLE, 16, 62, 800, 36,
                                       hwnd, nullptr, GetModuleHandleW(nullptr), nullptr);
        SendMessageW(g_status_label, WM_SETFONT, reinterpret_cast<WPARAM>(font), TRUE);
        layout_controls(hwnd);
        return 0;
    }
    case WM_SIZE:
        layout_controls(hwnd);
        return 0;
    case WM_COMMAND: {
        const int id = LOWORD(wParam);
        if (id == kIdGo) {
            navigate_from_address_bar(hwnd);
        } else if (id == kIdExtensions) {
            const std::wstring store_url = utf8_to_wide(lunar::kChromeWebStoreURL);
            ShellExecuteW(hwnd, L"open", store_url.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
            update_status("Opened Chrome Web Store: " + std::string(lunar::kChromeWebStoreURL));
        } else if (id == kIdStar && g_store && !g_current_url.empty()) {
            const bool starred = g_store->toggle_star(g_current_url);
            update_status(starred ? ("Starred: " + g_current_url) : ("Unstarred: " + g_current_url));
        } else if (id == kIdReload && !g_current_url.empty()) {
            navigate_from_address_bar(hwnd);
        }
        return 0;
    }
    case WM_KEYDOWN: {
        const bool ctrl = (GetKeyState(VK_CONTROL) & 0x8000) != 0;
        const bool alt = (GetKeyState(VK_MENU) & 0x8000) != 0;
        if (ctrl && !alt && wParam == 'L') {
            SetFocus(g_address_bar);
            SendMessageW(g_address_bar, EM_SETSEL, 0, -1);
            return 0;
        }
        if (ctrl && alt && g_store) {
            const char key = static_cast<char>(wParam);
            if (const auto* sc = g_store->find_shortcut(key)) {
                g_current_url = sc->url;
                SetWindowTextW(g_address_bar, utf8_to_wide(sc->url).c_str());
                navigate_from_address_bar(hwnd);
                return 0;
            }
        }
        break;
    }
    case WM_DESTROY:
        PostQuitMessage(0);
        return 0;
    default:
        break;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

} // namespace

int WINAPI wWinMain(HINSTANCE hInstance, HINSTANCE, PWSTR, int nCmdShow) {
    lunar::LunarStore store;
    g_store = &store;

    WNDCLASSEXW wc{};
    wc.cbSize = sizeof(wc);
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = wnd_proc;
    wc.hInstance = hInstance;
    wc.hCursor = LoadCursorW(nullptr, MAKEINTRESOURCEW(32512));
    wc.hbrBackground = reinterpret_cast<HBRUSH>(COLOR_WINDOW + 1);
    wc.lpszClassName = L"LunarWindowsBrowser";
    RegisterClassExW(&wc);

    HWND hwnd = CreateWindowExW(
        0, wc.lpszClassName, L"Lunar for Windows",
        WS_OVERLAPPEDWINDOW, CW_USEDEFAULT, CW_USEDEFAULT, 1280, 820,
        nullptr, nullptr, hInstance, nullptr
    );
    if (!hwnd) return 1;

    // Enable native Windows 11 dark titlebar attribute when supported.
    const BOOL dark_mode = TRUE;
    DwmSetWindowAttribute(hwnd, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */, &dark_mode, sizeof(dark_mode));

    ShowWindow(hwnd, nCmdShow);
    UpdateWindow(hwnd);

    MSG msg{};
    while (GetMessageW(&msg, nullptr, 0, 0)) {
        if (msg.message == WM_KEYDOWN && msg.wParam == VK_RETURN && GetFocus() == g_address_bar) {
            navigate_from_address_bar(hwnd);
            continue;
        }
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
    return 0;
}

#else

int main() {
    lunar::LunarStore store;
    std::cout << "LunarWindows C++20 core loaded cleanly (zero Metal, zero WebKit).\n";
    std::cout << "Active profile: " << store.active_profile().display_name
              << " (" << store.active_profile().initials() << ")\n";
    std::cout << "Tab layout: " << lunar::to_string(store.tab_layout()) << "\n";
    return 0;
}

#endif
