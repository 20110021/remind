#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>

// The app's icon in the notification area.
class TrayIcon {
 public:
  // Sent to the owner window; the mouse message is in LOWORD(lparam).
  static constexpr UINT kMessage = WM_APP + 2;

  enum class Command { kNone, kOpen, kToggleStartup, kExit };

  ~TrayIcon();

  // Also call this again when the taskbar was recreated.
  void Add(HWND owner);
  void Remove();
  bool added() const { return added_; }

  // Shows the menu at the mouse and waits for a choice.
  Command ShowMenu(bool startup_enabled);

 private:
  HWND owner_ = nullptr;
  bool added_ = false;
};

#endif  // RUNNER_TRAY_ICON_H_
