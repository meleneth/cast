manyfold_require_animation_runtime()

set(animation_generated_dir "${CMAKE_CURRENT_BINARY_DIR}/animation")
set(battlefield_dir "${CMAKE_CURRENT_SOURCE_DIR}/assets/mobile")
set(battlefield_asset "${battlefield_dir}/asset.rb")
file(GLOB battlefield_meshes CONFIGURE_DEPENDS "${battlefield_dir}/meshes/*.obj")
file(GLOB creature_animation_catalogs CONFIGURE_DEPENDS "${battlefield_dir}/animation/*.rb")
list(REMOVE_ITEM creature_animation_catalogs
  "${battlefield_dir}/animation/clips.rb"
  "${battlefield_dir}/animation/actions.rb")
# A removed file changes the input inventory even when every remaining file is older.
string(JOIN "\n" model_inventory ${battlefield_meshes} ${creature_animation_catalogs})
file(CONFIGURE OUTPUT "${animation_generated_dir}/inputs.txt" CONTENT "${model_inventory}\n")
set(model_dsl_sources
  "${battlefield_asset}" "${animation_generated_dir}/inputs.txt" ${creature_animation_catalogs}
  scripts/battlefield_codegen.rb
  scripts/battlefield_animation_coverage.rb scripts/manyfold_sdk.rb
  "${manyfold_SOURCE_DIR}/ruby/lib/manyfold/mesh.rb"
  "${manyfold_SOURCE_DIR}/ruby/lib/manyfold/animation.rb"
  "${manyfold_SOURCE_DIR}/ruby/lib/manyfold/rig_writer.rb"
)
add_custom_command(
  OUTPUT "${animation_generated_dir}/battlefield_content.hpp"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${animation_generated_dir}"
  COMMAND ${FAIRLANES_ASSET_RUBY_COMMAND} "${CMAKE_CURRENT_SOURCE_DIR}/scripts/battlefield_codegen.rb"
    "${battlefield_asset}" "${animation_generated_dir}/battlefield_content.hpp"
  DEPENDS ${model_dsl_sources} ${battlefield_meshes}
  VERBATIM
)
file(GLOB_RECURSE animation_content_dsl CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/ruby/fairlanes_content/lib/*.rb")
add_custom_command(
  OUTPUT "${animation_generated_dir}/battlefield_actions.hpp"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${animation_generated_dir}"
  COMMAND ${FAIRLANES_ASSET_RUBY_COMMAND} "${CMAKE_CURRENT_SOURCE_DIR}/scripts/battlefield_codegen.rb"
    --actions "${battlefield_asset}" "${animation_generated_dir}/battlefield_actions.hpp"
  DEPENDS ${model_dsl_sources} ${animation_content_dsl}
    assets/mobile/animation/clips.rb assets/mobile/animation/actions.rb
    scripts/fairlanes_content_declarations.rb
  VERBATIM
)
add_custom_target(fairlanes_battlefield_model_content
  DEPENDS "${animation_generated_dir}/battlefield_content.hpp" "${animation_generated_dir}/battlefield_actions.hpp")

add_custom_command(
  OUTPUT "${animation_generated_dir}/rigs.txt"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${animation_generated_dir}"
  COMMAND ${FAIRLANES_ASSET_RUBY_COMMAND} "${CMAKE_CURRENT_SOURCE_DIR}/scripts/battlefield_codegen.rb"
    --rigs "${battlefield_asset}" "${animation_generated_dir}/rigs.txt"
  DEPENDS ${model_dsl_sources} assets/mobile/animation/clips.rb assets/mobile/animation/actions.rb
  VERBATIM
)
manyfold_add_animation_archive(TARGET fairlanes_battlefield_rigs
  DEFINITIONS "${animation_generated_dir}/rigs.txt")
if(CMAKE_CROSSCOMPILING)
  # CPM changes the source directory on SDK upgrades, while Manyfold reuses
  # the host compiler build directory. CMake refuses to reuse that cache.
  ExternalProject_Get_Property(manyfold_animation_host SOURCE_DIR BINARY_DIR)
  if(EXISTS "${BINARY_DIR}/CMakeCache.txt")
    load_cache("${BINARY_DIR}" READ_WITH_PREFIX manyfold_host_ CMAKE_HOME_DIRECTORY)
    if(NOT manyfold_host_CMAKE_HOME_DIRECTORY STREQUAL SOURCE_DIR)
      file(REMOVE "${BINARY_DIR}/CMakeCache.txt")
      file(REMOVE_RECURSE "${BINARY_DIR}/CMakeFiles")
    endif()
  endif()
endif()
get_target_property(battlefield_rig_archive fairlanes_battlefield_rigs MANYFOLD_ANIMATION_ARCHIVE)

add_library(fl_animation STATIC
  src/fl/presentation/animation/assets.cpp
  src/fl/presentation/animation/playback.cpp
)
manyfold_embed(TARGET fl_animation INPUT "${battlefield_rig_archive}" NAME battlefield_rigs
  PRODUCER fairlanes_battlefield_rigs)
target_include_directories(fl_animation PUBLIC src "${animation_generated_dir}")
target_link_libraries(fl_animation PUBLIC manyfold::animation EnTT::EnTT::system Boost::sml::system)
target_compile_features(fl_animation PUBLIC cxx_std_20)
fairlanes_set_warnings(fl_animation)
