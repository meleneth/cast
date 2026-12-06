cmake_minimum_required(VERSION 3.15)
# Production code may only name the composition root in its implementation
# or executable bootstrap translation units. Test fixture roots are separate.
file(GLOB_RECURSE sources
  "${SOURCE_ROOT}/src/*.cpp" "${SOURCE_ROOT}/src/*.hpp"
  "${SOURCE_ROOT}/src/*.cc" "${SOURCE_ROOT}/src/*.h"
  "${SOURCE_ROOT}/src/*.cxx" "${SOURCE_ROOT}/src/*.hh")
if(DEFINED CONTENT_ROOT)
  file(GLOB_RECURSE generated_sources
    "${CONTENT_ROOT}/*.cpp" "${CONTENT_ROOT}/*.hpp"
    "${CONTENT_ROOT}/*.cc" "${CONTENT_ROOT}/*.h"
    "${CONTENT_ROOT}/*.cxx" "${CONTENT_ROOT}/*.hh")
  list(APPEND sources ${generated_sources})
endif()

set(allowed
  "src/fairlanes.cpp"
  "src/fairlanes_regression.cpp"
  "src/fairlanes_mobile.cpp"
  "src/fl/grand_central.cpp"
  "src/fl/grand_central.hpp")
foreach(source IN LISTS sources)
  file(RELATIVE_PATH relative "${SOURCE_ROOT}" "${source}")
  file(READ "${source}" contents)
  if(NOT relative IN_LIST allowed AND contents MATCHES "GrandCentral|grand_central")
    message(FATAL_ERROR "Composition root dependency forbidden in ${relative}")
  endif()

  if(relative MATCHES "^src/mobile/" AND contents MATCHES
     "(^|[^a-zA-Z0-9_])(AccountCtx|PartyCtx|EncounterCtx|EntityCtx|BuildCtx|AttackCtx)([^a-zA-Z0-9_]|$)")
    message(FATAL_ERROR "Writable context forbidden in mobile frontend: ${relative}")
  endif()

  if(relative MATCHES "^src/fl/widgets/" AND
     NOT relative STREQUAL "src/fl/widgets/effect_gallery_view.cpp" AND contents MATCHES
     "(^|[^a-zA-Z0-9_])(AccountCtx|PartyCtx|EncounterCtx|EntityCtx|BuildCtx|AttackCtx)([^a-zA-Z0-9_]|$)")
    message(FATAL_ERROR "Writable gameplay context forbidden in terminal frontend: ${relative}")
  endif()

  if(relative MATCHES "^src/fl/widgets/" AND contents MATCHES
     "([.]|->)(select_farming_plan|farm_for_forgotten_skill|drop_skill|request_activity|distribute_item|select_tower|spawn_visitor|set_beat_rate_multiplier|request_autoplay)[ \t\r\n]*[(]")
    message(FATAL_ERROR "Direct gameplay command forbidden in terminal frontend: ${relative}")
  endif()

  if((relative MATCHES "^src/(fl/(ecs|events|fsm|primitives|skills|regression)/|sr/)" OR
      relative MATCHES "^src/fl/grand_central[.]") AND
     contents MATCHES [=[#[ 	]*include[ 	]*[<"](ozz/|fl/presentation/animation/)]=])
    message(FATAL_ERROR "Skeletal animation dependency forbidden in simulation: ${relative}")
  endif()

  if(relative MATCHES "^src/fl/presentation/animation/" AND
     contents MATCHES [=[#[ 	]*include[ 	]*[<"]fl/(context[.]|ecs/|events/|fsm/|primitives/|skills/)]=])
    message(FATAL_ERROR "Gameplay dependency forbidden in skeletal playback: ${relative}")
  endif()

  if(relative STREQUAL "src/mobile/battlefield_models.hpp" AND contents MATCHES "CombatAnimationTimeline")
    message(FATAL_ERROR "SDL battlefield actors must use the generated skeletal assets: ${relative}")
  endif()

  if(relative MATCHES "^src/mobile/battlefield_(models|lifecycle)[.]hpp" AND
     contents MATCHES [=[battlefield_roster[ 	]*\(]=])
    message(FATAL_ERROR "Projection-driven animation lifecycle forbidden in ${relative}")
  endif()

  if(relative STREQUAL "src/mobile/combat_inspection.hpp" AND
     contents MATCHES [=[([.]|->)reg[ 	]*\(]=])
    message(FATAL_ERROR "Inspection must render owned presentation data: ${relative}")
  endif()

  # Frontends may publish requests, but must never invoke a domain commit directly.
  if(relative MATCHES "^src/mobile/" AND contents MATCHES "::commit[ \t\r\n]*\\(")
    message(FATAL_ERROR "Direct domain commit forbidden in mobile frontend: ${relative}")
  endif()

  if(relative MATCHES "^src/mobile/" AND contents MATCHES "(^|[^a-zA-Z0-9_])(select_tower|equip_known_skill|unequip_skill|request_purchase|request_recruitment|request_autoplay|claim_recruitment)[ \t\r\n]*\\(")
    message(FATAL_ERROR "Direct gameplay command forbidden in mobile frontend: ${relative}")
  endif()

  if(relative MATCHES "^src/mobile/" AND contents MATCHES "(^|[^a-zA-Z0-9_])(get_or_emplace|emplace_or_replace|replace_items|equip_skill|unlearn|revitalize_members)[ \t\r\n]*\\(")
    message(FATAL_ERROR "Direct domain mutation forbidden in mobile frontend: ${relative}")
  endif()

  if(relative MATCHES "^src/mobile/" AND contents MATCHES "(^|[^a-zA-Z0-9_])(advance_beat|set_beat_rate_multiplier|resolve_visuals_for_render|set_max_entries)[ \t\r\n]*\\(")
    message(FATAL_ERROR "Direct simulation control forbidden in mobile frontend: ${relative}")
  endif()

  if(source IN_LIST generated_sources OR relative MATCHES "^src/(fl|sr)/")
    if(contents MATCHES [=[#[ 	]*include[ 	]*[<"]([^"<>
]*/)?(SDL[0-9]*/|SDL[^"/]*[.]h)|SDL_[A-Z][a-zA-Z0-9_]*]=])
      message(FATAL_ERROR "SDL dependency forbidden in ${relative}")
    endif()
    if(NOT source IN_LIST generated_sources AND relative MATCHES
       "^src/fl/(widgets/|generated/ftxer_|(desktop_session|chaos_attract_session|web_screen_bridge|lospec500)[.])")
      continue()
    endif()
    if(contents MATCHES
       [=[#[ 	]*include[ 	]*[<"]([^"<>
]*/)?(ftxui/|widgets/|ftxer_|desktop_session[.]|chaos_attract_session[.]|web_screen_bridge[.]|lospec500[.])|ftxui::|std::(jthread|stop_token)]=])
      message(FATAL_ERROR "Terminal dependency forbidden in ${relative}")
    endif()
  endif()
endforeach()
