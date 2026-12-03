cmake_minimum_required(VERSION 3.20)
project(native_console LANGUAGES CXX)

if(NOT UNIX)
  message(FATAL_ERROR
          "This CMake target is intended for POSIX systems (macOS and Linux).")
endif()

if(NOT APPLE AND NOT (CMAKE_SYSTEM_NAME STREQUAL "Linux"))
  message(FATAL_ERROR "This CMake target supports macOS and Linux only.")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(APPLE AND NOT CMAKE_OSX_DEPLOYMENT_TARGET)
  set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING "Minimum macOS version" FORCE)
endif()

add_library(native_console SHARED
  native_console.cpp
)

target_include_directories(native_console PUBLIC
  ${CMAKE_CURRENT_SOURCE_DIR}
)

set_target_properties(native_console PROPERTIES
  OUTPUT_NAME native_console
  PREFIX ""
  CXX_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN YES
  LIBRARY_OUTPUT_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
  ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/lib"
)

foreach(config DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
  set_target_properties(native_console PROPERTIES
    LIBRARY_OUTPUT_DIRECTORY_${config} "${CMAKE_CURRENT_SOURCE_DIR}"
    ARCHIVE_OUTPUT_DIRECTORY_${config} "${CMAKE_CURRENT_BINARY_DIR}/lib"
  )
endforeach()
