cmake_minimum_required(VERSION 3.25)
project(vectorburn VERSION 0.1.0 DESCRIPTION "Cinematic 2.5D space combat" LANGUAGES CXX)

option(VECTORBURN_BUILD_TESTS "Build tests" ON)
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
list(APPEND CMAKE_MODULE_PATH "${PROJECT_SOURCE_DIR}/cmake")
include(CPM)
include(CompilerWarnings)
find_package(Vulkan 1.2 REQUIRED COMPONENTS glslangValidator)
find_package(Ruby REQUIRED COMPONENTS Interpreter)
find_package(PNG REQUIRED)

CPMAddPackage(NAME SDL3 GITHUB_REPOSITORY libsdl-org/SDL GIT_TAG release-3.4.12
  OPTIONS "SDL_TEST_LIBRARY OFF")
CPMAddPackage(NAME EnTT GITHUB_REPOSITORY skypjack/entt GIT_TAG v3.16.0)
# Match Hyperverse: third-party EnTT headers must not inherit project warning policy.
set_property(TARGET EnTT PROPERTY INTERFACE_SYSTEM_INCLUDE_DIRECTORIES "${EnTT_SOURCE_DIR}/src")
CPMAddPackage(NAME BoostSML GITHUB_REPOSITORY boost-ext/sml GIT_TAG v1.2.0 DOWNLOAD_ONLY YES)
CPMAddPackage(NAME EventPP GITHUB_REPOSITORY wqking/eventpp GIT_TAG v0.1.3 DOWNLOAD_ONLY YES)
CPMAddPackage(NAME Bullet GITHUB_REPOSITORY bulletphysics/bullet3 GIT_TAG 3.25
  OPTIONS
    "BUILD_BULLET2_DEMOS OFF"
    "BUILD_BULLET3 OFF"
    "BUILD_CLSOCKET OFF"
    "BUILD_CPU_DEMOS OFF"
    "BUILD_ENET OFF"
    "BUILD_EXTRAS OFF"
    "BUILD_OPENGL3_DEMOS OFF"
    "BUILD_UNIT_TESTS OFF"
    "USE_GRAPHICAL_BENCHMARK OFF"
    "BUILD_SHARED_LIBS OFF"
    "INSTALL_LIBS OFF")

add_library(vectorburn_sml INTERFACE)
target_include_directories(vectorburn_sml SYSTEM INTERFACE "${BoostSML_SOURCE_DIR}/include")
add_library(vectorburn_eventpp INTERFACE)
target_include_directories(vectorburn_eventpp SYSTEM INTERFACE "${EventPP_SOURCE_DIR}/include")
if(TARGET SDL3::SDL3)
  set(VECTORBURN_SDL SDL3::SDL3)
elseif(TARGET SDL3::SDL3-shared)
  set(VECTORBURN_SDL SDL3::SDL3-shared)
elseif(TARGET SDL3::SDL3-static)
  set(VECTORBURN_SDL SDL3::SDL3-static)
else()
  message(FATAL_ERROR "SDL3 target missing")
endif()

# Shader sources imported from Hyperverse; compiled at build time, not checked in as SPIR-V.
set(VECTORBURN_SHADER_FILES
  color.vert color.frag emissive_glow.frag
  triangle.vert triangle.frag
  trail.vert trail.frag
  sprite.vert sprite.frag
  volatile.vert volatile.frag
  composite.vert composite.frag bloom.frag
)
set(VECTORBURN_SHADER_OUTPUTS)
foreach(shader IN LISTS VECTORBURN_SHADER_FILES)
  set(source "${PROJECT_SOURCE_DIR}/shaders/hyperverse/${shader}")
  set(output "${PROJECT_BINARY_DIR}/shaders/${shader}.spv")
  add_custom_command(
    OUTPUT "${output}"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${PROJECT_BINARY_DIR}/shaders"
    COMMAND Vulkan::glslangValidator -V --target-env vulkan1.2 -o "${output}" "${source}"
    DEPENDS "${source}"
    VERBATIM)
  list(APPEND VECTORBURN_SHADER_OUTPUTS "${output}")
endforeach()
add_custom_target(vectorburn_shaders ALL DEPENDS ${VECTORBURN_SHADER_OUTPUTS})

# Compile trusted Ruby level sources into runtime manifests on each changed source.
add_custom_command(
  OUTPUT "${PROJECT_BINARY_DIR}/generated-levels/intro.level"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${PROJECT_BINARY_DIR}/generated-levels"
  COMMAND "${Ruby_EXECUTABLE}" "${PROJECT_SOURCE_DIR}/tools/compile_level.rb"
    "${PROJECT_SOURCE_DIR}/levels/intro.rb" "${PROJECT_BINARY_DIR}/generated-levels/intro.level"
  DEPENDS "${PROJECT_SOURCE_DIR}/tools/compile_level.rb" "${PROJECT_SOURCE_DIR}/levels/intro.rb"
  VERBATIM)
add_custom_target(vectorburn_level ALL DEPENDS "${PROJECT_BINARY_DIR}/generated-levels/intro.level")

