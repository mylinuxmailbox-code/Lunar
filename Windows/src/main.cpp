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
constexpr int kIdNewTab = 108;

// Menu commands
constexpr int kCmdNewTab = 201;
constexpr int kCmdNewStealthTab = 202;
constexpr int kCmdCloseTab = 203;
constexpr int kCmdLayoutVertical = 210;
constexpr int kCmdLayoutHorizontal = 211;
constexpr int kCmdModePerformance = 220;
constexpr int kCmdModeBalanced = 221;
constexpr int kCmdModeEco = 222;
constexpr int kCmdModeLite = 223;
constexpr int kCmdModeLitePro = 224;
constexpr int kCmdClearHistory = 230;
constexpr int kCmdOpenWebStore = 240;
constexpr int kCmdCheckUpdates = 250;

lunar::LunarStore* g_store = nullptr;
lunar::TabSession g_session;
HWND g_address_bar = nullptr;
HWND g_status_label = nullptr;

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

void sync_status_banner() {
    if (!g_store) return;
    const auto* tab = g_session.active_tab();
    const std::string mode = lunar::to_string(g_store->operating_mode());
    const std::string layout = lunar::to_string(g_store->tab_layout());
    const std::string tab_info = tab
        ? (tab->is_stealth ? "Stealth Tab" : tab->title)
        : "No Tab";
    const std::string banner =
        "Lunar Windows · " + g_store->active_profile().display_name +
        " (" + g_store->active_profile().initials() + ") · " +
        mode + " · " + layout + " · " +
        std::to_string(g_session.tabs().size()) + " tab(s) · " + tab_info +
        " · AdBlock: " + std::to_string(lunar::ad_blocker::blocked_domains().size()) + " domains" +
        " · WebView2: " + (detect_webview2_runtime() ? "Detected" : "Not installed");
    update_status(banner);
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

    if (lunar::ad_blocker::is_blocked_url(resolved)) {
        if (const auto* tab = g_session.active_tab()) {
            g_session.set_error(tab->id, "Blocked tracker/ad domain: " + lunar::url_utils::extract_host(resolved));
        }
        update_status("Blocked by Lunar Ad Blocker: " + resolved);
        return;
    }

    auto* active = g_session.find_tab(g_session.active_tab_id());
    if (!active) active = &g_session.open_tab(resolved, false);
    active->url = resolved;
    active->title = lunar::url_utils::extract_host(resolved);
    g_session.clear_error(active->id);

    g_store->record_visit(resolved, active->title, active->is_stealth);
    const std::wstring wide_url = utf8_to_wide(resolved);
    SetWindowTextW(g_address_bar, wide_url.c_str());
    update_status("Opened: " + resolved + (active->is_stealth ? " (Stealth)" : ""));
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
    ShowWindow(GetDlgItem(hwnd, kIdNewTab), SW_SHOW);

    if (show_nav) {
        MoveWindow(GetDlgItem(hwnd, kIdBack), x, bar_y, 34, h, TRUE); x += 40;
        MoveWindow(GetDlgItem(hwnd, kIdForward), x, bar_y, 34, h, TRUE); x += 40;
    }
    MoveWindow(GetDlgItem(hwnd, kIdReload), x, bar_y, 34, h, TRUE); x += 40;

    if (show_full) {
        MoveWindow(GetDlgItem(hwnd, kIdExtensions), x, bar_y, 44, h, TRUE); x += 50;
    }

    const int right_reserved = show_full ? (10 + 38 + 6 + 48 + 6 + 34 + 10) : (10 + 48 + 6 + 34 + 10);
    const int addr_w = width - x - right_reserved;
    MoveWindow(g_address_bar, x, bar_y, addr_w > 120 ? addr_w : 120, h, TRUE);
    x += (addr_w > 120 ? addr_w : 120) + 6;
    if (show_full) {
        MoveWindow(GetDlgItem(hwnd, kIdStar), x, bar_y, 38, h, TRUE); x += 44;
    }
    MoveWindow(GetDlgItem(hwnd, kIdGo), x, bar_y, 48, h, TRUE); x += 54;
    MoveWindow(GetDlgItem(hwnd, kIdNewTab), x, bar_y, 34, h, TRUE);

    if (g_status_label) {
        MoveWindow(g_status_label, 16, 62, width - 32, 48, TRUE);
    }
}

