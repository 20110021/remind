#ifndef RUNNER_ALERT_WINDOW_H_
#define RUNNER_ALERT_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <functional>
#include <memory>
#include <string>

#include "win32_window.h"

// The small window in the corner of the screen that shows a due reminder.
// It never takes the keyboard focus away from what the user is doing.
class AlertWindow : public Win32Window {
 public:
  // Receives "done" or "snooze". May destroy this window.
  using OnAnswer = std::function<void(const std::string& answer)>;

  AlertWindow(const std::string& title, OnAnswer on_answer);
  virtual ~AlertWindow();

  // Shows the window as soon as its content is drawn. Returns false if it
  // could not be created.
  bool Open();

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  flutter::DartProject project_;
  OnAnswer on_answer_;
  std::string answer_;
  std::unique_ptr<flutter::FlutterViewController> controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_ALERT_WINDOW_H_
