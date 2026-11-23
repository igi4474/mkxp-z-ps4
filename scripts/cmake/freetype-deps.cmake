# freetype's installed CMake config links ZLIB::ZLIB, BZip2::BZip2 and PNG::PNG but does not
# import them itself. Load them first (used via CMAKE_PROJECT_INCLUDE).
set(CMAKE_FIND_PACKAGE_PREFER_CONFIG FALSE)
find_package(ZLIB REQUIRED)
find_package(BZip2 REQUIRED)
find_package(PNG REQUIRED)
set(CMAKE_FIND_PACKAGE_PREFER_CONFIG TRUE)
