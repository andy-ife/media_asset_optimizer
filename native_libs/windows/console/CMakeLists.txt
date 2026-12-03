cmake_minimum_required(VERSION 3.20)
project(native_console LANGUAGES CXX)

if(NOT WIN32)
  message(FATAL_ERROR "This CMake target is intended for Windows (WIN32).")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

add_library(native_console SHARED
  native_console.cpp
)

target_include_directories(native_console PUBLIC
  ${CMAKE_CURRENT_SOURCE_DIR}
)

target_compile_definitions(native_console PRIVATE
  NATIVE_CONSOLE_BUILD_DLL
  UNICODE
  _UNICODE
)

target_link_libraries(native_console PRIVATE
  kernel32
)

set_target_properties(native_console PROPERTIES
  OUTPUT_NAME native_console
  PREFIX ""
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
  ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/lib"
)

foreach(config DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
  set_target_properties(native_console PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY_${config} "${CMAKE_CURRENT_SOURCE_DIR}"
    ARCHIVE_OUTPUT_DIRECTORY_${config} "${CMAKE_CURRENT_BINARY_DIR}/lib"
  )
endforeach()