set(WEAPON_GENERATED_DIR "${PROJECT_BINARY_DIR}/generated/vectorburn")
add_custom_command(
  OUTPUT "${WEAPON_GENERATED_DIR}/weapon_defaults.hpp" "${WEAPON_GENERATED_DIR}/weapon_profiles.hpp"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${WEAPON_GENERATED_DIR}"
  COMMAND "${Ruby_EXECUTABLE}" "${PROJECT_SOURCE_DIR}/tools/compile_weapons.rb"
    "${PROJECT_SOURCE_DIR}/weapons/special.rb"
    "${WEAPON_GENERATED_DIR}/weapon_defaults.hpp"
    "${WEAPON_GENERATED_DIR}/weapon_profiles.hpp"
  DEPENDS "${PROJECT_SOURCE_DIR}/tools/compile_weapons.rb" "${PROJECT_SOURCE_DIR}/weapons/special.rb"
  VERBATIM)
add_custom_target(vectorburn_weapons DEPENDS
  "${WEAPON_GENERATED_DIR}/weapon_defaults.hpp" "${WEAPON_GENERATED_DIR}/weapon_profiles.hpp")

add_library(vectorburn_core
  src/game.cpp
  src/robo.cpp
  src/level.cpp
  src/input.cpp
  src/model_mesh.cpp
  src/enemy_art.cpp
  src/render_geometry.cpp
  src/vulkan_renderer.cpp
  src/physics.cpp
  src/vulkan_context.cpp
)
add_library(vectorburn::core ALIAS vectorburn_core)
target_include_directories(vectorburn_core
  PUBLIC "${PROJECT_SOURCE_DIR}/include" "${PROJECT_BINARY_DIR}/generated"
)
target_include_directories(vectorburn_core SYSTEM PRIVATE "${Bullet_SOURCE_DIR}/src")
target_link_libraries(vectorburn_core PUBLIC EnTT::EnTT vectorburn_sml vectorburn_eventpp
  PRIVATE ${VECTORBURN_SDL} Vulkan::Vulkan BulletDynamics BulletCollision LinearMath PNG::PNG)
target_compile_definitions(vectorburn_core PRIVATE VECTORBURN_SOURCE_ASSETS="${PROJECT_SOURCE_DIR}/assets")
vectorburn_enable_project_warnings(vectorburn_core)
add_dependencies(vectorburn_core vectorburn_shaders vectorburn_weapons)

add_executable(vectorburn_robo src/robo_main.cpp)
target_link_libraries(vectorburn_robo PRIVATE vectorburn::core)
vectorburn_enable_project_warnings(vectorburn_robo)
add_dependencies(vectorburn_robo vectorburn_level vectorburn_weapons)

add_executable(vectorburn src/main.cpp)
target_link_libraries(vectorburn PRIVATE vectorburn::core ${VECTORBURN_SDL})
vectorburn_enable_project_warnings(vectorburn)
add_dependencies(vectorburn vectorburn_weapons)

# Stage runtime assets beside the executable. Unlike a POST_BUILD-only copy,
# this also updates changed assets when the binary itself is already up to date.
add_custom_target(vectorburn_assets ALL
  COMMAND "${CMAKE_COMMAND}" -E copy_directory
    "${PROJECT_SOURCE_DIR}/assets"
    "$<TARGET_FILE_DIR:vectorburn>/assets"
  COMMAND "${CMAKE_COMMAND}" -E copy_if_different
    "${PROJECT_BINARY_DIR}/generated-levels/intro.level"
    "$<TARGET_FILE_DIR:vectorburn>/assets/levels/intro.level"
  COMMENT "Staging Vectorburn runtime assets"
  VERBATIM
)
add_dependencies(vectorburn_assets vectorburn vectorburn_level)


if(VECTORBURN_BUILD_TESTS)
  include(CTest)
  CPMAddPackage(NAME Catch2 GITHUB_REPOSITORY catchorg/Catch2 GIT_TAG v3.8.1)
  list(APPEND CMAKE_MODULE_PATH "${Catch2_SOURCE_DIR}/extras")
  include(Catch)
  add_executable(vectorburn_tests tests/input_tests.cpp tests/physics_tests.cpp tests/model_mesh_tests.cpp tests/render_geometry_tests.cpp tests/game_tests.cpp tests/level_tests.cpp)
  target_link_libraries(vectorburn_tests PRIVATE vectorburn::core Catch2::Catch2WithMain)
  vectorburn_enable_project_warnings(vectorburn_tests)
  add_dependencies(vectorburn_tests vectorburn_weapons)
  catch_discover_tests(vectorburn_tests)
  add_test(NAME vectorburn_demo_manifest
    COMMAND "${Ruby_EXECUTABLE}" "${PROJECT_SOURCE_DIR}/tests/demo_level_test.rb")
endif()

# OBJ/MTL and authored GLSL are versioned; glTF, Blender source, and textures
# are pulled from a pinned Hyperverse revision via scripts/import-hyperverse-assets.sh.
install(DIRECTORY assets/ DESTINATION share/vectorburn/assets)
install(DIRECTORY "${PROJECT_BINARY_DIR}/shaders/" DESTINATION share/vectorburn/shaders)
