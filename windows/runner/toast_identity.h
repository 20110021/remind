#ifndef RUNNER_TOAST_IDENTITY_H_
#define RUNNER_TOAST_IDENTITY_H_

#include <string>

// Windows drops scheduled toasts from an app that has never shown one. Shows a
// toast without a popup if the system does not know |app_id| yet.
// Returns true if one was shown; remove it with ClearIntroToast.
bool ShowIntroToastIfNeeded(const std::wstring& app_id);

// Whether Windows accepts toasts from |app_id|.
bool ToastsEnabled(const std::wstring& app_id);

void ClearIntroToast(const std::wstring& app_id);

#endif  // RUNNER_TOAST_IDENTITY_H_
