#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <mmsystem.h>
#include <winrt/base.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "startup.h"
#include "toast_identity.h"

namespace {
// Must match appUserModelId in lib/notifier.dart.
constexpr wchar_t kAppId[] = L"Remind.Remind";

UINT TaskbarCreatedMessage() {
  static const UINT message = ::RegisterWindowMessage(L"TaskbarCreated");
  return message;
}
}  // namespace

UINT ShowRunningInstanceMessage() {
  static const UINT message = ::RegisterWindowMessage(L"Remind.Show");
  return message;
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool hidden)
    : hidden_(hidden), project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  system_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "remind/system",
          &flutter::StandardMethodCodec::GetInstance());
  system_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    try {
      if (call.method_name() == "showIntroToast") {
        result->Success(flutter::EncodableValue(ShowIntroToastIfNeeded(kAppId)));
      } else if (call.method_name() == "clearIntroToast") {
        ClearIntroToast(kAppId);
        result->Success();
      } else if (call.method_name() == "chime") {
        ::PlaySound(L"Notification.Reminder", nullptr, SND_ALIAS | SND_ASYNC);
        result->Success();
      } else if (call.method_name() == "alert") {
        OpenAlert(std::get<std::string>(*call.arguments()), std::move(result));
      } else {
        result->NotImplemented();
      }
    } catch (const winrt::hresult_error& e) {
      result->Error("toast", winrt::to_string(e.message()));
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    if (!hidden_) Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  tray_.Add(GetHandle());
  return true;
}

void FlutterWindow::OpenAlert(
    const std::string& title,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  // std::function needs a copyable capture.
  std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> reply =
      std::move(result);
  alert_ = std::make_unique<AlertWindow>(
      title, [this, reply](const std::string& answer) {
        alert_ = nullptr;
        reply->Success(flutter::EncodableValue(answer));
      });
  if (!alert_->Open()) {
    alert_ = nullptr;
    reply->Error("alert", "could not open the window");
  }
}

void FlutterWindow::BringUp() {
  const HWND window = GetHandle();
  ::ShowWindow(window, ::IsIconic(window) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window);
  // Started in the tray, it may not have drawn anything yet.
  if (flutter_controller_) flutter_controller_->ForceRedraw();
}

void FlutterWindow::Exit() {
  if (!ToastsEnabled(kAppId) &&
      ::MessageBox(GetHandle(),
                   L"\u9000\u51fa\u540e\u4e0d\u4f1a\u518d\u63d0\u9192",
                   L"\u63d0\u9192", MB_OKCANCEL | MB_SETFOREGROUND) != IDOK) {
    return;
  }
  ::DestroyWindow(GetHandle());
}

void FlutterWindow::OnTrayMessage(UINT mouse_message) {
  if (mouse_message == WM_LBUTTONUP) {
    BringUp();
    return;
  }
  if (mouse_message != WM_RBUTTONUP) return;
  switch (tray_.ShowMenu(IsStartupEnabled())) {
    case TrayIcon::Command::kOpen:
      BringUp();
      break;
    case TrayIcon::Command::kToggleStartup:
      SetStartupEnabled(!IsStartupEnabled());
      break;
    case TrayIcon::Command::kExit:
      Exit();
      break;
    case TrayIcon::Command::kNone:
      break;
  }
}

void FlutterWindow::OnDestroy() {
  tray_.Remove();
  alert_ = nullptr;
  system_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Before Flutter, which would otherwise quit on WM_CLOSE.
  if (message == WM_CLOSE && tray_.added()) {
    ::ShowWindow(hwnd, SW_HIDE);
    return 0;
  }
  if (message == TrayIcon::kMessage) {
    OnTrayMessage(LOWORD(lparam));
    return 0;
  }
  if (message == ShowRunningInstanceMessage()) {
    BringUp();
    return 0;
  }
  if (message == TaskbarCreatedMessage()) {
    tray_.Add(hwnd);
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
