# The game's launcher, "Test Drive III Enhanced": the game folder, the car, course and skill the game starts with,
# the game speed, sound and display options, then testdrive3-enhanced.
#
#   cmake -S launcher -B launcher/build -G Ninja && cmake --build launcher/build
#
# or, from the main project, -DTD3E_LAUNCHER=ON builds it next to testdrive3-enhanced.exe.
# Needs wxWidgets 3.2 (MSYS2: mingw-w64-x86_64-wxwidgets3.2-msw; Debian and Ubuntu: libwxgtk3.2-dev).
cmake_minimum_required(VERSION 3.24)
project(td3e_launcher LANGUAGES CXX)
if(WIN32)
    enable_language(RC)
endif()

# MSYS2 and wxWidgets' own CMake builds install a package config; distributions
# such as Debian only ship wx-config, which CMake's FindwxWidgets uses.
find_package(wxWidgets 3.2 CONFIG QUIET COMPONENTS core base)
if(wxWidgets_FOUND AND TARGET wx::wxcore)
    set(TDL_WX_LIBRARIES wx::wxcore wx::wxbase)
else()
    find_package(wxWidgets 3.2 REQUIRED COMPONENTS core base)
    include(${wxWidgets_USE_FILE})
    set(TDL_WX_LIBRARIES ${wxWidgets_LIBRARIES})
endif()

add_executable(td3launcher WIN32
    app.cpp
    game.cpp
    icon.cpp
    keys.cpp
    launcher.cpp
    settings.cpp
)
set_target_properties(td3launcher PROPERTIES OUTPUT_NAME "Test Drive III Enhanced" CXX_EXTENSIONS OFF)
target_compile_features(td3launcher PRIVATE cxx_std_17)
target_link_libraries(td3launcher PRIVATE ${TDL_WX_LIBRARIES})
# Built from the main project: beside testdrive3-enhanced.exe, where it looks for it.
if(NOT PROJECT_IS_TOP_LEVEL)
    set_target_properties(td3launcher PROPERTIES RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR})
endif()

if(WIN32)
    target_sources(td3launcher PRIVATE app.rc)
    target_link_libraries(td3launcher PRIVATE comctl32)
    if(MINGW)
        # The C++ runtime inside the exe, so the build needs fewer DLLs beside it.
        target_link_options(td3launcher PRIVATE -static-libgcc -static-libstdc++ $<$<CONFIG:Release>:-s>)
    endif()
    # The wxWidgets DLLs and everything they load, found where the compiler's own DLLs are.
    get_filename_component(TDL_DLL_DIR "${CMAKE_CXX_COMPILER}" DIRECTORY)
    add_custom_command(TARGET td3launcher POST_BUILD
        COMMAND ${CMAKE_COMMAND} -DEXE=$<TARGET_FILE:td3launcher> "-DSEARCH=${TDL_DLL_DIR}"
                -DCMAKE_OBJDUMP=${CMAKE_OBJDUMP} -P ${CMAKE_CURRENT_SOURCE_DIR}/copy_dlls.cmake)
endif()

if(MSVC)
    target_compile_options(td3launcher PRIVATE /W4 /utf-8)
else()
    target_compile_options(td3launcher PRIVATE -Wall -Wextra)
endif()

install(TARGETS td3launcher RUNTIME DESTINATION bin)
if(UNIX)
    # Stable command name for Linux packaging (.desktop / AppImage).
    install(CODE [[
      set(_td3_link "$ENV{DESTDIR}${CMAKE_INSTALL_PREFIX}/bin/testdrive3-enhanced-launcher")
      file(REMOVE "${_td3_link}")
      file(CREATE_LINK "Test Drive III Enhanced" "${_td3_link}" SYMBOLIC RESULT _td3_link_result)
      if(NOT _td3_link_result EQUAL 0)
        message(WARNING "Could not create testdrive3-enhanced-launcher symlink: ${_td3_link_result}")
      endif()
    ]])
    install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../packaging/linux/testdrive3-enhanced.desktop"
        DESTINATION share/applications)
    install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/../packaging/linux/testdrive3-enhanced.png"
        DESTINATION share/icons/hicolor/256x256/apps)
endif()
