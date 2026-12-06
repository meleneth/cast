cmake_minimum_required(VERSION 3.24)
project(fairlanes VERSION 0.1.0 LANGUAGES CXX)

option(fairlanes_WARNINGS_AS_ERRORS "Treat warnings as errors" OFF)
option(fairlanes_ENABLE_LTO "Enable link-time optimization" OFF)
option(BUILD_SHARED_LIBS "Build shared libs (if any)" OFF)
if(ANDROID)
  set(FAIRLANES_BUILD_TUI_DEFAULT OFF)
else()
  set(FAIRLANES_BUILD_TUI_DEFAULT ON)
endif()
option(FAIRLANES_BUILD_TUI "Build the FTXUI terminal frontend" ${FAIRLANES_BUILD_TUI_DEFAULT})
option(FAIRLANES_BUILD_SDL "Build the SDL graphical frontend" ${ANDROID})
option(FL_BUILD_TESTS "Build tests" ON)
option(FL_ENABLE_ASSERTS "Enable runtime asserts" ON)
option(FAIRLANES_ENABLE_ENGINE_PCH "Precompile stable engine dependencies on native GCC/Clang" ON)
option(ENABLE_COVERAGE "Build with coverage instrumentation" OFF)
set(FAIRLANES_CONTENT_PREGENERATED_DIR "" CACHE PATH
    "Use an existing generated Fairlanes content tree instead of running Ruby code generation")
set(FAIRLANES_RUBY_CONTAINER_IMAGE "ruby:4.0-alpine" CACHE STRING
    "Container image used for Fairlanes Ruby content generation when native Ruby is unavailable")

if(EMSCRIPTEN OR ANDROID)
  set(FL_BUILD_TESTS OFF CACHE BOOL "Build tests" FORCE)
  set(FAIRLANES_ENABLE_TRACY_DEFAULT OFF)
  set(FAIRLANES_TRACY_SYSTEM_TRACING_DEFAULT OFF)
else()
  set(FAIRLANES_ENABLE_TRACY_DEFAULT ON)
  set(FAIRLANES_TRACY_SYSTEM_TRACING_DEFAULT ON)
endif()

option(FAIRLANES_ENABLE_TRACY "Enable Tracy profiling" ${FAIRLANES_ENABLE_TRACY_DEFAULT})
option(FAIRLANES_TRACY_SYSTEM_TRACING "Enable Tracy system tracing" ${FAIRLANES_TRACY_SYSTEM_TRACING_DEFAULT})

if(EMSCRIPTEN)
  set(FAIRLANES_ENABLE_TRACY OFF CACHE BOOL "Enable Tracy profiling" FORCE)
  set(FAIRLANES_TRACY_SYSTEM_TRACING OFF CACHE BOOL "Enable Tracy system tracing" FORCE)
endif()

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE RelWithDebInfo CACHE STRING "Build type" FORCE)
  set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS Debug Release RelWithDebInfo MinSizeRel)
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

if(MSVC)
  add_compile_options(/utf-8)
