#!/bin/zsh
# Compila el programa para la Mac. Luego: ./pioneer revisar | leer | cambiar
cd "${0:h}" && xcrun --sdk macosx swiftc Pioneer.swift Enlace.swift mac.swift \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker Info.plist -o pioneer
