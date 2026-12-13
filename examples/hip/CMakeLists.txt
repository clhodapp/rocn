# SPDX-License-Identifier: MIT
cmake_minimum_required(VERSION 3.21)
project(saxpy LANGUAGES CXX HIP)

find_package(hip REQUIRED)
find_package(rocblas REQUIRED)

add_executable(saxpy saxpy.hip)
target_link_libraries(saxpy PRIVATE hip::host roc::rocblas)
install(TARGETS saxpy)
