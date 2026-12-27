#ifndef RUNNER_SETUP_LAUNCHER_H_
#define RUNNER_SETUP_LAUNCHER_H_

#include <windows.h>
#include <string>

bool LaunchAtlasSetup(HWND owner, const std::string& path,
                      const std::string& origin, const std::string& sha256);

#endif  // RUNNER_SETUP_LAUNCHER_H_
