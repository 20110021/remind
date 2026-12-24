#include "tray_icon.h"

#include <shellapi.h>

#include "resource.h"

namespace {
constexpr UINT kIconId = 1;

NOTIFYICONDATA IconData(HWND owner) {
  NOTIFYICONDATA data{};
  data.cbSize = sizeof(data);
  data.hWnd = owner;
  data.uID = kIconId;
  return data;
}
}  // namespace

TrayIcon::~TrayIcon() { Remove(); }

void TrayIcon::Add(HWND owner) {
  owner_ = owner;
  NOTIFYICONDATA data = IconData(owner);
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  data.uCallbackMessage = kMessage;
  data.hIcon = static_cast<HICON>(::LoadImage(
      ::GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_SHARED));
  ::wcscpy_s(data.szTip, L"\u63d0\u9192");
  // Adding fails if the icon survived.
  added_ = ::Shell_NotifyIcon(NIM_ADD, &data) ||
           ::Shell_NotifyIcon(NIM_MODIFY, &data);
}

void TrayIcon::Remove() {
  if (!added_) return;
  NOTIFYICONDATA data = IconData(owner_);
  ::Shell_NotifyIcon(NIM_DELETE, &data);
  added_ = false;
}

TrayIcon::Command TrayIcon::ShowMenu(bool startup_enabled) {
  const HMENU menu = ::CreatePopupMenu();
  ::AppendMenu(menu, MF_STRING, static_cast<UINT_PTR>(Command::kOpen),
               L"\u6253\u5f00");
  ::AppendMenu(menu, MF_STRING | (startup_enabled ? MF_CHECKED : 0u),
               static_cast<UINT_PTR>(Command::kToggleStartup),
               L"\u5f00\u673a\u542f\u52a8");
  ::AppendMenu(menu, MF_STRING, static_cast<UINT_PTR>(Command::kExit),
               L"\u9000\u51fa");
  POINT at;
  ::GetCursorPos(&at);
  // Without this the menu stays open when clicking elsewhere.
  ::SetForegroundWindow(owner_);
  const int chosen = ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                      at.x, at.y, 0, owner_, nullptr);
  ::DestroyMenu(menu);
  return static_cast<Command>(chosen);
}
