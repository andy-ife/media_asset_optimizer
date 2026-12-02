cmake_minimum_required(VERSION 3.20)
project(media_core LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)

# Third-party static libraries produced by the scripts/README in
# native_libs/shared/third_party. Override with -DMEDIA_CORE_THIRD_PARTY_ROOT=...
if(NOT MEDIA_CORE_THIRD_PARTY_ROOT)
  set(MEDIA_CORE_THIRD_PARTY_ROOT
      "${CMAKE_CURRENT_SOURCE_DIR}/third_party/install"
      CACHE PATH "Directory containing the per-platform third-party prefixes")
endif()

if(APPLE)
  set(MEDIA_CORE_THIRD_PARTY_PREFIX
      "${MEDIA_CORE_THIRD_PARTY_ROOT}/macos/universal")
  set(MEDIA_CORE_OUTPUT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../macOS")
elseif(WIN32)
  set(MEDIA_CORE_THIRD_PARTY_PREFIX
      "${MEDIA_CORE_THIRD_PARTY_ROOT}/windows/x64")
  set(MEDIA_CORE_OUTPUT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/../windows")
else()
  message(FATAL_ERROR "media_core currently supports macOS and Windows only.")
endif()

set(MEDIA_CORE_INCLUDE_DIR "${MEDIA_CORE_THIRD_PARTY_PREFIX}/include")
set(MEDIA_CORE_LIB_DIR "${MEDIA_CORE_THIRD_PARTY_PREFIX}/lib")

if(APPLE)
  if(NOT CMAKE_OSX_ARCHITECTURES)
    set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64" CACHE STRING
        "Architectures for media_core.dylib" FORCE)
  endif()
  if(NOT CMAKE_OSX_DEPLOYMENT_TARGET)
    set(CMAKE_OSX_DEPLOYMENT_TARGET "11.0" CACHE STRING
        "Minimum macOS version" FORCE)
  endif()

  set(MEDIA_CORE_VPX_LIB "${MEDIA_CORE_LIB_DIR}/libvpx.a")
  set(MEDIA_CORE_WEBM_LIB "${MEDIA_CORE_LIB_DIR}/libwebm.a")
  set(MEDIA_CORE_OPUS_LIB "${MEDIA_CORE_LIB_DIR}/libopus.a")
elseif(WIN32)
  if(EXISTS "${MEDIA_CORE_LIB_DIR}/vpxmd.lib")
    set(MEDIA_CORE_VPX_LIB "${MEDIA_CORE_LIB_DIR}/vpxmd.lib")
    set(MEDIA_CORE_MSVC_RUNTIME "MultiThreadedDLL")
  elseif(EXISTS "${MEDIA_CORE_LIB_DIR}/vpxmt.lib")
    set(MEDIA_CORE_VPX_LIB "${MEDIA_CORE_LIB_DIR}/vpxmt.lib")
    set(MEDIA_CORE_MSVC_RUNTIME "MultiThreaded")
  else()
    message(FATAL_ERROR
            "libvpx static library not found in ${MEDIA_CORE_LIB_DIR} "
            "(expected vpxmd.lib or vpxmt.lib)")
  endif()

  if(EXISTS "${MEDIA_CORE_LIB_DIR}/webm.lib")
    set(MEDIA_CORE_WEBM_LIB "${MEDIA_CORE_LIB_DIR}/webm.lib")
  elseif(EXISTS "${MEDIA_CORE_LIB_DIR}/libwebm.a")
    set(MEDIA_CORE_WEBM_LIB "${MEDIA_CORE_LIB_DIR}/libwebm.a")
  else()
    message(FATAL_ERROR "libwebm static library not found in ${MEDIA_CORE_LIB_DIR}")
  endif()

  if(EXISTS "${MEDIA_CORE_LIB_DIR}/opus.lib")
    set(MEDIA_CORE_OPUS_LIB "${MEDIA_CORE_LIB_DIR}/opus.lib")
  elseif(EXISTS "${MEDIA_CORE_LIB_DIR}/libopus.a")
    set(MEDIA_CORE_OPUS_LIB "${MEDIA_CORE_LIB_DIR}/libopus.a")
  else()
    message(FATAL_ERROR "libopus static library not found in ${MEDIA_CORE_LIB_DIR}")
  endif()

  # All three static libs must agree on the MSVC runtime.
  set(CMAKE_MSVC_RUNTIME_LIBRARY "${MEDIA_CORE_MSVC_RUNTIME}")
endif()

foreach(required
        "${MEDIA_CORE_VPX_LIB}"
        "${MEDIA_CORE_WEBM_LIB}"
        "${MEDIA_CORE_OPUS_LIB}")
  if(NOT EXISTS "${required}")
    message(FATAL_ERROR "Missing third-party static library: ${required}")
  endif()
endforeach()

if(NOT EXISTS "${MEDIA_CORE_INCLUDE_DIR}/vpx/vpx_encoder.h")
  message(FATAL_ERROR
          "libvpx headers not found under ${MEDIA_CORE_INCLUDE_DIR}/vpx")
endif()
if(NOT EXISTS "${MEDIA_CORE_INCLUDE_DIR}/webm/mkvmuxer/mkvmuxer.h")
  message(FATAL_ERROR
          "libwebm headers not found under ${MEDIA_CORE_INCLUDE_DIR}/webm")
endif()
if(NOT EXISTS "${MEDIA_CORE_INCLUDE_DIR}/opus/opus.h")
  message(FATAL_ERROR
          "libopus headers not found under ${MEDIA_CORE_INCLUDE_DIR}/opus")
endif()

add_library(media_core SHARED
  media_core.cpp
)

target_include_directories(media_core PRIVATE
  ${CMAKE_CURRENT_SOURCE_DIR}
  ${MEDIA_CORE_INCLUDE_DIR}
  ${MEDIA_CORE_INCLUDE_DIR}/webm
)

target_compile_definitions(media_core PRIVATE
  MEDIA_CORE_BUILD_DLL
)

if(APPLE)
  target_compile_options(media_core PRIVATE -fvisibility=hidden)
endif()

target_link_libraries(media_core PRIVATE
  ${MEDIA_CORE_VPX_LIB}
  ${MEDIA_CORE_WEBM_LIB}
  ${MEDIA_CORE_OPUS_LIB}
)

set_target_properties(media_core PROPERTIES
  OUTPUT_NAME media_core
  PREFIX ""
  LIBRARY_OUTPUT_DIRECTORY "${MEDIA_CORE_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY "${MEDIA_CORE_OUTPUT_DIR}"
  ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/lib"
)

foreach(config DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
  set_target_properties(media_core PROPERTIES
    LIBRARY_OUTPUT_DIRECTORY_${config} "${MEDIA_CORE_OUTPUT_DIR}"
    RUNTIME_OUTPUT_DIRECTORY_${config} "${MEDIA_CORE_OUTPUT_DIR}"
    ARCHIVE_OUTPUT_DIRECTORY_${config} "${CMAKE_CURRENT_BINARY_DIR}/lib"
  )
endforeach()