elseif(CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
  add_compile_options(-finput-charset=UTF-8 -fexec-charset=UTF-8)
elseif(CMAKE_CXX_COMPILER_ID STREQUAL "Clang")
  add_compile_options(-finput-charset=UTF-8 -fexec-charset=UTF-8)
endif()

if(NOT CPM_SOURCE_CACHE)
  set(CPM_SOURCE_CACHE "${CMAKE_BINARY_DIR}/cpm-cache")
endif()

set(BIGOBJ_FLAG "")
if(MINGW AND CMAKE_CXX_COMPILER_ID STREQUAL "GNU")
  set(BIGOBJ_FLAG "-Wa,-mbig-obj")
elseif(MSVC)
  set(BIGOBJ_FLAG "/bigobj")
endif()

function(fairlanes_set_warnings tgt)
  if(MSVC)
    target_compile_options(${tgt} PRIVATE /W4 $<$<BOOL:${fairlanes_WARNINGS_AS_ERRORS}>:/WX>)
  else()
    target_compile_options(${tgt} PRIVATE
      -Wall -Wextra -Wpedantic -Wconversion -Wsign-conversion -Wshadow -Wdouble-promotion
      $<$<BOOL:${fairlanes_WARNINGS_AS_ERRORS}>:-Werror>
    )
  endif()
endfunction()

if(fairlanes_ENABLE_LTO)
  include(CheckIPOSupported)
  check_ipo_supported(RESULT _ipo_supported OUTPUT _ipo_msg)
  if(_ipo_supported)
    set(CMAKE_INTERPROCEDURAL_OPTIMIZATION ON)
  else()
    message(WARNING "IPO/LTO not supported: ${_ipo_msg}")
  endif()
endif()

include(cmake/CPM.cmake)
include(FetchContent)

if(FL_BUILD_TESTS)
  CPMAddPackage("gh:catchorg/Catch2@3.5.2")
  list(APPEND CMAKE_MODULE_PATH "${Catch2_SOURCE_DIR}/extras")
endif()

FetchContent_Declare(
  sml_src
  GIT_REPOSITORY https://github.com/boost-ext/sml.git
  GIT_TAG v1.1.8
  GIT_SHALLOW TRUE
)
FetchContent_MakeAvailable(sml_src)

if(TARGET sml)
  add_library(boost_sml_system_iface INTERFACE)
  target_link_libraries(boost_sml_system_iface INTERFACE sml)
  get_target_property(_sml_inc sml INTERFACE_INCLUDE_DIRECTORIES)
  if(_sml_inc)
    target_include_directories(boost_sml_system_iface SYSTEM INTERFACE ${_sml_inc})
  endif()
  if(NOT TARGET Boost::sml)
    add_library(Boost::sml ALIAS sml)
  endif()
  add_library(Boost::sml::system ALIAS boost_sml_system_iface)
else()
  add_library(boost_sml_iface INTERFACE)
  target_include_directories(boost_sml_iface SYSTEM INTERFACE ${sml_src_SOURCE_DIR}/include)
  add_library(Boost::sml ALIAS boost_sml_iface)
  add_library(Boost::sml::system ALIAS boost_sml_iface)
endif()

FetchContent_Declare(
  entt_src
  GIT_REPOSITORY https://github.com/skypjack/entt
  GIT_TAG v3.15.0
  GIT_SHALLOW TRUE
)
FetchContent_MakeAvailable(entt_src)

if(TARGET EnTT::EnTT)
  add_library(entt_system_iface INTERFACE)
  target_link_libraries(entt_system_iface INTERFACE EnTT::EnTT)
  get_target_property(_entt_inc EnTT::EnTT INTERFACE_INCLUDE_DIRECTORIES)
  if(_entt_inc)
    target_include_directories(entt_system_iface SYSTEM INTERFACE ${_entt_inc})
  endif()
  add_library(EnTT::EnTT::system ALIAS entt_system_iface)
else()
  add_library(entt_iface INTERFACE)
  target_include_directories(entt_iface SYSTEM INTERFACE ${entt_src_SOURCE_DIR}/src)
  add_library(EnTT::EnTT ALIAS entt_iface)
  add_library(EnTT::EnTT::system ALIAS entt_iface)
endif()

if(FAIRLANES_BUILD_TUI)
  FetchContent_Declare(
    ftxui
    GIT_REPOSITORY https://github.com/ArthurSonzogni/ftxui.git
    GIT_TAG v5.0.0
    GIT_SHALLOW TRUE
  )
  FetchContent_MakeAvailable(ftxui)
endif()

CPMAddPackage(
  NAME exprtk
  GITHUB_REPOSITORY ArashPartow/exprtk
  GIT_TAG cc1b800c2bd1ac3ac260478c915d2aec6f4eb41c
  DOWNLOAD_ONLY YES
)

if(exprtk_ADDED)
  add_library(exprtk INTERFACE)
  target_include_directories(exprtk INTERFACE "${exprtk_SOURCE_DIR}")
  add_library(ExprTk::exprtk ALIAS exprtk)
endif()

CPMAddPackage(
  NAME eventpp
  GITHUB_REPOSITORY wqking/eventpp
  GIT_TAG v0.1.3
  DOWNLOAD_ONLY YES
)

if(eventpp_ADDED)
  add_library(eventpp INTERFACE)
  target_include_directories(eventpp SYSTEM INTERFACE "${eventpp_SOURCE_DIR}/include")
  add_library(eventpp::eventpp ALIAS eventpp)
endif()

CPMAddPackage(
  NAME nlohmann_json
  GITHUB_REPOSITORY nlohmann/json
  GIT_TAG v3.11.3
)

CPMAddPackage(
  NAME pcg-cpp
  GITHUB_REPOSITORY imneme/pcg-cpp
  GIT_TAG master
)

if(pcg-cpp_ADDED)
  add_library(pcg-cpp INTERFACE)
  target_include_directories(pcg-cpp INTERFACE
    ${pcg-cpp_SOURCE_DIR}/include
    ${pcg-cpp_SOURCE_DIR}
  )
endif()

CPMAddPackage(
  NAME CLI11
  GITHUB_REPOSITORY CLIUtils/CLI11
  VERSION 2.4.2
  DOWNLOAD_ONLY YES
)

if(CLI11_ADDED)
  add_library(CLI11 INTERFACE)
  target_include_directories(CLI11
    INTERFACE
      $<BUILD_INTERFACE:${CLI11_SOURCE_DIR}/include>
      $<INSTALL_INTERFACE:include>
  )
endif()

CPMAddPackage(
  NAME fmt
  GITHUB_REPOSITORY fmtlib/fmt
  GIT_TAG 12.1.0
  OPTIONS
    "FMT_DOC OFF"
    "FMT_TEST OFF"
)

set(SPDLOG_FMT_EXTERNAL ON CACHE BOOL "" FORCE)

CPMAddPackage(
  NAME spdlog
  GITHUB_REPOSITORY gabime/spdlog
  VERSION 1.17.0
  OPTIONS
    "SPDLOG_BUILD_SHARED OFF"
    "SPDLOG_BUILD_EXAMPLE OFF"
    "SPDLOG_BUILD_TESTS OFF"
)

add_library(fairlanes_tracy INTERFACE)

if(FAIRLANES_ENABLE_TRACY)
  set(TRACY_ENABLE ON CACHE BOOL "Enable Tracy profiling" FORCE)
  set(TRACY_ON_DEMAND ON CACHE BOOL "Enable Tracy on-demand connection" FORCE)
  set(TRACY_NO_EXIT OFF CACHE BOOL "Tracy persists after disconnect" FORCE)

  FetchContent_Declare(
    tracy
    GIT_REPOSITORY https://github.com/wolfpld/tracy.git
    GIT_TAG v0.13.1
    GIT_SHALLOW TRUE
    GIT_PROGRESS TRUE
  )

  FetchContent_MakeAvailable(tracy)

  target_link_libraries(fairlanes_tracy INTERFACE TracyClient)
  target_compile_definitions(fairlanes_tracy INTERFACE TRACY_ENABLE)

  if(NOT FAIRLANES_TRACY_SYSTEM_TRACING)
    target_compile_definitions(TracyClient PRIVATE TRACY_NO_SYSTEM_TRACING)
  endif()
endif()

add_library(Fairlanes::Tracy ALIAS fairlanes_tracy)

include(CTest)

if(FL_BUILD_TESTS)
  enable_testing()
endif()

if(ENABLE_COVERAGE)
  if(CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
    message(STATUS "Building with coverage instrumentation")
    add_compile_options(
      -O0
      -g
      --coverage
      -fno-inline
      -fno-omit-frame-pointer
    )
    add_link_options(--coverage)
  endif()
endif()

find_program(CLANG_FORMAT_EXECUTABLE clang-format)
file(GLOB_RECURSE FAIRLANES_FORMAT_SOURCES CONFIGURE_DEPENDS
  ${CMAKE_SOURCE_DIR}/src/*.cpp
  ${CMAKE_SOURCE_DIR}/src/*.hpp
  ${CMAKE_SOURCE_DIR}/tests/*.cpp
  ${CMAKE_SOURCE_DIR}/tests/*.hpp
)
list(FILTER FAIRLANES_FORMAT_SOURCES EXCLUDE REGEX "[/\\\\]generated[/\\\\]")

if(CLANG_FORMAT_EXECUTABLE)
  add_custom_target(clang-format
    COMMAND ${CLANG_FORMAT_EXECUTABLE} -i ${FAIRLANES_FORMAT_SOURCES}
    WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
    COMMENT "Formatting Fairlanes C++ sources"
  )
else()
  add_custom_target(clang-format
    COMMAND ${CMAKE_COMMAND} -E echo "clang-format not found"
    COMMAND ${CMAKE_COMMAND} -E false
  )
endif()

find_program(IWYU_EXECUTABLE NAMES include-what-you-use iwyu)
set(FAIRLANES_IWYU_ONLY_REGEX "" CACHE STRING "Only run IWYU for source paths matching this regex")
set(FAIRLANES_IWYU_EXCLUDE_REGEX "src/fl/skills/thump\\.cpp" CACHE STRING "Skip IWYU for source paths matching this regex")

if(IWYU_EXECUTABLE)
  find_package(Python3 COMPONENTS Interpreter REQUIRED)
  set(FAIRLANES_IWYU_ARGS
      --compile-commands ${CMAKE_BINARY_DIR}/compile_commands.json
      --iwyu ${IWYU_EXECUTABLE}
      --root ${CMAKE_SOURCE_DIR}
      --timeout 90
  )
  if(FAIRLANES_IWYU_ONLY_REGEX)
    list(APPEND FAIRLANES_IWYU_ARGS --only-regex ${FAIRLANES_IWYU_ONLY_REGEX})
  endif()
  if(FAIRLANES_IWYU_EXCLUDE_REGEX)
    list(APPEND FAIRLANES_IWYU_ARGS --exclude-regex ${FAIRLANES_IWYU_EXCLUDE_REGEX})
  endif()

  add_custom_target(include-what-you-use
    COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/cmake/run_iwyu.py
            ${FAIRLANES_IWYU_ARGS}
    WORKING_DIRECTORY ${CMAKE_SOURCE_DIR}
    COMMENT "Running include-what-you-use over Fairlanes sources"
  )
else()
  add_custom_target(include-what-you-use
    COMMAND ${CMAKE_COMMAND} -E echo "include-what-you-use not found"
    COMMAND ${CMAKE_COMMAND} -E false
  )
endif()

find_program(GCOVR_EXECUTABLE gcovr)

set(FAIRLANES_HOST_TOOL_PATHS
  "$ENV{HOME}/.rbenv/shims"
  "$ENV{HOME}/.asdf/shims"
  "$ENV{HOME}/.local/bin"
  /usr/bin
  /usr/local/bin
  /opt/homebrew/bin
  /snap/bin)

find_program(RUBY_EXECUTABLE ruby
  HINTS ENV PATH
  PATHS ${FAIRLANES_HOST_TOOL_PATHS}
  NO_CMAKE_FIND_ROOT_PATH)
find_program(DOCKER_EXECUTABLE docker
  HINTS ENV PATH
  PATHS ${FAIRLANES_HOST_TOOL_PATHS}
  NO_CMAKE_FIND_ROOT_PATH)
find_program(PODMAN_EXECUTABLE podman
  HINTS ENV PATH
  PATHS ${FAIRLANES_HOST_TOOL_PATHS}
  NO_CMAKE_FIND_ROOT_PATH)

set(FAIRLANES_RUBY_COMMAND)
set(FAIRLANES_RUBY_RUNNER_DESCRIPTION)
if(RUBY_EXECUTABLE)
  set(FAIRLANES_RUBY_COMMAND "${RUBY_EXECUTABLE}")
  set(FAIRLANES_RUBY_RUNNER_DESCRIPTION "${RUBY_EXECUTABLE}")
elseif(DOCKER_EXECUTABLE OR PODMAN_EXECUTABLE)
  if(DOCKER_EXECUTABLE)
    set(FAIRLANES_CONTAINER_EXECUTABLE "${DOCKER_EXECUTABLE}")
  else()
    set(FAIRLANES_CONTAINER_EXECUTABLE "${PODMAN_EXECUTABLE}")
  endif()

  set(FAIRLANES_RUBY_COMMAND
    "${FAIRLANES_CONTAINER_EXECUTABLE}" run --rm
    -v "${CMAKE_SOURCE_DIR}:${CMAKE_SOURCE_DIR}"
    -v "${CMAKE_BINARY_DIR}:${CMAKE_BINARY_DIR}"
    -w "${CMAKE_SOURCE_DIR}"
    "${FAIRLANES_RUBY_CONTAINER_IMAGE}"
    ruby)
  set(FAIRLANES_RUBY_RUNNER_DESCRIPTION
    "${FAIRLANES_CONTAINER_EXECUTABLE} run ${FAIRLANES_RUBY_CONTAINER_IMAGE}")
endif()

if(ANDROID OR FAIRLANES_BUILD_SDL OR FL_BUILD_TESTS)
  if(NOT RUBY_EXECUTABLE)
    message(FATAL_ERROR "Host Ruby is required to compile Manyfold battlefield assets")
  endif()
  CPMAddPackage(
    NAME manyfold
    GITHUB_REPOSITORY meleneth/manyfold
    GIT_TAG c1ead808f74c7180ff69e959b85bfe284a98d231
    EXCLUDE_FROM_ALL YES
  )
  set(FAIRLANES_ASSET_RUBY_COMMAND
    "${CMAKE_COMMAND}" -E env "FAIRLANES_MANYFOLD_SOURCE_DIR=${manyfold_SOURCE_DIR}" "${RUBY_EXECUTABLE}")
  include(cmake/fairlanes_animation.cmake)
endif()

if(FAIRLANES_RUBY_COMMAND)
  add_custom_target(fairlanes_mobile_layout_check
    COMMAND ${FAIRLANES_RUBY_COMMAND} "${CMAKE_SOURCE_DIR}/scripts/mobile_layout_codegen.rb"
            --check "${CMAKE_SOURCE_DIR}/src/mobile/generated/combat_layout.hpp"
    DEPENDS "${CMAKE_SOURCE_DIR}/scripts/mobile_layout_codegen.rb"
            "${CMAKE_SOURCE_DIR}/scripts/mobile_layouts.rb"
            "${CMAKE_SOURCE_DIR}/src/mobile/generated/combat_layout.hpp"
    VERBATIM)
  message(STATUS "Fairlanes Ruby content runner: ${FAIRLANES_RUBY_RUNNER_DESCRIPTION}")
endif()

if(FAIRLANES_BUILD_TUI)
  set(FAIRLANES_FTXER_ROOT "${CMAKE_SOURCE_DIR}/../FTXer" CACHE PATH
      "Path to the FTXer generator used for UI composition")
  if(RUBY_EXECUTABLE AND
     EXISTS "${FAIRLANES_FTXER_ROOT}/lib/ftxer.rb" AND
     EXISTS "${CMAKE_SOURCE_DIR}/../CMaker/lib/cmaker.rb")
    file(GLOB_RECURSE FAIRLANES_FTXER_RUBY_SOURCES CONFIGURE_DEPENDS
      "${FAIRLANES_FTXER_ROOT}/lib/*.rb")
    add_custom_target(fairlanes_ftxer_ui_check
      COMMAND "${RUBY_EXECUTABLE}"
              "${CMAKE_SOURCE_DIR}/scripts/ftxer_ui.rb"
              "${CMAKE_SOURCE_DIR}/src/fl/generated"
              --check
      DEPENDS
        "${CMAKE_SOURCE_DIR}/scripts/ftxer_ui.rb"
        ${FAIRLANES_FTXER_RUBY_SOURCES}
        "${CMAKE_SOURCE_DIR}/src/fl/generated/ftxer_composition_root.hpp"
        "${CMAKE_SOURCE_DIR}/src/fl/generated/ftxer_composition_root.cpp"
      COMMENT "Checking generated FTXer UI composition"
      VERBATIM)
  endif()
endif()

file(GLOB_RECURSE FAIRLANES_CONTENT_RUBY_SOURCES CONFIGURE_DEPENDS
  "${CMAKE_SOURCE_DIR}/ruby/fairlanes_content/lib/*.rb"
)

if(FAIRLANES_CONTENT_PREGENERATED_DIR)
  get_filename_component(FAIRLANES_CONTENT_GENERATED_DIR
    "${FAIRLANES_CONTENT_PREGENERATED_DIR}" ABSOLUTE)
else()
  set(FAIRLANES_CONTENT_GENERATED_DIR
    "${CMAKE_BINARY_DIR}/generated/fairlanes_content")
endif()
set(FAIRLANES_CONTENT_DOCS_DIR
  "${CMAKE_SOURCE_DIR}/docs/tour")
set(FAIRLANES_CONTENT_GENERATED_TEST
  "${FAIRLANES_CONTENT_GENERATED_DIR}/generated_decal_content_tests.cpp")
set(FAIRLANES_CONTENT_GENERATED_SKILL_IDS_HPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/skill_ids.hpp")
set(FAIRLANES_CONTENT_GENERATED_SKILL_CONTENT_HPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/skill_content.hpp")
set(FAIRLANES_CONTENT_GENERATED_SKILL_CONTENT_CPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/skill_content.cpp")
set(FAIRLANES_CONTENT_GENERATED_STATUS_CONTENT_HPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/status_content.hpp")
set(FAIRLANES_CONTENT_GENERATED_STATUS_CONTENT_CPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/status_content.cpp")
set(FAIRLANES_CONTENT_GENERATED_MONSTER_KINDS_HPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/monster_kinds.hpp")
set(FAIRLANES_CONTENT_GENERATED_MONSTER_CONTENT_HPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/monster_content.hpp")
set(FAIRLANES_CONTENT_GENERATED_MONSTER_CONTENT_CPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/monster_content.cpp")
set(FAIRLANES_CONTENT_GENERATED_MONSTER_REGISTRATION_HPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/monster_registration.hpp")
set(FAIRLANES_CONTENT_GENERATED_MONSTER_REGISTRATION_CPP
  "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/monster_registration.cpp")
set(FAIRLANES_CONTENT_GENERATED_REPORT
  "${FAIRLANES_CONTENT_GENERATED_DIR}/decal_content_balance.md")
set(FAIRLANES_CONTENT_GENERATED_GALLERY
  "${FAIRLANES_CONTENT_GENERATED_DIR}/effect_gallery.md")
set(FAIRLANES_CONTENT_GENERATED_MANIFEST
  "${FAIRLANES_CONTENT_GENERATED_DIR}/content_manifest.json")
set(FAIRLANES_CONTENT_GENERATED_MANIFEST_SCHEMA
  "${FAIRLANES_CONTENT_GENERATED_DIR}/content_manifest.schema.json")

if(FAIRLANES_CONTENT_PREGENERATED_DIR)
  if(NOT EXISTS "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated")
    message(FATAL_ERROR
      "FAIRLANES_CONTENT_PREGENERATED_DIR must point at a generated Fairlanes content tree")
  endif()

  file(GLOB_RECURSE FAIRLANES_CONTENT_GENERATED_FILES CONFIGURE_DEPENDS
    "${FAIRLANES_CONTENT_GENERATED_DIR}/*")
  file(GLOB_RECURSE FAIRLANES_CONTENT_GENERATED_FL_SOURCES CONFIGURE_DEPENDS
    "${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated/*.cpp")

  add_custom_target(fairlanes_content_check
    DEPENDS
      ${FAIRLANES_CONTENT_GENERATED_FILES}
  )

  if(FAIRLANES_RUBY_COMMAND)
    add_custom_target(fairlanes_content_docs
      COMMAND ${FAIRLANES_RUBY_COMMAND}
              "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
              --docs-dir "${FAIRLANES_CONTENT_DOCS_DIR}"
      DEPENDS
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
        ${FAIRLANES_CONTENT_RUBY_SOURCES}
      COMMENT "Generating Fairlanes content docs"
      VERBATIM
    )
    add_custom_target(fairlanes_content_docs_check
      COMMAND ${FAIRLANES_RUBY_COMMAND}
              "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
              --docs-dir "${FAIRLANES_CONTENT_DOCS_DIR}"
              --check-docs
      DEPENDS
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
        "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
        ${FAIRLANES_CONTENT_RUBY_SOURCES}
      COMMENT "Checking Fairlanes generated content docs"
      VERBATIM
    )
  else()
    add_custom_target(fairlanes_content_docs
      COMMAND "${CMAKE_COMMAND}" -E echo
              "ruby not found and no Docker/Podman runtime found; fairlanes_content_docs requires a Ruby runner"
      COMMAND "${CMAKE_COMMAND}" -E false
    )
    add_custom_target(fairlanes_content_docs_check
      COMMAND "${CMAKE_COMMAND}" -E echo
              "ruby not found and no Docker/Podman runtime found; fairlanes_content_docs_check requires a Ruby runner"
      COMMAND "${CMAKE_COMMAND}" -E false
    )
  endif()
else()
  if(NOT FAIRLANES_RUBY_COMMAND)
    message(FATAL_ERROR
      "ruby not found and no Docker/Podman runtime found; required for Fairlanes content generation")
  endif()

  # Declaration changes can add/remove translation units, so refresh the source
  # manifest at configure time as well as regenerating their contents at build time.
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
    "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
    "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
    "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
    ${FAIRLANES_CONTENT_RUBY_SOURCES})

  execute_process(
    COMMAND ${FAIRLANES_RUBY_COMMAND}
            "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
            --list-generated
    WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
    RESULT_VARIABLE FAIRLANES_CONTENT_LIST_RESULT
    OUTPUT_VARIABLE FAIRLANES_CONTENT_GENERATED_FILES_RAW
    ERROR_VARIABLE FAIRLANES_CONTENT_LIST_ERROR
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  if(NOT FAIRLANES_CONTENT_LIST_RESULT EQUAL 0)
    message(FATAL_ERROR
      "Failed to list generated Fairlanes content artifacts:\n${FAIRLANES_CONTENT_LIST_ERROR}")
  endif()

  execute_process(
    COMMAND ${FAIRLANES_RUBY_COMMAND}
            "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
            --list-fl-sources
    WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
    RESULT_VARIABLE FAIRLANES_CONTENT_SOURCE_LIST_RESULT
    OUTPUT_VARIABLE FAIRLANES_CONTENT_GENERATED_FL_SOURCES_RAW
    ERROR_VARIABLE FAIRLANES_CONTENT_SOURCE_LIST_ERROR
    OUTPUT_STRIP_TRAILING_WHITESPACE
  )
  if(NOT FAIRLANES_CONTENT_SOURCE_LIST_RESULT EQUAL 0)
    message(FATAL_ERROR
      "Failed to list generated Fairlanes content sources:\n${FAIRLANES_CONTENT_SOURCE_LIST_ERROR}")
  endif()

  string(REPLACE "\n" ";" FAIRLANES_CONTENT_GENERATED_FILES_REL
    "${FAIRLANES_CONTENT_GENERATED_FILES_RAW}")
  set(FAIRLANES_CONTENT_GENERATED_FILES)
  foreach(relative_path IN LISTS FAIRLANES_CONTENT_GENERATED_FILES_REL)
    list(APPEND FAIRLANES_CONTENT_GENERATED_FILES
      "${FAIRLANES_CONTENT_GENERATED_DIR}/${relative_path}")
  endforeach()

  string(REPLACE "\n" ";" FAIRLANES_CONTENT_GENERATED_FL_SOURCES_REL
    "${FAIRLANES_CONTENT_GENERATED_FL_SOURCES_RAW}")
  set(FAIRLANES_CONTENT_GENERATED_FL_SOURCES)
  foreach(relative_path IN LISTS FAIRLANES_CONTENT_GENERATED_FL_SOURCES_REL)
    list(APPEND FAIRLANES_CONTENT_GENERATED_FL_SOURCES
      "${FAIRLANES_CONTENT_GENERATED_DIR}/${relative_path}")
  endforeach()

  add_custom_command(
    OUTPUT
      ${FAIRLANES_CONTENT_GENERATED_FILES}
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${FAIRLANES_CONTENT_GENERATED_DIR}"
    COMMAND ${FAIRLANES_RUBY_COMMAND}
            "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
            --out-dir "${FAIRLANES_CONTENT_GENERATED_DIR}"
    DEPENDS
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
      ${FAIRLANES_CONTENT_RUBY_SOURCES}
    COMMENT "Generating Fairlanes content artifacts"
    VERBATIM
  )

  add_custom_target(fairlanes_content_check
    DEPENDS
      ${FAIRLANES_CONTENT_GENERATED_FILES}
  )

  add_custom_target(fairlanes_content_docs
    COMMAND ${FAIRLANES_RUBY_COMMAND}
            "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
            --docs-dir "${FAIRLANES_CONTENT_DOCS_DIR}"
    DEPENDS
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
      ${FAIRLANES_CONTENT_RUBY_SOURCES}
    COMMENT "Generating Fairlanes content docs"
    VERBATIM
  )

  add_custom_target(fairlanes_content_docs_check
    COMMAND ${FAIRLANES_RUBY_COMMAND}
            "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
            --docs-dir "${FAIRLANES_CONTENT_DOCS_DIR}"
            --check-docs
    DEPENDS
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
      ${FAIRLANES_CONTENT_RUBY_SOURCES}
    COMMENT "Checking Fairlanes generated content docs"
    VERBATIM
  )
endif()

if(FAIRLANES_RUBY_COMMAND)
  add_custom_target(fairlanes_biome_plan
    COMMAND ${FAIRLANES_RUBY_COMMAND}
            "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
            --brainstorms-dir "${CMAKE_SOURCE_DIR}/brainstorms"
    DEPENDS
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
      ${FAIRLANES_CONTENT_RUBY_SOURCES}
    VERBATIM)
  add_custom_target(fairlanes_biome_plan_check
    COMMAND ${FAIRLANES_RUBY_COMMAND}
            "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
            --brainstorms-dir "${CMAKE_SOURCE_DIR}/brainstorms"
            --check-brainstorms
    DEPENDS
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
      "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
      ${FAIRLANES_CONTENT_RUBY_SOURCES}
    VERBATIM)
endif()

if(GCOVR_EXECUTABLE)
  add_custom_target(coverage-lcov
    COMMAND ${CMAKE_CTEST_COMMAND} --output-on-failure
    COMMAND ${GCOVR_EXECUTABLE}
      -r ${CMAKE_SOURCE_DIR}
      --exclude-directories ${CMAKE_BINARY_DIR}
      --lcov
      -o ${CMAKE_BINARY_DIR}/lcov.info
    WORKING_DIRECTORY ${CMAKE_BINARY_DIR}
    COMMENT "Running tests and generating lcov.info with gcovr"
  )
else()
  message(STATUS "gcovr not found; coverage-lcov target disabled")
endif()

if(ENABLE_COVERAGE)
  find_program(PERL_EXECUTABLE perl)
  find_program(LCOV_SCRIPT lcov)
  find_program(GENHTML_SCRIPT genhtml)

  if(NOT PERL_EXECUTABLE)
    message(FATAL_ERROR "perl not found (required for lcov)")
  endif()

  if(NOT LCOV_SCRIPT OR NOT GENHTML_SCRIPT)
    message(FATAL_ERROR "lcov/genhtml not found")
  endif()

  add_custom_target(coverage
    COMMAND ${CMAKE_CTEST_COMMAND} --output-on-failure
    COMMAND ${PERL_EXECUTABLE} ${LCOV_SCRIPT}
            --capture
            --directory .
            --output-file coverage.info
    COMMAND ${PERL_EXECUTABLE} ${LCOV_SCRIPT}
            --remove coverage.info
            "*/_deps/*"
            "*/tests/*"
            "/usr/*"
            "*build-coverage*"
            "*15.2.0*"
            --output-file coverage.cleaned.info
    COMMAND ${PERL_EXECUTABLE} ${GENHTML_SCRIPT}
            coverage.cleaned.info
            --output-directory coverage/html
    WORKING_DIRECTORY ${CMAKE_BINARY_DIR}
  )
endif()

file(GLOB_RECURSE FAIRLANES_SOURCES CONFIGURE_DEPENDS
  ${CMAKE_SOURCE_DIR}/src/fl/*.cpp
)

set(FAIRLANES_DESKTOP_SOURCES ${FAIRLANES_SOURCES})
list(FILTER FAIRLANES_DESKTOP_SOURCES INCLUDE REGEX
  "/src/fl/(widgets/|generated/ftxer_|desktop_session[.]cpp$|chaos_attract_session[.]cpp$|web_screen_bridge[.]cpp$)")

set(FAIRLANES_REGRESSION_SOURCES ${FAIRLANES_SOURCES})
list(FILTER FAIRLANES_REGRESSION_SOURCES INCLUDE REGEX "/src/fl/regression/")

set(FAIRLANES_SKILL_SOURCES ${FAIRLANES_SOURCES})
list(FILTER FAIRLANES_SKILL_SOURCES INCLUDE REGEX "/src/fl/skills/")

set(FAIRLANES_MONSTER_SOURCES ${FAIRLANES_SOURCES})
list(FILTER FAIRLANES_MONSTER_SOURCES INCLUDE REGEX "/src/fl/monsters/")

set(FAIRLANES_CORE_SOURCES ${FAIRLANES_SOURCES})
list(FILTER FAIRLANES_CORE_SOURCES EXCLUDE REGEX "/src/fl/presentation/animation/")
list(REMOVE_ITEM FAIRLANES_CORE_SOURCES
  ${FAIRLANES_DESKTOP_SOURCES} ${FAIRLANES_REGRESSION_SOURCES}
  ${FAIRLANES_SKILL_SOURCES} ${FAIRLANES_MONSTER_SOURCES}
  "${CMAKE_SOURCE_DIR}/src/fl/grand_central.cpp")

set(FAIRLANES_GENERATED_SKILL_SOURCES ${FAIRLANES_CONTENT_GENERATED_FL_SOURCES})
list(FILTER FAIRLANES_GENERATED_SKILL_SOURCES INCLUDE REGEX "/fl/generated/(skills/|skill_content\\.cpp$)")

set(FAIRLANES_GENERATED_MONSTER_SOURCES ${FAIRLANES_CONTENT_GENERATED_FL_SOURCES})
list(FILTER FAIRLANES_GENERATED_MONSTER_SOURCES INCLUDE REGEX "/fl/generated/(monsters/|monster_content\\.cpp$|monster_registration\\.cpp$)")

set(FAIRLANES_GENERATED_CORE_SOURCES ${FAIRLANES_CONTENT_GENERATED_FL_SOURCES})
list(REMOVE_ITEM FAIRLANES_GENERATED_CORE_SOURCES
  ${FAIRLANES_GENERATED_SKILL_SOURCES}
  ${FAIRLANES_GENERATED_MONSTER_SOURCES}
)

add_library(fl_core STATIC ${FAIRLANES_CORE_SOURCES})
target_sources(fl_core PRIVATE ${FAIRLANES_GENERATED_CORE_SOURCES})

add_library(fl_skills STATIC ${FAIRLANES_SKILL_SOURCES})
target_sources(fl_skills PRIVATE ${FAIRLANES_GENERATED_SKILL_SOURCES})

add_library(fl_monsters STATIC ${FAIRLANES_MONSTER_SOURCES})
target_sources(fl_monsters PRIVATE ${FAIRLANES_GENERATED_MONSTER_SOURCES})

add_library(fl STATIC src/fl/grand_central.cpp)
add_library(fl_regression STATIC ${FAIRLANES_REGRESSION_SOURCES})

set(FAIRLANES_CONTENT_ID_SOURCES
  "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_declarations.rb"
  "${CMAKE_SOURCE_DIR}/scripts/fairlanes_regression_declarations.rb"
  "${CMAKE_SOURCE_DIR}/scripts/fairlanes_story_declarations.rb"
  "${CMAKE_SOURCE_DIR}/scripts/fairlanes_content_codegen.rb"
  ${FAIRLANES_CONTENT_RUBY_SOURCES})
list(SORT FAIRLANES_CONTENT_ID_SOURCES)
set(FAIRLANES_CONTENT_ID_INPUT "")
foreach(FAIRLANES_CONTENT_SOURCE IN LISTS FAIRLANES_CONTENT_ID_SOURCES)
  file(SHA256 "${FAIRLANES_CONTENT_SOURCE}" FAIRLANES_CONTENT_SOURCE_SHA256)
  file(RELATIVE_PATH FAIRLANES_CONTENT_RELATIVE_PATH
    "${CMAKE_SOURCE_DIR}" "${FAIRLANES_CONTENT_SOURCE}")
  string(APPEND FAIRLANES_CONTENT_ID_INPUT
    "${FAIRLANES_CONTENT_RELATIVE_PATH}:${FAIRLANES_CONTENT_SOURCE_SHA256};")
endforeach()
string(SHA256 FAIRLANES_CONTENT_SHA256 "${FAIRLANES_CONTENT_ID_INPUT}")
execute_process(COMMAND git rev-parse HEAD
  WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
  OUTPUT_VARIABLE FAIRLANES_BUILD_REVISION
  OUTPUT_STRIP_TRAILING_WHITESPACE
  ERROR_QUIET)
execute_process(COMMAND git status --porcelain --untracked-files=no
  WORKING_DIRECTORY "${CMAKE_SOURCE_DIR}"
  OUTPUT_VARIABLE FAIRLANES_SOURCE_CHANGES
  OUTPUT_STRIP_TRAILING_WHITESPACE
  ERROR_QUIET)
if(FAIRLANES_SOURCE_CHANGES)
  set(FAIRLANES_BUILD_DIRTY "true")
else()
  set(FAIRLANES_BUILD_DIRTY "false")
endif()
file(MAKE_DIRECTORY "${CMAKE_BINARY_DIR}/generated/fl")
configure_file(
  "${CMAKE_SOURCE_DIR}/cmake/fairlanes_build_identity.hpp.in"
  "${CMAKE_BINARY_DIR}/generated/fl/build_identity.hpp" @ONLY)

set(FAIRLANES_STATIC_LINK_LIBRARIES fl fl_monsters fl_skills fl_core sr)
if(CMAKE_CXX_LINK_GROUP_USING_RESCAN_SUPPORTED OR CMAKE_LINK_GROUP_USING_RESCAN_SUPPORTED)
  list(JOIN FAIRLANES_STATIC_LINK_LIBRARIES "," FAIRLANES_STATIC_LINK_GROUP_MEMBERS)
  set(FAIRLANES_STATIC_LINK_LIBRARIES
    "$<LINK_GROUP:RESCAN,${FAIRLANES_STATIC_LINK_GROUP_MEMBERS}>"
  )
else()
  # CMake repeats the static strongly connected component on linkers where
  # RESCAN groups are unavailable. Repeated interface items can be deduplicated.
  target_link_libraries(fl_core PRIVATE fl_skills fl_monsters)
  target_link_libraries(fl_skills PRIVATE fl_core)
  target_link_libraries(fl_monsters PRIVATE fl_core)
endif()

add_library(fairlanes_engine INTERFACE)
add_library(Fairlanes::Engine ALIAS fairlanes_engine)
target_compile_features(fairlanes_engine INTERFACE cxx_std_20)
target_link_libraries(fairlanes_engine INTERFACE ${FAIRLANES_STATIC_LINK_LIBRARIES})
target_link_libraries(fl_regression PUBLIC Fairlanes::Engine)
set(FAIRLANES_LIBRARIES fl_core fl_skills fl_monsters fl fl_regression)
if(FAIRLANES_BUILD_TUI)
  add_library(fl_widgets STATIC ${FAIRLANES_DESKTOP_SOURCES})
  target_link_libraries(fl_widgets PUBLIC Fairlanes::Engine ftxui::component)
  list(APPEND FAIRLANES_LIBRARIES fl_widgets)
endif()

foreach(fairlanes_lib IN LISTS FAIRLANES_LIBRARIES)
add_dependencies(${fairlanes_lib} fairlanes_content_check)
target_include_directories(${fairlanes_lib}
  PUBLIC
    ${PROJECT_SOURCE_DIR}/src
    ${CMAKE_BINARY_DIR}/generated
    ${FAIRLANES_CONTENT_GENERATED_DIR}
  PRIVATE
    ${entt_SOURCE_DIR}/single_include
)

target_compile_definitions(${fairlanes_lib}
  PUBLIC
    FL_ENABLE_ASSERTS=$<BOOL:${FL_ENABLE_ASSERTS}>
)

target_link_libraries(${fairlanes_lib}
  PUBLIC
    pcg-cpp
    EnTT::EnTT::system
    Boost::sml::system
    ExprTk::exprtk
    spdlog::spdlog
    eventpp::eventpp
    CLI11
    nlohmann_json::nlohmann_json
    Fairlanes::Tracy
)

target_compile_options(${fairlanes_lib} PRIVATE
  -Wall -Wextra -Wpedantic -Werror
  -O0 -g ${BIGOBJ_FLAG}
)

if(EMSCRIPTEN)
  target_compile_options(${fairlanes_lib} PRIVATE -pthread)
endif()
endforeach()

# Only stable third-party headers: changing game/content headers must not rebuild
# the PCH. Engine libraries reusing it have matching flags and definitions.
# Generated metadata is deliberately light and does not benefit from this PCH.
if(FAIRLANES_ENABLE_ENGINE_PCH AND NOT EMSCRIPTEN AND
   CMAKE_CXX_COMPILER_ID MATCHES "GNU|Clang")
  set(FAIRLANES_ENGINE_PCH_HEADERS
    <chrono>
    <entt/entity/registry.hpp>
    <boost/sml.hpp>
  )
  target_precompile_headers(fl_core PRIVATE ${FAIRLANES_ENGINE_PCH_HEADERS})
  foreach(fairlanes_lib IN ITEMS fl_skills fl_monsters fl)
    target_precompile_headers(${fairlanes_lib} REUSE_FROM fl_core)
  endforeach()
  set_source_files_properties(${FAIRLANES_CONTENT_GENERATED_FL_SOURCES}
    PROPERTIES SKIP_PRECOMPILE_HEADERS ON)
endif()

file(GLOB_RECURSE SEERIN_SOURCES CONFIGURE_DEPENDS
  ${CMAKE_SOURCE_DIR}/src/sr/*.cpp
)

add_library(sr STATIC ${SEERIN_SOURCES})

target_include_directories(sr
  PUBLIC
    ${PROJECT_SOURCE_DIR}/src
  PRIVATE
    ${entt_SOURCE_DIR}/single_include
)

target_link_libraries(sr
  PUBLIC
    pcg-cpp
    EnTT::EnTT::system
    Boost::sml::system
    ExprTk::exprtk
    spdlog::spdlog
    eventpp::eventpp
    CLI11
    nlohmann_json::nlohmann_json
    Fairlanes::Tracy
)

target_compile_options(sr PRIVATE
  -Wall -Wextra -Wpedantic -Werror
  -O0 -g ${BIGOBJ_FLAG}
)

if(EMSCRIPTEN)
  target_compile_options(sr PRIVATE -pthread)
endif()

if(ANDROID OR FAIRLANES_BUILD_SDL)
  set(FAIRLANES_SDL_SOURCE_DIR "" CACHE PATH "Pinned SDL3 checkout")
  if(FAIRLANES_SDL_SOURCE_DIR)
    if(NOT EXISTS "${FAIRLANES_SDL_SOURCE_DIR}/CMakeLists.txt")
      message(FATAL_ERROR "FAIRLANES_SDL_SOURCE_DIR must point to an SDL3 checkout")
    endif()
    set(SDL_SHARED ON CACHE BOOL "" FORCE)
    set(SDL_STATIC OFF CACHE BOOL "" FORCE)
    set(SDL_TEST_LIBRARY OFF CACHE BOOL "" FORCE)
    add_subdirectory("${FAIRLANES_SDL_SOURCE_DIR}" "${CMAKE_BINARY_DIR}/SDL" EXCLUDE_FROM_ALL)
  elseif(ANDROID)
    message(FATAL_ERROR "Set FAIRLANES_SDL_SOURCE_DIR to the SDL3 checkout")
  else()
    find_package(SDL3 3.4 CONFIG REQUIRED)
  endif()
  if(ANDROID)
    set(SDLTTF_VENDORED ON CACHE BOOL "" FORCE)
    set(SDLTTF_HARFBUZZ OFF CACHE BOOL "" FORCE)
    set(SDLTTF_PLUTOSVG OFF CACHE BOOL "" FORCE)
    set(SDLTTF_SAMPLES OFF CACHE BOOL "" FORCE)
    FetchContent_Declare(sdl_ttf
      GIT_REPOSITORY https://github.com/libsdl-org/SDL_ttf.git
      GIT_TAG release-3.2.2
      GIT_SHALLOW TRUE
      GIT_SUBMODULES external/freetype)
    FetchContent_MakeAvailable(sdl_ttf)
  else()
    find_package(SDL3_ttf 3.2 CONFIG REQUIRED)
  endif()
  if(ANDROID)
    add_library(fairlanes_mobile SHARED src/fairlanes_mobile.cpp src/mobile/main.cpp src/mobile/combat_view.cpp src/mobile/character_view.cpp src/mobile/equipment_view.cpp src/mobile/tower_view.cpp src/mobile/log_view.cpp src/mobile/progression_view.cpp)
    set_target_properties(fairlanes_mobile PROPERTIES OUTPUT_NAME main)
  else()
    add_executable(fairlanes_mobile src/fairlanes_mobile.cpp src/mobile/main.cpp src/mobile/combat_view.cpp src/mobile/character_view.cpp src/mobile/equipment_view.cpp src/mobile/tower_view.cpp src/mobile/log_view.cpp src/mobile/progression_view.cpp)
  endif()
  find_program(FAIRLANES_GLSLANG glslangValidator REQUIRED NO_CMAKE_FIND_ROOT_PATH)
  set(scene_shader_dir "${CMAKE_CURRENT_BINARY_DIR}/mobile_shaders")
  foreach(stage vert frag)
    set(shader "${CMAKE_CURRENT_SOURCE_DIR}/src/mobile/shaders/battlefield.${stage}")
    set(spirv "${scene_shader_dir}/battlefield.${stage}.spv")
    add_custom_command(
      OUTPUT "${spirv}"
      COMMAND "${CMAKE_COMMAND}" -E make_directory "${scene_shader_dir}"
      COMMAND "${FAIRLANES_GLSLANG}" -V "${shader}" -o "${spirv}"
      DEPENDS "${shader}" "${FAIRLANES_GLSLANG}"
      VERBATIM)
    manyfold_embed(TARGET fairlanes_mobile INPUT "${spirv}" NAME battlefield_${stage})
  endforeach()
  manyfold_add_atlas(TARGET fairlanes_battlefield_atlas SOURCE_DIR assets/mobile/textures
    NAMESPACE fl::mobile::battlefield_atlas NO_DILATE_PREFIX effects/)
  get_target_property(atlas_png fairlanes_battlefield_atlas MANYFOLD_ATLAS_PNG)
  get_target_property(atlas_header fairlanes_battlefield_atlas MANYFOLD_ATLAS_HEADER)
  get_filename_component(atlas_dir "${atlas_header}" DIRECTORY)
  target_include_directories(fairlanes_mobile PRIVATE "${atlas_dir}")
  set(texture_dir "${CMAKE_CURRENT_BINARY_DIR}/mobile_textures")
  set(texture_cooker "${CMAKE_CURRENT_SOURCE_DIR}/scripts/cook_texture_rgba8.rb")
  foreach(texture ground cloth metal battlefield_atlas)
    if(texture STREQUAL "battlefield_atlas")
      set(png "${atlas_png}")
    else()
      set(png "${CMAKE_CURRENT_SOURCE_DIR}/assets/mobile/materials/${texture}.png")
    endif()
    set(rgba8 "${texture_dir}/${texture}.rgba8")
    add_custom_command(
      OUTPUT "${rgba8}"
      COMMAND "${CMAKE_COMMAND}" -E make_directory "${texture_dir}"
      COMMAND ${FAIRLANES_ASSET_RUBY_COMMAND} "${texture_cooker}" "${png}" "${rgba8}"
      DEPENDS "${png}" "${texture_cooker}" scripts/manyfold_sdk.rb
        "${manyfold_SOURCE_DIR}/ruby/lib/manyfold/atlas.rb"
      VERBATIM)
    manyfold_embed(TARGET fairlanes_mobile INPUT "${rgba8}" NAME "${texture}_rgba8")
  endforeach()
  add_dependencies(fairlanes_mobile fairlanes_battlefield_atlas fairlanes_content_check fairlanes_battlefield_model_content)
  if(TARGET fairlanes_mobile_layout_check)
    add_dependencies(fairlanes_mobile fairlanes_mobile_layout_check)
  endif()
  target_link_libraries(fairlanes_mobile PRIVATE SDL3::SDL3 SDL3_ttf::SDL3_ttf Fairlanes::Engine fl_animation fmt::fmt Boost::sml::system)
  target_compile_features(fairlanes_mobile PRIVATE cxx_std_20)
  fairlanes_set_warnings(fairlanes_mobile)
endif()

if(NOT EMSCRIPTEN AND NOT ANDROID)
  add_executable(fairlanes_regression
    ${CMAKE_SOURCE_DIR}/src/fairlanes_regression.cpp)
  add_dependencies(fairlanes_regression fairlanes_content_check)
  target_link_libraries(fairlanes_regression PRIVATE
    fl_regression)
  fairlanes_set_warnings(fairlanes_regression)
  target_compile_features(fairlanes_regression PRIVATE cxx_std_20)
endif()

if(FAIRLANES_BUILD_TUI)
  add_executable(fairlanes ${CMAKE_SOURCE_DIR}/src/fairlanes.cpp)
  add_dependencies(fairlanes fairlanes_content_check)

  target_include_directories(fairlanes
    PRIVATE
      ${entt_SOURCE_DIR}/single_include
  )
  target_include_directories(fairlanes
      SYSTEM PRIVATE
      ${eventpp_SOURCE_DIR}/include
  )

  target_compile_definitions(fairlanes
    PUBLIC
      FL_ENABLE_ASSERTS=$<BOOL:${FL_ENABLE_ASSERTS}>
  )

  target_link_libraries(fairlanes PRIVATE fl_widgets fl_regression)

  if(EMSCRIPTEN)
    target_compile_definitions(fairlanes PRIVATE FMT_HEADER_ONLY)
    target_link_libraries(fairlanes PRIVATE fmt::fmt-header-only)

    target_compile_options(fairlanes PRIVATE
      -pthread
    )

    target_link_options(fairlanes PRIVATE
      -pthread
      -sUSE_PTHREADS=1
      -sPTHREAD_POOL_SIZE=4
      -sALLOW_MEMORY_GROWTH=1
      -sASSERTIONS=1
      -sSTACK_OVERFLOW_CHECK=2
      -sPROXY_TO_PTHREAD
      -sASYNCIFY
    )

    set_target_properties(fairlanes PROPERTIES OUTPUT_NAME "fairlanes")
    set(CMAKE_EXECUTABLE_SUFFIX ".html")
  else()
    target_link_libraries(fairlanes PRIVATE fmt::fmt)
  endif()

  fairlanes_set_warnings(fairlanes)
  target_compile_features(fairlanes PRIVATE cxx_std_20)

  if(WIN32)
    target_compile_definitions(fairlanes PRIVATE UNICODE _UNICODE NOMINMAX WIN32_LEAN_AND_MEAN)
  endif()
endif()

add_custom_target(fairlanes_architecture_check ALL
  COMMAND "${CMAKE_COMMAND}" "-DSOURCE_ROOT=${CMAKE_SOURCE_DIR}"
          "-DCONTENT_ROOT=${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated"
          -P "${CMAKE_SOURCE_DIR}/cmake/check_composition_root.cmake"
  VERBATIM)
add_dependencies(fairlanes_architecture_check fairlanes_content_check)
foreach(engine_target IN ITEMS fl_core fl_monsters fl_skills fl fl_regression sr)
  add_dependencies(${engine_target} fairlanes_architecture_check)
endforeach()

if(FL_BUILD_TESTS)
  add_test(NAME fairlanes_composition_root_boundary
    COMMAND "${CMAKE_COMMAND}" "-DSOURCE_ROOT=${CMAKE_SOURCE_DIR}"
            "-DCONTENT_ROOT=${FAIRLANES_CONTENT_GENERATED_DIR}/fl/generated"
            -P "${CMAKE_SOURCE_DIR}/cmake/check_composition_root.cmake")
  file(GLOB_RECURSE TEST_SOURCES CONFIGURE_DEPENDS
    ${CMAKE_SOURCE_DIR}/tests/*.cpp
  )
  list(FILTER TEST_SOURCES EXCLUDE REGEX "/tests/presentation/animation/")
  if(NOT FAIRLANES_BUILD_TUI)
    list(FILTER TEST_SOURCES EXCLUDE REGEX "/tests/widgets/")
  endif()
  list(APPEND TEST_SOURCES "${FAIRLANES_CONTENT_GENERATED_TEST}")

  add_executable(fairlanes_tests ${TEST_SOURCES} src/fairlanes_mobile.cpp)
  add_dependencies(fairlanes_tests fairlanes_content_check fairlanes_battlefield_model_content)
  if(TARGET fairlanes_mobile_layout_check)
    add_dependencies(fairlanes_tests fairlanes_mobile_layout_check)
  endif()

  target_compile_options(fairlanes_tests PRIVATE -O0 -g ${BIGOBJ_FLAG})
  set_property(TARGET fairlanes_tests PROPERTY INTERPROCEDURAL_OPTIMIZATION FALSE)

  target_precompile_headers(fairlanes_tests PRIVATE
    <catch2/catch_test_macros.hpp>
    <catch2/matchers/catch_matchers_floating_point.hpp>
    ${FAIRLANES_ENGINE_PCH_HEADERS}
  )

  target_link_libraries(fairlanes_tests
    PRIVATE
      $<$<BOOL:${FAIRLANES_BUILD_TUI}>:fl_widgets>
      fl_regression
      fl_animation
      Catch2::Catch2WithMain
      ExprTk::exprtk
      eventpp::eventpp
      nlohmann_json::nlohmann_json
      Fairlanes::Tracy
  )

  target_compile_definitions(fairlanes_tests
    PUBLIC
      FL_ENABLE_ASSERTS=$<BOOL:${FL_ENABLE_ASSERTS}>
  )

  target_include_directories(fairlanes_tests
    PRIVATE
      ${CMAKE_SOURCE_DIR}/src
      ${CMAKE_SOURCE_DIR}/tests/support
  )

  include(Catch)
  catch_discover_tests(fairlanes_tests)

  add_executable(fairlanes_animation_tests tests/presentation/animation/test_skeleton_playback.cpp)
  target_link_libraries(fairlanes_animation_tests PRIVATE fl_animation Catch2::Catch2WithMain)
  manyfold_embed(TARGET fairlanes_animation_tests INPUT "${battlefield_rig_archive}" NAME battlefield_rigs
    PRODUCER fairlanes_battlefield_rigs)
  catch_discover_tests(fairlanes_animation_tests)
  add_test(NAME fairlanes_animation_dsl
    COMMAND ${FAIRLANES_ASSET_RUBY_COMMAND} "${CMAKE_SOURCE_DIR}/scripts/test_battlefield_animation_dsl.rb")
  add_test(NAME fairlanes_battlefield_atlas
    COMMAND ${FAIRLANES_ASSET_RUBY_COMMAND} "${CMAKE_SOURCE_DIR}/scripts/test_battlefield_atlas.rb")

  if(ENABLE_COVERAGE)
    add_dependencies(coverage fairlanes_tests)
  endif()
endif()
