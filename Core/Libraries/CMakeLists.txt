# GeneralsX @build Android port GLES experiment - define the native
# D3D8->GLES3 backend before WWVegas so core_ww3d2 can link it on Android.
# The module's own CMakeLists.txt no-ops on every other platform.
add_subdirectory(Source/d3d8gles)

# WW common libraries decended from earliest C&C games
add_subdirectory(Source/WWVegas)

# profiling library
add_subdirectory(Source/profile)

# debugging library
add_subdirectory(Source/debug)

add_subdirectory(Source/EABrowserDispatch)
add_subdirectory(Source/EABrowserEngine)
add_subdirectory(Source/Compression)
