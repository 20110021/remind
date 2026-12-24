#include "startup.h"

#include <windows.h>

#include <string>

namespace {
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";
constexpr wchar_t kRunValue[] = L"Remind";
constexpr wchar_t kAppKey[] = L"Software\\Remind";
constexpr wchar_t kInitializedValue[] = L"StartupInitialized";
}  // namespace

bool IsStartupEnabled() {
  return ::RegGetValue(HKEY_CURRENT_USER, kRunKey, kRunValue, RRF_RT_REG_SZ,
                       nullptr, nullptr, nullptr) == ERROR_SUCCESS;
}

void SetStartupEnabled(bool enabled) {
  if (!enabled) {
    ::RegDeleteKeyValue(HKEY_CURRENT_USER, kRunKey, kRunValue);
    return;
  }
  std::wstring path(32768, L'\0');
  const DWORD length = ::GetModuleFileName(nullptr, path.data(),
                                           static_cast<DWORD>(path.size()));
  if (length == 0 || length >= path.size()) return;
  path.resize(length);
  const std::wstring command = L"\"" + path + L"\" " + kHiddenArgument;
  ::RegSetKeyValue(HKEY_CURRENT_USER, kRunKey, kRunValue, REG_SZ,
                   command.c_str(),
                   static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
}

void InitStartup() {
  const bool initialized =
      ::RegGetValue(HKEY_CURRENT_USER, kAppKey, kInitializedValue,
                    RRF_RT_REG_DWORD, nullptr, nullptr,
                    nullptr) == ERROR_SUCCESS;
  if (!initialized || IsStartupEnabled()) SetStartupEnabled(true);
  if (!initialized) {
    const DWORD one = 1;
    ::RegSetKeyValue(HKEY_CURRENT_USER, kAppKey, kInitializedValue, REG_DWORD,
                     &one, sizeof(one));
  }
}
