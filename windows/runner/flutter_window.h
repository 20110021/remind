#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>

#include "alert_window.h"
#include "tray_icon.h"
#include "win32_window.h"

// Broadcast by a second instance to bring up the first one.
UINT ShowRunningInstanceMessage();

// The main window. Closing it leaves the app in the tray, so that it can keep
// ringing.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // With |hidden| it starts in the tray.
  FlutterWindow(const flutter::DartProject& project, bool hidden);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void BringUp();
  void Exit();
  void OnTrayMessage(UINT mouse_message);
  void OpenAlert(
      const std::string& title,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  const bool hidden_;
  TrayIcon tray_;

  // The reminder being shown, if any. Dart shows one at a time.
  std::unique_ptr<AlertWindow> alert_;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Handles the few system calls the plugins do not cover.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      system_channel_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
