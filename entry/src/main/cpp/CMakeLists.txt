cmake_minimum_required(VERSION 3.16)
project(lili)

# The OHOS SDK points Clang's external GCC toolchain at its own LLVM directory.
foreach(lang C CXX)
  if(CMAKE_${lang}_COMPILER_ID STREQUAL "Clang" AND
     CMAKE_${lang}_COMPILER_EXTERNAL_TOOLCHAIN STREQUAL "${OHOS_SDK_NATIVE}/llvm")
    unset(CMAKE_${lang}_COMPILER_EXTERNAL_TOOLCHAIN)
  endif()
endforeach()

set(CORE "${CMAKE_CURRENT_SOURCE_DIR}/../../../../rust")
set(RUST_LIB "${CORE}/target/aarch64-unknown-linux-ohos/release/liblili_core.a")
add_custom_target(rust_core
  COMMAND "$ENV{HOME}/.cargo/bin/cargo" build --locked --release --target aarch64-unknown-linux-ohos
  WORKING_DIRECTORY "${CORE}" BYPRODUCTS "${RUST_LIB}")
add_library(lili SHARED bridge.cpp dash_range.cpp anime/Filters.cpp anime/Renderer.cpp)
add_dependencies(lili rust_core)
target_link_directories(lili PRIVATE "${HMOS_SDK_NATIVE}/sysroot/usr/lib/${CMAKE_CXX_COMPILER_TARGET}")
target_link_libraries(lili PUBLIC "${RUST_LIB}" libace_napi.z.so libnative_media_codecbase.so
    libnative_image.so libnative_window.so libdeviceinfo_ndk.z.so libEGL.so libGLESv3.so libhilog_ndk.z.so librcp_c.so)
