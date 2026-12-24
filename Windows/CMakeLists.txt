cmake_minimum_required(VERSION 3.20)
project(LunarWindows VERSION 1.12 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

# Zero-dependency cross-platform core (no Metal, no WebKit, no SwiftUI).
add_library(lunar_core STATIC
    src/lunar_core.cpp
)
target_include_directories(lunar_core PUBLIC src)

if(MSVC)
    target_compile_options(lunar_core PRIVATE /W4 /utf-8 /EHsc)
else()
    target_compile_options(lunar_core PRIVATE -Wall -Wextra -Wpedantic)
endif()

# Windows native Win32 browser shell (CLI sanity runner on non-Windows).
if(WIN32)
    add_executable(LunarWindows WIN32 src/main.cpp)
    target_link_libraries(LunarWindows PRIVATE lunar_core user32 gdi32 shell32 dwmapi)
    target_compile_definitions(LunarWindows PRIVATE UNICODE _UNICODE WIN32_LEAN_AND_MEAN NOMINMAX)
    target_compile_options(LunarWindows PRIVATE /W4 /utf-8 /EHsc)
else()
    add_executable(LunarWindows src/main.cpp)
    target_link_libraries(LunarWindows PRIVATE lunar_core)
    target_compile_options(LunarWindows PRIVATE -Wall -Wextra -Wpedantic)
endif()

enable_testing()
add_executable(lunar_core_tests tests/lunar_core_tests.cpp)
target_link_libraries(lunar_core_tests PRIVATE lunar_core)
if(MSVC)
    target_compile_options(lunar_core_tests PRIVATE /W4 /utf-8 /EHsc)
else()
    target_compile_options(lunar_core_tests PRIVATE -Wall -Wextra -Wpedantic)
endif()
add_test(NAME lunar_core_tests COMMAND lunar_core_tests)
