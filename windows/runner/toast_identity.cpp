#include "toast_identity.h"

#include <winrt/Windows.Data.Xml.Dom.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.UI.Notifications.h>

using winrt::Windows::Data::Xml::Dom::XmlDocument;
using winrt::Windows::UI::Notifications::NotificationSetting;
using winrt::Windows::UI::Notifications::ToastNotification;
using winrt::Windows::UI::Notifications::ToastNotificationManager;

namespace {
constexpr wchar_t kTag[] = L"intro";
constexpr wchar_t kGroup[] = L"system";
}  // namespace

bool ShowIntroToastIfNeeded(const std::wstring& app_id) {
  const auto notifier = ToastNotificationManager::CreateToastNotifier(app_id);
  try {
    // Fails with "element not found" until the app has shown a toast.
    (void)notifier.Setting();
    return false;
  } catch (const winrt::hresult_error&) {
  }

  XmlDocument doc;
  doc.LoadXml(
      L"<toast><visual><binding template=\"ToastGeneric\"><text>\u63d0\u9192</text>"
      L"</binding></visual><audio silent=\"true\"/></toast>");
  ToastNotification toast(doc);
  toast.SuppressPopup(true);
  toast.Tag(kTag);
  toast.Group(kGroup);
  notifier.Show(toast);
  return true;
}

bool ToastsEnabled(const std::wstring& app_id) {
  try {
    return ToastNotificationManager::CreateToastNotifier(app_id).Setting() ==
           NotificationSetting::Enabled;
  } catch (const winrt::hresult_error&) {
    return false;
  }
}

void ClearIntroToast(const std::wstring& app_id) {
  ToastNotificationManager::History().Remove(kTag, kGroup, app_id);
}
