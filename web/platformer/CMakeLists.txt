cmake_minimum_required(VERSION 3.25)

project(MoonLiteLanternSkywayWeb
    VERSION 0.1.0
    DESCRIPTION "LANTERN SKYWAY - MoonLite Platformer starter-kit WebGPU/WASM build"
    LANGUAGES C CXX
)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

# Locate the MoonLite engine source tree.
set(MOONLITE_ENGINE_DIR "" CACHE PATH "Path to the moonlite-engine source tree")
if(NOT MOONLITE_ENGINE_DIR AND DEFINED ENV{MOONLITE_ENGINE_DIR}
   AND NOT "$ENV{MOONLITE_ENGINE_DIR}" STREQUAL "")
    set(MOONLITE_ENGINE_DIR "$ENV{MOONLITE_ENGINE_DIR}" CACHE PATH
        "Path to the moonlite-engine source tree" FORCE)
endif()
if(NOT MOONLITE_ENGINE_DIR
   AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/../../../moonlite-engine/CMakeLists.txt")
    set(MOONLITE_ENGINE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../../../moonlite-engine" CACHE PATH
        "Path to the moonlite-engine source tree" FORCE)
endif()
if(NOT MOONLITE_ENGINE_DIR)
    message(FATAL_ERROR
        "MoonLite engine not found. Pass -DMOONLITE_ENGINE_DIR=/path/to/moonlite-engine "
        "or set the MOONLITE_ENGINE_DIR environment variable.")
endif()
get_filename_component(MOONLITE_ENGINE_DIR "${MOONLITE_ENGINE_DIR}" ABSOLUTE)
if(NOT EXISTS "${MOONLITE_ENGINE_DIR}/CMakeLists.txt")
    message(FATAL_ERROR "MOONLITE_ENGINE_DIR='${MOONLITE_ENGINE_DIR}' is not a moonlite-engine source tree")
endif()

set(MOONLITE_BUILD_TESTS OFF CACHE BOOL "Build MoonLite engine tests")
set(MOONLITE_BUILD_TOOLS OFF CACHE BOOL "Build MoonLite engine tools")
set(MOONLITE_ENABLE_JOLT OFF CACHE BOOL "Disable JoltPhysics for the pure-Luau build")
set(MOONLITE_ENABLE_LUAU_COMPILER ON CACHE BOOL "Luau source compiler is required for Luau gameplay")

add_subdirectory("${MOONLITE_ENGINE_DIR}" "${CMAKE_BINARY_DIR}/moonlite-engine" EXCLUDE_FROM_ALL)

add_executable(moonlite_lantern_skyway
    main.cpp
)

target_link_libraries(moonlite_lantern_skyway PRIVATE
    moonlite_runtime
)

moonlite_configure_target(moonlite_lantern_skyway)

# Stage only the shared Luau runtime and the Platformer kit inside the embed directory.
# A stamp file tracked through LINK_DEPENDS makes any Luau edit re-stage & re-link the bundle.
set(WEB_PROJECT_DIR "${CMAKE_BINARY_DIR}/web_project")
set(WEB_SCRIPT_STAMP "${CMAKE_BINARY_DIR}/sky_scripts.stamp")
file(GLOB_RECURSE WEB_SCRIPT_FILES CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/../../scripts/common/*.luau"
    "${CMAKE_CURRENT_SOURCE_DIR}/../../scripts/kits/platformer/*.luau"
)
add_custom_command(
    OUTPUT "${WEB_SCRIPT_STAMP}"
    COMMAND ${CMAKE_COMMAND} -E rm -rf "${WEB_PROJECT_DIR}/scripts"
    COMMAND ${CMAKE_COMMAND} -E make_directory "${WEB_PROJECT_DIR}/scripts/kits"
    COMMAND ${CMAKE_COMMAND} -E copy_directory
        "${CMAKE_CURRENT_SOURCE_DIR}/../../scripts/common"
        "${WEB_PROJECT_DIR}/scripts/common"
    COMMAND ${CMAKE_COMMAND} -E copy_directory
        "${CMAKE_CURRENT_SOURCE_DIR}/../../scripts/kits/platformer"
        "${WEB_PROJECT_DIR}/scripts/kits/platformer"
    COMMAND ${CMAKE_COMMAND} -E touch "${WEB_SCRIPT_STAMP}"
    DEPENDS ${WEB_SCRIPT_FILES}
    COMMENT "Staging LANTERN SKYWAY Luau scripts for embedding"
)
add_custom_target(sky_stage_scripts DEPENDS "${WEB_SCRIPT_STAMP}")
add_dependencies(moonlite_lantern_skyway sky_stage_scripts)
set_property(TARGET moonlite_lantern_skyway PROPERTY LINK_DEPENDS "${WEB_SCRIPT_STAMP}")
set_property(TARGET moonlite_lantern_skyway APPEND PROPERTY LINK_DEPENDS "${MOONLITE_ENGINE_DIR}/engine/render/assets/ui_font.ttf")

if(EMSCRIPTEN)
    target_link_options(moonlite_lantern_skyway PRIVATE
        -fwasm-exceptions
        "SHELL:--embed-file ${WEB_PROJECT_DIR}/scripts@/web_project/scripts"
        "SHELL:-sEXPORTED_FUNCTIONS=_main,_sky_start,_sky_restart,_sky_toggle_pause,_sky_toggle_mute,_sky_set_locale"
        "SHELL:-sEXPORTED_RUNTIME_METHODS=ccall"
    )
    add_custom_command(TARGET moonlite_lantern_skyway POST_BUILD
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/index.html"
            "$<TARGET_FILE_DIR:moonlite_lantern_skyway>/index.html"
        COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "${CMAKE_CURRENT_SOURCE_DIR}/sky_audio.js"
            "$<TARGET_FILE_DIR:moonlite_lantern_skyway>/sky_audio.js"
        COMMENT "Staging LANTERN SKYWAY web shell"
    )
    moonlite_optimize_wasm(moonlite_lantern_skyway)
endif()
