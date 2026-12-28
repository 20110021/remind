#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <string>

#include "flutter_window.h"
#include "startup.h"
#include "utils.h"

namespace {
// The primary screen without the taskbar, in logical pixels.
Win32Window::Size WorkArea() {
  RECT area{};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &area, 0);
  const double scale = FlutterDesktopGetDpiForMonitor(::MonitorFromPoint(
                           {0, 0}, MONITOR_DEFAULTTOPRIMARY)) /
                       96.0;
  return {static_cast<unsigned int>((area.right - area.left) / scale),
          static_cast<unsigned int>((area.bottom - area.top) / scale)};
}
}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Debug builds may run next to an installed copy.
#ifdef NDEBUG
  ::CreateMutex(nullptr, FALSE, L"Remind.Running");
  if (::GetLastError() == ERROR_ALREADY_EXISTS) {
    ::AllowSetForegroundWindow(ASFW_ANY);
    ::PostMessage(HWND_BROADCAST, ShowRunningInstanceMessage(), 0, 0);
    return EXIT_SUCCESS;
  }
  InitStartup();
#endif

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  const bool hidden =
      std::wstring(command_line).find(kHiddenArgument) != std::wstring::npos;
  FlutterWindow window(project, hidden);
  Win32Window::Point origin(10, 10);
  const Win32Window::Size work = WorkArea();
  Win32Window::Size size(std::min(480u, work.width - 20),
                         std::min(760u, work.height - 20));
  if (!window.Create(L"\u63d0\u9192", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
