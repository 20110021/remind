#ifndef RUNNER_STARTUP_H_
#define RUNNER_STARTUP_H_

// Passed when Windows starts the app at sign-in: stay in the tray.
inline constexpr wchar_t kHiddenArgument[] = L"--hidden";

// Turns starting at sign-in on the first time the app runs. Afterwards only
// follows the app if it was moved.
void InitStartup();

bool IsStartupEnabled();
void SetStartupEnabled(bool enabled);

#endif  // RUNNER_STARTUP_H_
