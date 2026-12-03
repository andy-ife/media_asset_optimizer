cmake_minimum_required(VERSION 3.20)
project(av_transcoder LANGUAGES CXX OBJC OBJCXX)

if(NOT APPLE)
  message(FATAL_ERROR "This CMake target is intended for macOS (APPLE).")
endif()

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_OBJCXX_STANDARD 17)
set(CMAKE_OBJCXX_STANDARD_REQUIRED ON)

set(MEDIA_LAME_INCLUDE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/third_party/lame")
set(MEDIA_LAME_LIB "${CMAKE_CURRENT_SOURCE_DIR}/libmp3lame.dylib")
if(NOT EXISTS "${MEDIA_LAME_LIB}")
  message(FATAL_ERROR
          "libmp3lame.dylib not found at ${MEDIA_LAME_LIB}. "
          "See README.md for the LAME build instructions.")
endif()

add_library(av_transcoder SHARED
  av_transcoder.mm
)

set_target_properties(av_transcoder PROPERTIES
  OUTPUT_NAME av_transcoder
  PREFIX ""
)

target_include_directories(av_transcoder PUBLIC
  ${CMAKE_CURRENT_SOURCE_DIR}
  ${MEDIA_LAME_INCLUDE_DIR}
)

# Enable Objective-C ARC for av_transcoder.mm
set_source_files_properties(av_transcoder.mm PROPERTIES
  COMPILE_FLAGS "-fobjc-arc"
)

# Set deployment target if needed (e.g., macOS 11.0+ for AVVideoCodecTypeH264)
if(NOT CMAKE_OSX_DEPLOYMENT_TARGET)
  set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING "Minimum macOS version" FORCE)
endif()

target_link_libraries(av_transcoder PRIVATE
  ${MEDIA_LAME_LIB}
  "-framework Foundation"
  "-framework AVFoundation"
  "-framework CoreMedia"
  "-framework CoreVideo"
  "-framework AudioToolbox"
)

# libmp3lame.dylib sits next to av_transcoder.dylib and uses an
# @loader_path install name, so keep the runtime search path relative.
set_target_properties(av_transcoder PROPERTIES
  BUILD_RPATH "@loader_path"
  INSTALL_RPATH "@loader_path"
)
