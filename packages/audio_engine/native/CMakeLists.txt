cmake_minimum_required(VERSION 3.20)
project(soundbloom_audio LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(SOUNDBLOOM_ENABLE_ASAN "Enable AddressSanitizer for native security/fuzz testing" OFF)

add_library(soundbloom_audio SHARED
  src/decoder.cpp
  src/dsp_pipeline.cpp
  src/wasapi_engine.cpp
  src/engine_api.cpp
)

target_include_directories(soundbloom_audio
  PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/include
  PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/src
    ${CMAKE_CURRENT_SOURCE_DIR}/third_party
)

target_compile_definitions(soundbloom_audio PRIVATE
  SOUNDBLOOM_AUDIO_EXPORTS
  NOMINMAX
  WIN32_LEAN_AND_MEAN
  _CRT_SECURE_NO_WARNINGS
)

if (MSVC)
  target_compile_options(soundbloom_audio PRIVATE
    /W4
    /EHsc
    /GS
    /sdl
    $<$<NOT:$<BOOL:${SOUNDBLOOM_ENABLE_ASAN}>>:/O2>
    $<$<NOT:$<BOOL:${SOUNDBLOOM_ENABLE_ASAN}>>:/guard:cf>
    $<$<BOOL:${SOUNDBLOOM_ENABLE_ASAN}>:/fsanitize=address>
  )
  target_link_options(soundbloom_audio PRIVATE
    /DYNAMICBASE
    /HIGHENTROPYVA
    /NXCOMPAT
    /DEPENDENTLOADFLAG:0x800
    $<$<NOT:$<BOOL:${SOUNDBLOOM_ENABLE_ASAN}>>:/GUARD:CF>
  )
endif()

if (WIN32)
  target_link_libraries(soundbloom_audio PRIVATE
    ole32
    avrt
    mmdevapi
    mfplat
    mfreadwrite
    mfuuid
    propsys
    ksuser
  )
endif()

add_executable(soundbloom_audio_security_tests
  tests/native_security_tests.cpp
)
target_include_directories(soundbloom_audio_security_tests PRIVATE
  ${CMAKE_CURRENT_SOURCE_DIR}/include
)
if (MSVC)
  target_compile_options(soundbloom_audio_security_tests PRIVATE
    /W4
    /EHsc
    /GS
    $<$<BOOL:${SOUNDBLOOM_ENABLE_ASAN}>:/fsanitize=address>
  )
  target_link_options(soundbloom_audio_security_tests PRIVATE
    /DYNAMICBASE
    /HIGHENTROPYVA
    /NXCOMPAT
  )
endif()
target_link_libraries(soundbloom_audio_security_tests PRIVATE soundbloom_audio)
