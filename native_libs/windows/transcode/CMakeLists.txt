cmake_minimum_required(VERSION 3.20)
project(mf_transcode LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Ship a self-contained DLL that does not require the VC++ redistributable.
set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")

add_library(mf_transcode SHARED
  mf_transcoder.cpp
)

set_target_properties(mf_transcode PROPERTIES
  OUTPUT_NAME mf_transcoder
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_RELEASE "${CMAKE_CURRENT_SOURCE_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_DEBUG "${CMAKE_CURRENT_SOURCE_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_RELWITHDEBINFO "${CMAKE_CURRENT_SOURCE_DIR}"
  RUNTIME_OUTPUT_DIRECTORY_MINSIZEREL "${CMAKE_CURRENT_SOURCE_DIR}"
)

target_include_directories(mf_transcode PUBLIC
  ${CMAKE_CURRENT_SOURCE_DIR}
)

target_compile_definitions(mf_transcode PRIVATE
  MF_TRANSCODER_BUILD_DLL
  UNICODE
  _UNICODE
)

target_link_libraries(mf_transcode PRIVATE
  mfplat
  mfreadwrite
  mfuuid
  ole32
  uuid
)