HMENU build_menu_bar() {
    HMENU bar = CreateMenu();

    HMENU file_menu = CreatePopupMenu();
    AppendMenuW(file_menu, MF_STRING, kCmdNewTab, L"New Tab\tCtrl+T");
    AppendMenuW(file_menu, MF_STRING, kCmdNewStealthTab, L"New Stealth Tab\tCtrl+Shift+N");
    AppendMenuW(file_menu, MF_STRING, kCmdCloseTab, L"Close Tab\tCtrl+W");
    AppendMenuW(bar, MF_POPUP, reinterpret_cast<UINT_PTR>(file_menu), L"File");

    HMENU view_menu = CreatePopupMenu();
    AppendMenuW(view_menu, MF_STRING, kCmdLayoutVertical, L"Vertical Tabs");
    AppendMenuW(view_menu, MF_STRING, kCmdLayoutHorizontal, L"Horizontal Tabs");
    AppendMenuW(view_menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(view_menu, MF_STRING, kCmdModePerformance, L"Mode: Performance");
    AppendMenuW(view_menu, MF_STRING, kCmdModeBalanced, L"Mode: Balanced");
    AppendMenuW(view_menu, MF_STRING, kCmdModeEco, L"Mode: Eco");
    AppendMenuW(view_menu, MF_STRING, kCmdModeLite, L"Mode: Lite");
    AppendMenuW(view_menu, MF_STRING, kCmdModeLitePro, L"Mode: Lite Pro");
    AppendMenuW(bar, MF_POPUP, reinterpret_cast<UINT_PTR>(view_menu), L"View");

    HMENU profile_menu = CreatePopupMenu();
    AppendMenuW(profile_menu, MF_STRING, kCmdClearHistory, L"Clear Active Profile History");
    AppendMenuW(profile_menu, MF_STRING, kCmdOpenWebStore, L"Open Chrome Web Store");
    AppendMenuW(bar, MF_POPUP, reinterpret_cast<UINT_PTR>(profile_menu), L"Profile");

    HMENU help_menu = CreatePopupMenu();
    AppendMenuW(help_menu, MF_STRING, kCmdCheckUpdates, L"Check for Updates (Source Build)...");
    AppendMenuW(bar, MF_POPUP, reinterpret_cast<UINT_PTR>(help_menu), L"Help");

    return bar;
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
        make_btn(L"+", kIdNewTab);

        g_status_label = CreateWindowW(L"STATIC", L"",
                                       WS_CHILD | WS_VISIBLE, 16, 62, 800, 48,
                                       hwnd, nullptr, GetModuleHandleW(nullptr), nullptr);
        SendMessageW(g_status_label, WM_SETFONT, reinterpret_cast<WPARAM>(font), TRUE);

        g_session.open_tab("about:newtab", false);
        layout_controls(hwnd);
        sync_status_banner();
        return 0;
    }
    case WM_SIZE:
        layout_controls(hwnd);
        return 0;
    case WM_COMMAND: {
        const int id = LOWORD(wParam);
        const int notify = HIWORD(wParam);

        // Auto-select full URL on address bar focus
        if (id == kIdAddress && notify == EN_SETFOCUS) {
            SendMessageW(g_address_bar, EM_SETSEL, 0, -1);
            return 0;
        }

        if (id == kIdGo) {
            navigate_from_address_bar(hwnd);
        } else if (id == kIdNewTab || id == kCmdNewTab) {
            g_session.open_tab("about:newtab", false);
            SetWindowTextW(g_address_bar, L"");
            SetFocus(g_address_bar);
            sync_status_banner();
        } else if (id == kCmdNewStealthTab) {
            g_session.open_tab("about:newtab", true);
            SetWindowTextW(g_address_bar, L"");
            SetFocus(g_address_bar);
            sync_status_banner();
        } else if (id == kCmdCloseTab) {
            if (!g_session.active_tab_id().empty()) {
                g_session.close_tab(g_session.active_tab_id());
                if (g_session.tabs().empty()) g_session.open_tab("about:newtab", false);
                sync_status_banner();
            }
        } else if (id == kIdExtensions || id == kCmdOpenWebStore) {
            const std::wstring store_url = utf8_to_wide(lunar::kChromeWebStoreURL);
            ShellExecuteW(hwnd, L"open", store_url.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
            update_status("Opened Chrome Web Store: " + std::string(lunar::kChromeWebStoreURL));
        } else if (id == kIdStar && g_store) {
            if (const auto* tab = g_session.active_tab(); tab && tab->url != "about:newtab") {
                const bool starred = g_store->toggle_star(tab->url, tab->title);
                update_status(starred ? ("Starred: " + tab->url) : ("Unstarred: " + tab->url));
            }
        } else if (id == kIdReload) {
            navigate_from_address_bar(hwnd);
        } else if (id == kCmdLayoutVertical && g_store) {
            g_store->set_tab_layout(lunar::TabLayout::Vertical);
            sync_status_banner();
        } else if (id == kCmdLayoutHorizontal && g_store) {
            g_store->set_tab_layout(lunar::TabLayout::Horizontal);
            sync_status_banner();
        } else if (id >= kCmdModePerformance && id <= kCmdModeLitePro && g_store) {
            const lunar::OperatingMode modes[] = {
                lunar::OperatingMode::Performance,
                lunar::OperatingMode::Balanced,
                lunar::OperatingMode::Eco,
                lunar::OperatingMode::Lite,
                lunar::OperatingMode::LitePro
            };
            g_store->set_operating_mode(modes[id - kCmdModePerformance]);
            layout_controls(hwnd);
            sync_status_banner();
        } else if (id == kCmdClearHistory && g_store) {
            g_store->clear_history();
            update_status("Cleared history for " + g_store->active_profile().display_name);
        } else if (id == kCmdCheckUpdates) {
            const auto missing = lunar::updater::missing_dependencies();
            if (!missing.empty()) {
                const std::string msg = lunar::updater::missing_dependency_message(missing);
                MessageBoxW(hwnd, utf8_to_wide(msg).c_str(), L"Lunar Updater", MB_OK | MB_ICONWARNING);
            } else {
                const std::wstring rel = L"https://github.com/mylinuxmailbox-code/Lunar/releases/latest";
                ShellExecuteW(hwnd, L"open", rel.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
                update_status("Opened GitHub Releases to check for updates.");
            }
        }
        return 0;
    }
    case WM_KEYDOWN: {
        const bool ctrl = (GetKeyState(VK_CONTROL) & 0x8000) != 0;
        const bool alt = (GetKeyState(VK_MENU) & 0x8000) != 0;
        const bool shift = (GetKeyState(VK_SHIFT) & 0x8000) != 0;
        if (ctrl && !alt && !shift && wParam == 'L') {
            SetFocus(g_address_bar);
            SendMessageW(g_address_bar, EM_SETSEL, 0, -1);
            return 0;
        }
        if (ctrl && !alt && !shift && wParam == 'T') {
            SendMessageW(hwnd, WM_COMMAND, kCmdNewTab, 0);
            return 0;
        }
        if (ctrl && !alt && shift && wParam == 'N') {
            SendMessageW(hwnd, WM_COMMAND, kCmdNewStealthTab, 0);
            return 0;
        }
        if (ctrl && !alt && !shift && wParam == 'W') {
            SendMessageW(hwnd, WM_COMMAND, kCmdCloseTab, 0);
            return 0;
        }
        if (ctrl && alt && g_store) {
            const char key = static_cast<char>(wParam);
            if (const auto* sc = g_store->find_shortcut(key)) {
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
        nullptr, build_menu_bar(), hInstance, nullptr
    );
    if (!hwnd) return 1;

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
    std::cout << "Tab layout: " << lunar::to_string(store.tab_layout())
              << " · Mode: " << lunar::to_string(store.operating_mode()) << "\n";
    std::cout << "Ad blocker: " << lunar::ad_blocker::blocked_domains().size() << " domains, "
              << lunar::ad_blocker::cosmetic_selectors().size() << " cosmetic selectors\n";
    std::cout << "Extensions: " << store.extensions().size()
              << " (" << store.pinned_extensions().size() << " pinned)\n";
    return 0;
}

#endif
