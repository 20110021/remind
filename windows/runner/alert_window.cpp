#include "alert_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>

#include <optional>
#include <utility>

#ifndef DWMWA_WINDOW_CORNER_PREFERENCE
#define DWMWA_WINDOW_CORNER_PREFERENCE 33
#endif

namespace {
constexpr UINT kAnswered = WM_APP + 1;
constexpr int kWidth = 360;
constexpr int kHeight = 148;
constexpr int kMargin = 16;
}  // namespace

AlertWindow::AlertWindow(const std::string& title, OnAnswer on_answer)
    : project_(L"data"), on_answer_(std::move(on_answer)) {
  project_.set_dart_entrypoint("alertMain");
  project_.set_dart_entrypoint_arguments({title});
}

AlertWindow::~AlertWindow() {
  // While the overrides are still in place.
  Destroy();
}

bool AlertWindow::Open() {
  // Hosting the content moves the focus, so give it back afterwards.
  const HWND focus = ::GetFocus();
  const bool created =
      Create(L"\u63d0\u9192", Point(0, 0), Size(kWidth, kHeight), WS_POPUP,
             WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
  if (focus) ::SetFocus(focus);
  if (!created) return false;

  const DWORD round = 2;  // DWMWCP_ROUND; ignored before Windows 11.
  ::DwmSetWindowAttribute(GetHandle(), DWMWA_WINDOW_CORNER_PREFERENCE, &round,
                          sizeof(round));

  RECT area;
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &area, 0);
  const HMONITOR monitor = ::MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY);
  const double scale = FlutterDesktopGetDpiForMonitor(monitor) / 96.0;
  const int width = static_cast<int>(kWidth * scale);
  const int height = static_cast<int>(kHeight * scale);
  const int margin = static_cast<int>(kMargin * scale);
  ::SetWindowPos(GetHandle(), HWND_TOPMOST, area.right - width - margin,
                 area.bottom - height - margin, width, height, SWP_NOACTIVATE);
  return true;
}

bool AlertWindow::OnCreate() {
  const RECT frame = GetClientArea();
  controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!controller_->engine() || !controller_->view()) return false;

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      controller_->engine()->messenger(), "remind/alert",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    answer_ = call.method_name();
    result->Success();
    // The engine can't be torn down from inside its own callback.
    ::PostMessage(GetHandle(), kAnswered, 0, 0);
  });
  SetChildContent(controller_->view()->GetNativeWindow());

  controller_->engine()->SetNextFrameCallback(
      [this]() { ::ShowWindow(GetHandle(), SW_SHOWNOACTIVATE); });
  controller_->ForceRedraw();
  return true;
}

void AlertWindow::OnDestroy() {
  channel_ = nullptr;
  controller_ = nullptr;
}

LRESULT AlertWindow::MessageHandler(HWND hwnd, UINT const message,
                                    WPARAM const wparam,
                                    LPARAM const lparam) noexcept {
  switch (message) {
    case kAnswered: {
      // Copied because the callback destroys this window.
      const auto on_answer = std::exchange(on_answer_, nullptr);
      const auto answer = answer_;
      if (on_answer) on_answer(answer);
      return 0;
    }
    case WM_CLOSE:
      // Only an answer closes a reminder.
      return 0;
    case WM_MOUSEACTIVATE:
      return MA_NOACTIVATE;
  }
  if (controller_) {
    const std::optional<LRESULT> result =
        controller_->HandleTopLevelWindowProc(hwnd, message, wparam, lparam);
    if (result) return *result;
  }
  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
